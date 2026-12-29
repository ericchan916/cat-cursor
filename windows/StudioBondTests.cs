using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Controls.Primitives;
using System.Windows.Threading;

/// Runs in a fresh STA process with CATCURSOR_DIR set by the Windows test workflow.
static class StudioBondTests
{
    public static void Run(string dir, Action<string, bool> check)
    {
        if (string.IsNullOrWhiteSpace(Store.Sandbox)) throw new InvalidOperationException("An isolated profile is required.");
        Directory.CreateDirectory(dir);
        var app = Application.Current ?? new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        var m = new Model();
        m.set.sounds = false; m.Toggle(true); m.Speak("zh-Hans"); m.Dress("yarn");
        var testCat = Style.Builtins.First(s => s.id == "calico").Copy();
        testCat.name = testCat.Title; testCat.id = Guid.NewGuid().ToString(); m.Add(testCat);
        var window = new Studio(m);
        try
        {
            window.Show();
            window.TestBondUI(dir, check);
        }
        finally { window.Close(); }
        // No UI reaction callbacks or dispatcher timers should remain on behalf of this window.
        m.bond.Preview();
        app.Dispatcher.Invoke(DispatcherPriority.Background, new Action(() => { }));
        m.Remove(testCat); m.Save();
    }
}

sealed partial class Studio
{
    static void Pump(double seconds)
    {
        var loop = new DispatcherFrame();
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds) };
        timer.Tick += (o, e) => { timer.Stop(); loop.Continue = false; };
        timer.Start(); Dispatcher.PushFrame(loop);
    }

    public void TestBondUI(string dir, Action<string, bool> check)
    {
        void Press(ButtonBase b) => b.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent));
        bool Fits(FrameworkElement child)
        {
            var host = (FrameworkElement)Content;
            var b = child.TransformToAncestor(host).TransformBounds(new Rect(child.RenderSize));
            return child.IsVisible && b.Left >= -1 && b.Top >= -1 && b.Right <= host.ActualWidth + 1 &&
                   b.Bottom <= host.ActualHeight + 1 && b.Width > 1 && b.Height > 1;
        }
        var reactions = new List<Reaction>();
        void Saw(Reaction r, int n, string text) => reactions.Add(r);
        model.bond.Reacted += Saw;
        Pump(.4);
        Press(pet); Pump(.35);
        check("studio pet updates total, daily score and next target", scoreText.Text == "3 / 100" &&
            todayText.Text == L("bond.today", "n", "3") && targetText.Text.EndsWith("+97") && fill.Width > 0);
        Snap(System.IO.Path.Combine(dir, "bond-portrait.png"));
        reactions.Clear();
        for (int i = 0; i < 3; i++) Press(preview);
        Pump(.12);
        check("studio cycles three celebrations without points", reactions.Distinct().Count() == 3 && model.bond.Status.Total == 3);
        var worker = new Thread(() => model.bond.Yarn()); worker.Start();
        check("cursor worker returns without waiting on studio", worker.Join(2000));
        Pump(.12);
        check("studio receives points across threads", scoreText.Text == "5 / 100");
        var cancelled = new List<string>();
        model.bond.CareCancelled += cancelled.Add;
        OpenTab(5); Press(bell); Pump(.1);
        var switches = Inside(side).OfType<PlaySwitch>().ToArray();
        var buttons = Inside(side).OfType<System.Windows.Controls.Button>().Where(b => b != backToEditor).ToArray();
        check("four preview rows with separate switches", careOpen && switches.Length == 4 && buttons.Length == 4);
        bool[] Settings() => new[] { model.set.water, model.set.rest, model.set.night, model.set.mood };
        var before = Settings();
        void SetSwitch(int i, bool enabled) { switches[i].IsChecked = enabled; Press(switches[i]); }
        check("opening reminders never cancels a preview", cancelled.Count == 0);
        for (int i = 0; i < switches.Length; i++)
        {
            SetSwitch(i, !before[i]);
            check("only one reminder setting changes " + i, Settings().Select((v, j) => j == i ? v != before[j] : v == before[j]).All(v => v));
            SetSwitch(i, before[i]);
        }
        check("only user switch-off cancels each matching category", cancelled.SequenceEqual(new[] { "water", "rest", "night", "mood" }));
        model.bond.CareCancelled -= cancelled.Add;
        motion.Reset(); SetSwitch(3, true);
        Press(buttons[3]); SetSwitch(3, false); SetSwitch(3, true); Pump(.08);
        check("muting invalidates even queued mood previews across re-enabling", !motion.Active);
        Press(buttons[3]); Pump(.1);
        bool playing = motion.Active;
        SetSwitch(3, false); motion.Step(.2);
        check("muting an active pout lets it settle", playing && !motion.Active);
        reactions.Clear(); Pump(1.7);
        model.bond.Sample(default, null, Act.idle, true, .02, 0, false);
        check("muting a mood preview cancels the delayed second line", !reactions.Contains(Reaction.Sulk));
        SetSwitch(3, true); Press(preview); Pump(.08); SetSwitch(3, false); motion.Step(.2);
        check("muting mood does not interrupt a celebration", motion.Active);
        SetSwitch(3, before[3]);
        reactions.Clear();
        foreach (var b in buttons) Press(b);
        check("previews route all four care events without earning points", model.bond.Status.Total == 5 &&
            reactions.SequenceEqual(new[] { Reaction.Water, Reaction.Rest, Reaction.Night, Reaction.Tired }));
        model.Toggle(false);
        check("pointer off keeps settings available but disables interactions", !preview.IsEnabled &&
            !pet.IsEnabled && buttons.All(b => !b.IsEnabled) && switches.All(b => b.IsEnabled));
        model.Toggle(true);
        Press(backToEditor);
        check("back restores the selected tab", !careOpen && tab == 5 && form.StartsWith("cursor"));
        OpenCare();
        foreach (string lang in new[] { "zh-Hans", "en", "fr", "ja", "es" })
        {
            model.Speak(lang); Dress(lang == "ja" || lang == "fr" ? "parts" : "yarn");
            Width = lang == "zh-Hans" ? 1010 : MinWidth; Height = lang == "zh-Hans" ? 780 : MinHeight;
            Pump(.2); UpdateLayout();
            check("studio layout and translated controls " + lang, Fits(meterBody) && Fits(preview) && Fits(bell) && Fits(stage) &&
                Fits(pet) && Fits(backToEditor) && Inside(side).OfType<PlaySwitch>().All(Fits) && bellText.Text == L("care.title"));
            Snap(System.IO.Path.Combine(dir, "bond-care-" + lang + ".png"));
        }
        OpenTab(1); check("style tab exits care", !careOpen && tab == 1);
        model.bond.Reacted -= Saw;
    }
}
