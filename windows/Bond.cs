using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Web.Script.Serialization;

enum Reaction { Pet, Yarn, Wave, Jump, Spin, Tired, Sulk, Forgive, Welcome, Water, Rest, Night }

readonly struct BondStatus
{
    public readonly int Total, Today, Level, Goal;
    public readonly double Progress;
    internal const int Ceiling = 1500 + (10000 - 5) * 1000;
    static readonly int[] thresholds = { 0, 100, 300, 700, 1500 };

    public BondStatus(int total, int today)
    {
        Total = total; Today = today;
        int start;
        if (total < 1500)
        {
            int i = 1;
            while (thresholds[i] <= total) ++i;
            Level = i; start = thresholds[i - 1]; Goal = thresholds[i];
        }
        else
        {
            int extra = (total - 1500) / 1000;
            Level = 5 + extra; start = 1500 + extra * 1000;
            Goal = Math.Min(Ceiling, start + 1000);
        }
        Progress = Goal == start ? 1 : (double)(total - start) / (Goal - start);
    }
}

// Only scores, local calendar days, reward times, delivery times and phrase order
// persist. No coordinates, window information or individual input samples.
sealed class BondRecord
{
    public int total, today, day;
    public double[] last = new double[5];
    public BondRecord Copy() => new BondRecord { total = total, today = today, day = day, last = (double[])last.Clone() };
    public bool Valid() => total >= 0 && total <= BondStatus.Ceiling && today >= 0 && today <= total &&
        last != null && last.Length == 5 && last.All(t => t >= 0 && !double.IsInfinity(t));
}
sealed class BondState
{
    public Dictionary<string, BondRecord> profiles = new Dictionary<string, BondRecord>();
    public Dictionary<string, List<int>> order = new Dictionary<string, List<int>>();
    public int lastNight;
    public double lastDelivery;
    public BondState Copy() => new BondState {
        profiles = profiles.ToDictionary(p => p.Key, p => p.Value.Copy()),
        order = order.ToDictionary(p => p.Key, p => p.Value?.ToList()),
        lastNight = lastNight, lastDelivery = lastDelivery
    };
}

sealed class Bond
{
    enum Reward { Click, Scroll, Drag, Pet, Yarn }
    static readonly int[] points = { 1, 1, 2, 3, 2 }, cooldown = { 60, 60, 60, 15, 30 };
    static readonly Reaction[] celebrations = { Reaction.Wave, Reaction.Jump, Reaction.Spin };
    readonly Settings settings;
    readonly Func<string> current;
    readonly Func<DateTimeOffset> clock;
    readonly Action purr;
    readonly object gate = new object(), disk = new object();
    readonly BondCare care = new BondCare();
    readonly BondState state = new BondState();
    readonly string file;
    readonly Timer saving;
    bool dirty;
    int preview;
    public event Action<Reaction, int, string> Reacted;
    public event Action Changed;
    public event Action<string> CareCancelled;

    public Bond(Settings settings, Func<string> current, string folder, Func<DateTimeOffset> clock = null, Action purr = null)
    {
        this.settings = settings; this.current = current; this.clock = clock ?? (() => DateTimeOffset.Now); this.purr = purr;
        if (folder == null) return;
        file = Path.Combine(folder, "affinity.json");
        if (File.Exists(file))
        {
            try
            {
                var saved = new JavaScriptSerializer().Deserialize<BondState>(File.ReadAllText(file));
                if (saved?.profiles == null || saved.order == null) throw new InvalidDataException();
                state = saved;
                var invalid = saved.profiles.Where(p => string.IsNullOrEmpty(p.Key) || p.Value == null || !p.Value.Valid()).Select(p => p.Key).ToList();
                foreach (string key in invalid) saved.profiles.Remove(key);
                if (invalid.Count > 0) throw new InvalidDataException();
            }
            catch (Exception e) when (!(e is OutOfMemoryException))
            {
                try { File.Copy(file, Path.Combine(folder, "affinity-unreadable-" + Guid.NewGuid() + ".json")); }
                catch (Exception ex) when (ex is IOException || ex is UnauthorizedAccessException) { return; } // keep original intact
            }
        }
        saving = new Timer(_ => Save());
    }

    void Mark()
    {
        if (saving == null || dirty) return;
        dirty = true; saving.Change(400, Timeout.Infinite);
    }

    // The motion thread never waits for disk I/O. Save() also drains pending
    // changes synchronously on exit, including changes made while writing.
    public void Save()
    {
        lock (disk)
        {
            BondState snapshot;
            lock (gate) { if (!dirty) return; snapshot = state.Copy(); dirty = false; }
            try
            {
                string temp = file + ".new";
                File.WriteAllText(temp, new JavaScriptSerializer().Serialize(snapshot));
                if (File.Exists(file)) File.Replace(temp, file, null); else File.Move(temp, file);
            }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException || e is InvalidOperationException)
            {
                lock (gate) { dirty = true; } // retry on shutdown or model save
            }
        }
    }

    public void Inherit(string from, string to)
    {
        lock (gate)
        {
            if (string.IsNullOrEmpty(from) || string.IsNullOrEmpty(to) || state.profiles.ContainsKey(to) || !state.profiles.TryGetValue(from, out var source)) return;
            state.profiles[to] = source.Copy(); Mark();
        }
    }
    public void Remove(string id) { lock (gate) if (!string.IsNullOrEmpty(id) && state.profiles.Remove(id)) Mark(); }
    internal static int Day(DateTime t) => t.Year * 10000 + t.Month * 100 + t.Day;
    // Keep the same epoch as existing profiles, but split off the whole
    // seconds first. Casting 6e17 ticks to double rounds a 1 s interval down.
    static double Seconds(DateTimeOffset t)
    {
        long whole = Math.DivRem(t.UtcDateTime.Ticks, TimeSpan.TicksPerSecond, out long fraction);
        return whole + (double)fraction / TimeSpan.TicksPerSecond;
    }
    BondStatus Read(string id, DateTimeOffset time) => !string.IsNullOrEmpty(id) && state.profiles.TryGetValue(id, out var r)
        ? new BondStatus(r.total, r.day == Day(time.DateTime) ? r.today : 0) : new BondStatus(0, 0);
    public BondStatus Status { get { lock (gate) return Read(current(), clock()); } }

    struct Notice
    {
        public Reaction? kind;
        public string words;
        public int level;
        public bool earned, promoted;
    }
    void Send(Notice n)
    {
        if (n.earned) Changed?.Invoke();
        if (n.kind.HasValue && settings.enabled) Reacted?.Invoke(n.kind.Value, n.level, n.words);
    }
    void Cue(ref Notice n, Reaction kind, DateTimeOffset time, bool sample = false)
    {
        if (n.promoted) return;
        n.level = Read(current(), time).Level;
        n.kind = kind;
        if ((int)kind >= (int)Reaction.Tired)
        {
            n.words = care.Line(state, kind, sample);
            if (!sample) Mark();
        }
    }

    void Credit(ref Notice n, Reward reward, DateTimeOffset time)
    {
        string id = current();
        if (string.IsNullOrEmpty(id)) return;
        if (!state.profiles.TryGetValue(id, out var profile)) state.profiles[id] = profile = new BondRecord();
        int i = (int)reward;
        double now = Seconds(time), elapsed = now - profile.last[i];
        if (elapsed >= 0 && elapsed < cooldown[i]) return;
        int add = Math.Min(points[i], BondStatus.Ceiling - profile.total);
        if (add <= 0) return;
        int previous = new BondStatus(profile.total, 0).Level;
        int day = Day(time.DateTime);
        if (profile.day != day) profile.today = 0;
        profile.day = day; profile.today += add; profile.total += add; profile.last[i] = now;
        Mark(); n.earned = true;
        n.level = new BondStatus(profile.total, profile.today).Level;
        if (n.level > previous)
        {
            n.promoted = true;
            n.kind = celebrations[(n.level - 2) % celebrations.Length];
        }
    }

    readonly Queue<double> taps = new Queue<double>(10), pats = new Queue<double>(5);
    double huffAfter, sulkAt, poutUntil, lastPat;
    long careTicks;
    bool moodPreview, pending, pendingRight, dragged;
    double scrollGap = 1;
    void Calm()
    {
        taps.Clear(); pats.Clear();
        poutUntil = sulkAt = lastPat = 0; moodPreview = false;
    }
    public void Reset()
    {
        lock (gate)
        {
            Calm(); pending = pendingRight = dragged = false; scrollGap = 1;
            if (!settings.enabled) { care.Reset(); careTicks = 0; }
        }
    }
    void Huff(ref Notice n, DateTimeOffset time, bool sample)
    {
        Calm();
        double now = Seconds(time);
        if (!sample) huffAfter = now + 90;
        moodPreview = sample; lastPat = now; sulkAt = now + 1.65; poutUntil = now + 8;
        Cue(ref n, Reaction.Tired, time, sample);
    }
    bool Burst(DateTimeOffset time, bool portrait, int count)
    {
        double now = Seconds(time);
        if (now < huffAfter || now < poutUntil) return false;
        var queue = portrait ? pats : taps;
        int limit = portrait ? 5 : 10;
        while (queue.Count != 0 && now - queue.Peek() > 3) queue.Dequeue();
        while (count-- > 0 && queue.Count < limit) queue.Enqueue(now);
        return queue.Count >= limit;
    }
    void Stroke(ref Notice n, DateTimeOffset time, bool portrait)
    {
        Credit(ref n, Reward.Pet, time);
        if (n.promoted) { Calm(); return; }
        double now = Seconds(time);
        bool repeated = now - lastPat < 0.36;
        lastPat = now;
        if ((settings.mood || moodPreview) && now < poutUntil)
        {
            if (portrait && repeated) return;
            Cue(ref n, Reaction.Forgive, time, moodPreview);
            Calm();
        }
        else if (portrait && settings.mood && Burst(time, true, 1)) Huff(ref n, time, false);
        else Cue(ref n, Reaction.Pet, time);
    }
    public void Pet()
    {
        Notice n = default;
        lock (gate) { if (!settings.enabled) return; Stroke(ref n, clock(), true); }
        Send(n);
        if (n.kind.HasValue && n.kind != Reaction.Tired) purr?.Invoke();
    }
    public void Yarn()
    {
        Notice n = default;
        lock (gate)
        {
            if (!settings.enabled) return;
            var time = clock();
            Credit(ref n, Reward.Yarn, time); Cue(ref n, Reaction.Yarn, time);
        }
        Send(n);
    }
    public void Preview()
    {
        Notice n = default;
        lock (gate)
        {
            if (!settings.enabled) return;
            Calm(); Cue(ref n, celebrations[preview], clock()); preview = (preview + 1) % celebrations.Length;
        }
        Send(n);
    }
    // A deliberate preview still works while automatic reminders are muted.
    // Switching mood off explicitly ends the current two-part conversation.
    public void CancelCare(string key)
    {
        switch (key)
        {
            case "mood": lock (gate) Calm(); break;
            case "water": case "rest": case "night": break;
            default: return;
        }
        CareCancelled?.Invoke(key);
    }

    public void PreviewCare(string kind)
    {
        Notice n = default;
        lock (gate)
        {
            if (!settings.enabled) return;
            Calm(); var time = clock();
            switch (kind)
            {
                case "mood": Huff(ref n, time, true); break;
                case "water": Cue(ref n, Reaction.Water, time, true); break;
                case "rest": Cue(ref n, Reaction.Rest, time, true); break;
                case "night": Cue(ref n, Reaction.Night, time, true); break;
            }
        }
        Send(n);
    }

    // Several clicks may arrive in one frame. Only the last held press can
    // still turn into a drag or open a tray menu on release.
    static int Completed(int presses, bool held, ref bool waiting)
    {
        int count = (waiting ? 1 : 0) + Math.Max(0, Math.Min(10, presses));
        waiting = held && count > 0;
        return count - (waiting ? 1 : 0);
    }

    public void Sample(MouseSample mouse, Act? cue, Act action, bool ignored, double dt, double idleSeconds, bool canRemind)
    {
        Notice n = default;
        lock (gate)
        {
            if (!settings.enabled) return;
            var time = clock();
            double now = Seconds(time);
            if (!settings.mood && !moodPreview && (taps.Count + pats.Count > 0 || poutUntil > 0)) Calm();
            if (poutUntil > 0 && (now >= poutUntil || now < poutUntil - 8.01)) Calm();
            scrollGap += dt;
            if (ignored)
            {
                pending = pendingRight = false;
                if (mouse.left) dragged = true;
            }
            else
            {
                int clicks = Completed(mouse.leftClicks, mouse.left, ref pending) +
                    Completed(mouse.rightClicks, mouse.right, ref pendingRight) +
                    Math.Max(0, Math.Min(10, mouse.otherClicks));
                if (pending && action == Act.drag)
                {
                    pending = false; dragged = true; Credit(ref n, Reward.Drag, time);
                }
                if (clicks > 0) Credit(ref n, Reward.Click, time);
                if (mouse.scroll != 0 && scrollGap >= 0.32) Credit(ref n, Reward.Scroll, time);
                if (cue == Act.purr && !dragged) Stroke(ref n, time, false);
                if (!n.promoted && !n.kind.HasValue && settings.mood && clicks > 0 && Burst(time, false, clicks)) Huff(ref n, time, false);
            }
            if (mouse.scroll != 0) scrollGap = 0;
            if (!mouse.left) dragged = false;

            if (n.promoted) Calm();
            if (sulkAt > 0 && now >= sulkAt && !n.kind.HasValue)
            {
                sulkAt = 0;
                Cue(ref n, Reaction.Sulk, time, moodPreview);
            }
            long ticks = time.UtcDateTime.Ticks;
            if (ticks - careTicks >= TimeSpan.TicksPerSecond || ticks < careTicks)
            {
                careTicks = ticks;
                bool safe = canRemind && !ignored && !n.kind.HasValue && now >= poutUntil &&
                    !mouse.typed && !mouse.left && !mouse.right && !mouse.other && !mouse.busy &&
                    idleSeconds >= 0.6 && idleSeconds < 45;
                var due = care.Due(state, settings, time.DateTime, now, idleSeconds, safe);
                if (due.HasValue) Cue(ref n, due.Value, time);
            }
        }
        Send(n);
    }
}
