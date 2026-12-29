using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Web.Script.Serialization;

static class BondTests
{
    public static void Run(Action<string, bool> check)
    {
        var now = new DateTimeOffset(2026, 12, 29, 9, 0, 0, TimeSpan.Zero);
        string id = "cat";
        var set = new Settings();
        var actions = new List<Reaction>();
        var words = new List<string>();
        Bond Fresh(string folder = null)
        {
            var b = new Bond(set, () => id, folder, () => now);
            b.Reacted += (r, l, text) => { actions.Add(r); if (text != null) words.Add(text); };
            actions.Clear(); words.Clear();
            return b;
        }
        var bond = Fresh();
        void Frame(MouseSample mouse = default, Act? cue = null, Act act = Act.idle, bool skip = false, double idle = 1, bool safe = true)
            => bond.Sample(mouse, cue, act, skip, 0.016, idle, safe);
        void Tick(double seconds, double idle = 1, bool safe = true)
        {
            now = now.AddSeconds(seconds);
            Frame(idle: idle, safe: safe);
        }
        check("bond begins at level 1", bond.Status.Level == 1 && bond.Status.Total == 0 && bond.Status.Goal == 100);
        bond.Preview(); bond.Preview(); bond.Preview(); bond.Preview();
        check("previews rotate without points", actions.SequenceEqual(new[] { Reaction.Wave, Reaction.Jump, Reaction.Spin, Reaction.Wave }) && bond.Status.Total == 0);
        actions.Clear();
        var down = new MouseSample { left = true, leftClicks = 1 };
        Frame(down); check("press waits for release", bond.Status.Total == 0);
        Frame(new MouseSample { left = true }, act: Act.drag); Frame(cue: Act.purr);
        check("a drag cannot also earn a click or a pat", bond.Status.Total == 2);
        Frame(new MouseSample { rightClicks = 1, scroll = 6 }); Frame(new MouseSample { otherClicks = 1 });
        check("wheel and click independent with shared button cooldown", bond.Status.Total == 4);
        Frame(cue: Act.purr); bond.Pet(); bond.Yarn(); bond.Yarn();
        check("pat and yarn respond through cooldown", bond.Status.Total == 9 && actions.Count == 4);
        Tick(15); bond.Pet(); bond.Yarn(); check("15 second pat cooldown", bond.Status.Total == 12);
        Tick(15); bond.Yarn(); check("30 second yarn cooldown", bond.Status.Total == 14);
        Tick(30); Frame(new MouseSample { otherClicks = 1 }); check("60 second click cooldown", bond.Status.Total == 15);
        bond.Inherit("cat", "edited"); id = "edited"; bond.Reset(); bond.Pet();
        check("editing inherits points", bond.Status.Total == 18);
        id = "cat"; check("inherited scores remain independent", bond.Status.Total == 15);
        id = "new"; check("fresh copy has no points", bond.Status.Total == 0);
        Frame(down, skip: true); Frame(); Frame(new MouseSample { leftClicks = 1, scroll = 4 }, Act.purr, skip: true);
        check("own controls do not earn points", bond.Status.Total == 0);
        set.enabled = false; bond.Reset(); bond.Yarn(); bond.Pet(); Frame(new MouseSample { leftClicks = 1 });
        check("paused cursor earns nothing", bond.Status.Total == 0);
        set.enabled = true; id = "edited"; bond.Remove(id);
        check("deleted profiles are forgotten", bond.Status.Total == 0);
        id = "cat"; now = now.AddDays(1);
        check("local day changes reset today only", bond.Status.Total == 15 && bond.Status.Today == 0);
        now = now.AddDays(-2); bond.Yarn(); check("clock corrections cannot lock a profile", bond.Status.Today == 2);
        var max = new BondStatus(BondStatus.Ceiling, 1);
        check("level cap stays finite", max.Goal == max.Total && max.Level == 10000 && max.Progress == 1);
        bond = Fresh();
        for (int i = 0; i < 234; i++) { now = now.AddSeconds(15); bond.Pet(); }
        check("real promotions rotate at 100, 300 and 700", actions[33] == Reaction.Wave && actions[99] == Reaction.Jump && actions[233] == Reaction.Spin && bond.Status.Level == 4 && bond.Status.Goal == 1500);
        bond = Fresh();
        for (int i = 0; i < 5; i++) bond.Pet();
        check("five pats start one huff", actions.Last() == Reaction.Tired && actions.Count == 5);
        bond.Pet(); check("same burst cannot forgive", actions.Count == 5);
        Tick(1.7); check("turns away after huff", actions.Last() == Reaction.Sulk);
        bond.Pet(); check("a later pat forgives", actions.Last() == Reaction.Forgive);
        Frame(new MouseSample { leftClicks = 10 }); check("huff cooldown", actions.Count == 7);
        Tick(90); Frame(new MouseSample { rightClicks = 10 }); check("ten clicks in one frame count", actions.Last() == Reaction.Tired);
        set.mood = false; Tick(2);
        check("mute cancels pending sulk", actions.Last() == Reaction.Tired);
        set.mood = true; bond = Fresh();
        Frame(); Tick(605, 605); Tick(1, 0, false); Tick(1);
        check("a quiet greeting after a break", actions.SequenceEqual(new[] { Reaction.Welcome }));
        Tick(601, 601); Tick(1, 0, false); Tick(1);
        check("greeting cooldown", actions.Count == 1);

        // The first quiet second may end on an exact frame boundary. A late
        // poll here loses the return event even though one full second passed.
        foreach (int hz in new[] { 60, 144 })
        {
            bond = Fresh(); Frame(); Tick(605, 605); Tick(1, 0, false);
            var resumed = now;
            for (int i = 1; i <= hz; i++)
            {
                now = resumed.AddTicks((long)i * TimeSpan.TicksPerSecond / hz);
                bond.Sample(default, null, Act.idle, false, 1.0 / hz, (double)i / hz, i >= hz * 0.8);
            }
            check("one welcome on first quiet second at " + hz + " Hz", actions.SequenceEqual(new[] { Reaction.Welcome }));
        }

        bond = Fresh();
        var rightDown = new MouseSample { right = true, rightClicks = 1 };
        Frame(rightDown); now = now.AddMilliseconds(500); Frame(new MouseSample { right = true });
        check("held right press waits for release", bond.Status.Total == 0);
        Frame(skip: true); Frame();
        check("tray release cancels a pending right click", bond.Status.Total == 0);
        Frame(rightDown); bond.Reset(); Frame();
        check("reset discards an unfinished right press", bond.Status.Total == 0);
        Frame(rightDown); now = now.AddMilliseconds(500); Frame();
        check("ordinary held right click pays on release", bond.Status.Total == 1);
        bond = Fresh();
        Frame(new MouseSample { right = true, rightClicks = 10 });
        check("nine completed right taps count while the tenth is held", bond.Status.Total == 1 && actions.Count == 0);
        Frame();
        check("right release completes a ten-tap burst exactly once", actions.SequenceEqual(new[] { Reaction.Tired }));
        bond = Fresh();
        var cancelled = new List<string>();
        bond.CareCancelled += cancelled.Add;
        bond.PreviewCare("mood");
        Tick(1); set.mood = false; bond.CancelCare("mood"); Tick(0.7);
        check("muting during a preview cancels its second line", actions.SequenceEqual(new[] { Reaction.Tired }));
        set.mood = true; bond.Pet();
        check("muting forgets the pending reconciliation", actions.Last() == Reaction.Pet);
        actions.Clear();
        set.mood = false; bond.PreviewCare("mood");
        bond.CancelCare("water"); bond.CancelCare("rest"); bond.CancelCare("night");
        Tick(1.7);
        check("muting other prompts leaves the requested mood preview intact", actions.SequenceEqual(new[] { Reaction.Tired, Reaction.Sulk }));
        check("only the requested prompt is cancelled", cancelled.SequenceEqual(new[] { "mood", "water", "rest", "night" }));

        set.mood = false; bond = Fresh(); Frame();
        for (int i = 0; i < 45; i++) Tick(60, safe: false);
        check("busy work defers reminders", actions.Count == 0);
        Tick(1); check("rest after 45 minutes", actions.LastOrDefault() == Reaction.Rest);
        for (int i = 0; i < 15; i++) Tick(60);
        check("water after an hour", actions.SequenceEqual(new[] { Reaction.Rest, Reaction.Water }));
        Tick(185, 185); for (int i = 0; i < 44; i++) Tick(60);
        check("away time cancels backlog", actions.Count == 2);
        now = new DateTimeOffset(2026, 12, 29, 23, 2, 0, TimeSpan.Zero); bond = Fresh(); Frame(); Tick(60);
        now = now.AddHours(2); Frame(); Tick(61);
        check("one good night across midnight", actions.SequenceEqual(new[] { Reaction.Night }));
        bond = Fresh();
        for (int i = 0; i < 9; i++) bond.PreviewCare("water");
        check("preview lines rotate without earning points", words.Take(8).Distinct().Count() == 8 && words[7] != words[8] && bond.Status.Total == 0);
        check("only local generated image filenames may migrate", BondImport.Picture(Guid.NewGuid() + ".JPEG") && !BondImport.Picture("..\\private.png") && !BondImport.Picture(Guid.NewGuid() + ".exe"));

        string folder = Path.Combine(Path.GetTempPath(), "cat-cursor-test-" + Guid.NewGuid());
        Directory.CreateDirectory(folder);
        try
        {
            bond = Fresh(folder); bond.Pet(); bond.Save();
            bond = Fresh(folder); bond.Pet(); check("saved cooldown survives restart", bond.Status.Total == 3);
            bond.Yarn(); bond.Save(); bond = Fresh(folder);
            check("atomic replacement saves the next reward", bond.Status.Total == 5);
            Frame(); Tick(60); bond.Save();
            check("night message delivered before restart", actions.LastOrDefault() == Reaction.Night);
            now = now.AddMinutes(20); bond = Fresh(folder); Frame(); Tick(60);
            check("night message does not repeat on restart", actions.Count == 0);

            // Only the picture referenced by a style is copied. Nothing can escape the profile.
            var legacy = Directory.CreateDirectory(Path.Combine(folder, "old")).FullName;
            var dest = Directory.CreateDirectory(Path.Combine(folder, "import")).FullName;
            var js = new JavaScriptSerializer();
            var file = Guid.NewGuid() + ".png";
            File.WriteAllText(Path.Combine(legacy, file), "test");
            File.WriteAllText(Path.Combine(legacy, "settings.json"), js.Serialize(new Settings { selected = "fox", sounds = false }));
            File.WriteAllText(Path.Combine(legacy, "styles.json"), js.Serialize(new[] {
                new Style { imageFile = file }.ToJson(), new Style { imageFile = "..\\hidden.png" }.ToJson()
            }));
            File.WriteAllText(Path.Combine(legacy, "extra.txt"), "not a setting");
            BondImport.From(legacy, dest);
            var imported = js.Deserialize<Settings>(File.ReadAllText(Path.Combine(dest, "settings.json")));
            var list = js.Deserialize<List<Dictionary<string, object>>>(File.ReadAllText(Path.Combine(dest, "styles.json")));
            check("imports the original selections", imported.selected == "fox" && !imported.sounds && imported.mood);
            check("imports only named local pictures", File.Exists(Path.Combine(dest, file)) && list.Count == 2 &&
                !list[1].ContainsKey("imageFile") && !File.Exists(Path.Combine(dest, "extra.txt")));
            var path = Path.Combine(folder, "affinity.json");
            File.WriteAllText(path, "{bad"); bond = Fresh(folder); bond.Pet(); bond.Save();
            var copies = Directory.GetFiles(folder, "affinity-unreadable-*.json");
            check("unreadable profile retained before recovery", copies.Length == 1 && File.ReadAllText(copies[0]) == "{bad" && Fresh(folder).Status.Total == 3);
        }
        finally { Directory.Delete(folder, true); }
    }
}
