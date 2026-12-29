using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;

/// Studio's portrait and meter share the same character record as the tray and live pointer.
sealed partial class Studio
{
    readonly BondMotion motion = new BondMotion();
    readonly Button pet;
    readonly TextBlock meterTitle = Label(13), levelText = Label(12.5), todayText = Label(12), scoreText = Label(11.5), targetText = Label(11.5), bellText = Label(12.5);
    readonly Border bar = new Border { Height = 7, CornerRadius = new CornerRadius(4), VerticalAlignment = VerticalAlignment.Center };
    readonly Border fill = new Border { HorizontalAlignment = HorizontalAlignment.Left, CornerRadius = new CornerRadius(4), Width = 0 };
    readonly Border meterBody = new Border { CornerRadius = new CornerRadius(14), Padding = new Thickness(14, 5, 14, 6) };
    readonly Border bellBody = new Border { CornerRadius = new CornerRadius(14), Padding = new Thickness(14, 0, 14, 0) };
    Button preview, bell, backToEditor;
    Path bellIcon, levelIcon;
    bool careOpen, closed;
    volatile int moodGeneration;
    TimeSpan nextBondCheck;
    DateTime meterDay;
    string portraitId;
    double fraction;
    Brush BondInk => Toy.B(Toy.Yarn(model) ? "B02A46" : "88500A");

    static TextBlock Label(double size) => new TextBlock { FontSize = size, FontWeight = FontWeights.SemiBold, VerticalAlignment = VerticalAlignment.Center };
    static Path Symbol(string data, double size, Brush ink) => new Path
    {
        Data = Geometry.Parse(data), Fill = ink, Width = size, Height = size, Stretch = Stretch.Uniform, VerticalAlignment = VerticalAlignment.Center
    };
    const string Heart = "M12,21 C9,18 1,13 1,7 C1,1 9,0 12,5 C15,0 23,1 23,7 C23,13 15,18 12,21 Z";
    const string Bell = "M9,4 A3,3 0 0 1 15,4 Q20,6 20,12 Q20,16 23,18 L23,19 L1,19 L1,18 Q4,16 4,12 Q4,6 9,4 Z M8.5,21 A4,4 0 0 0 15.5,21 Z";
    const string PlayMark = "F0 M12,1 A11,11 0 1 1 11.99,1 Z M9.5,6.5 L17.5,12 L9.5,17.5 Z";

    void Pet() { if (model.set.enabled) model.bond.Pet(); }

    // A press is either a turn or a pet, never both. Use screen-independent window coordinates
    // for the drag threshold so a small preview does not make clicks overly sensitive.
    void WatchPortrait(Canvas view)
    {
        Point start = default;
        bool turning = false;
        float initial = 0;
        bool Moved(Point p) => Math.Abs(p.X - start.X) >= SystemParameters.MinimumHorizontalDragDistance ||
                               Math.Abs(p.Y - start.Y) >= SystemParameters.MinimumVerticalDragDistance;
        void LookAt(Point p)
        {
            if (!model.set.enabled || !Toy.Moves) { motion.SetLook(0, 0); return; }
            motion.SetLook(M.clamp((float)(p.X / 218 - 1), -1, 1), M.clamp((float)(1 - p.Y / 200), -1, 1));
        }
        view.MouseLeftButtonDown += (o, e) =>
        {
            start = e.GetPosition(this); initial = anim.heading; turning = false;
            view.CaptureMouse(); e.Handled = true;
        };
        view.MouseMove += (o, e) =>
        {
            if (!view.IsMouseCaptured) { LookAt(e.GetPosition(view)); return; }
            var p = e.GetPosition(this);
            if (!turning && !Moved(p)) return;
            if (!turning) { turning = true; motion.Reset(); view.Cursor = Cursors.SizeWE; }
            anim.heading = M.wrapAngle(initial + (float)(p.X - start.X) * 0.014f);
        };
        view.MouseLeftButtonUp += (o, e) =>
        {
            if (!view.IsMouseCaptured) return;
            bool tap = !turning && !Moved(e.GetPosition(this)) && view.IsMouseOver;
            view.ReleaseMouseCapture();
            if (tap) Pet();
            e.Handled = true;
        };
        view.LostMouseCapture += (o, e) => { view.Cursor = model.set.enabled ? Cursors.Hand : Cursors.SizeWE; };
        view.MouseLeave += (o, e) => motion.SetLook(0, 0);
        words.Add(() => view.ToolTip = L("bond.pet") + "  ·  " + L("stage.turn"));
    }

    FrameworkElement BondMeter()
    {
        var row = new DockPanel { Margin = new Thickness(0, 3, 0, 4) };
        var care = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        bellIcon = Symbol(Bell, 17, BondInk); bellIcon.Margin = new Thickness(0, 0, 7, 0);
        care.Children.Add(bellIcon); care.Children.Add(bellText);
        bellBody.Child = care;
        bell = Bare(bellBody, () => { if (careOpen) Back(); else OpenCare(); });
        bell.Margin = new Thickness(8, 0, 0, 0);
        DockPanel.SetDock(bell, Dock.Right); row.Children.Add(bell);

        var title = new DockPanel { LastChildFill = true, Height = 24 };
        var heart = Symbol(Heart, 15, Toy.B("D7415D")); heart.Margin = new Thickness(0, 0, 6, 0);
        title.Children.Add(heart); title.Children.Add(meterTitle); meterTitle.FontWeight = FontWeights.Bold;
        DockPanel.SetDock(todayText, Dock.Right); title.Children.Add(todayText);
        var level = new StackPanel { Orientation = Orientation.Horizontal };
        levelIcon = Symbol(PlayMark, 15, BondInk); levelIcon.Margin = new Thickness(5, 0, 0, 0);
        level.Children.Add(levelText); level.Children.Add(levelIcon);
        preview = Bare(new Viewbox { Child = level, StretchDirection = StretchDirection.DownOnly }, () => model.bond.Preview());
        preview.HorizontalAlignment = HorizontalAlignment.Left; preview.Margin = new Thickness(10, 0, 8, 0);
        title.Children.Add(preview);
        var line = new DockPanel { Height = 18 };
        targetText.Margin = scoreText.Margin = new Thickness(10, 0, 0, 0);
        DockPanel.SetDock(targetText, Dock.Right); DockPanel.SetDock(scoreText, Dock.Right);
        line.Children.Add(targetText); line.Children.Add(scoreText);
        bar.Child = fill;
        bar.SizeChanged += (o, e) => SetFraction(false);
        line.Children.Add(bar);
        var main = new StackPanel(); main.Children.Add(title); main.Children.Add(line);
        meterBody.Child = main; row.Children.Add(meterBody);
        KeyDown += (o, e) => { if (careOpen && e.Key == Key.Escape && !talk.IsOpen) { Back(); e.Handled = true; } };
        return row;
    }

    void SetFraction(bool animate)
    {
        double goal = fraction > 0 ? Math.Min(bar.ActualWidth, Math.Max(4, bar.ActualWidth * fraction)) : 0;
        double from = fill.Width;
        fill.BeginAnimation(WidthProperty, null);
        fill.Width = goal;
        if (animate && Toy.Moves && Math.Abs(goal - from) > 0.1)
            fill.BeginAnimation(WidthProperty, new DoubleAnimation(from, goal, TimeSpan.FromMilliseconds(260))
            { EasingFunction = new QuadraticEase { EasingMode = EasingMode.EaseOut }, FillBehavior = FillBehavior.Stop });
    }

    void UpdateBond()
    {
        var state = model.bond.Status;
        bool same = portraitId == model.Current.id;
        if (!same || !model.set.enabled) motion.Reset();
        portraitId = model.Current.id; meterDay = DateTime.Today;
        pet.IsEnabled = preview.IsEnabled = model.set.enabled;
        if (stage.Parent is Canvas view)
        {
            view.Cursor = model.set.enabled ? Cursors.Hand : Cursors.SizeWE;
            view.ToolTip = model.set.enabled ? L("bond.pet") + "  ·  " + L("stage.turn") : L("stage.turn");
        }
        preview.Opacity = preview.IsEnabled ? 1 : 0.5;
        meterTitle.Text = L("bond.title");
        levelText.Text = $"Lv.{state.Level} · " + L("bond.stage." + Math.Min(5, state.Level));
        todayText.Text = L("bond.today", "n", state.Today.ToString());
        scoreText.Text = $"{state.Total} / {state.Goal}";
        targetText.Text = state.Goal > state.Total ? $"↑ Lv.{state.Level + 1}  +{state.Goal - state.Total}" : "";
        meterBody.Background = Card; meterBody.ToolTip = new TextBlock { Text = L("bond.help"), MaxWidth = 320, TextWrapping = TextWrapping.Wrap };
        levelText.Foreground = levelIcon.Fill = BondInk; targetText.Foreground = todayText.Foreground = Soft;
        preview.ToolTip = L("bond.preview");
        AutomationProperties.SetName(preview, levelText.Text + " · " + L("bond.preview"));
        AutomationProperties.SetName(meterBody, meterTitle.Text + " · " + levelText.Text + " · " + scoreText.Text + " · " + todayText.Text);
        bar.Background = Toy.B(Toy.Yarn(model) ? "E7D6C9" : "EEDFB9");
        fill.Background = Toy.B(Toy.Yarn(model) ? "D04460" : "BC7B13");
        fraction = Math.Min(1, (double)state.Total / Math.Max(1, state.Goal));
        SetFraction(same && IsLoaded);
    }

    void OnBondChanged() => Dispatcher.BeginInvoke(new Action(() => { if (!closed) UpdateBond(); }));
    void OnReaction(Reaction reaction, int level, string message)
    {
        // Reminders only have a speech bubble. Do not interrupt the portrait for them.
        if (reaction == Reaction.Water || reaction == Reaction.Rest || reaction == Reaction.Night) return;
        bool mood = reaction == Reaction.Tired || reaction == Reaction.Sulk ||
                    reaction == Reaction.Forgive || reaction == Reaction.Welcome;
        int generation = moodGeneration;
        var id = model.Current.id;
        Dispatcher.BeginInvoke(new Action(() =>
        {
            if (closed || !model.set.enabled || model.Current.id != id || WindowState == WindowState.Minimized) return;
            // A preview requested after muting is still allowed. Only drop older pending events.
            if (mood && generation != moodGeneration) return;
            if (act != Act.idle) Play(Act.idle);
            motion.Play(reaction, level);
        }));
    }

    // Opening reminders replaces only the editor. The cat, progress and all six tabs stay available.
    public void OpenCare()
    {
        talk.IsOpen = false;
        careOpen = true;
        Fill(); panel.ScrollToTop();
        backToEditor?.Focus();
    }
    void Back() { Tab(tab); bell.Focus(); }
    void UpdateBell()
    {
        bellBody.Background = careOpen ? Gold : Card;
        bellIcon.Fill = careOpen ? Ink : BondInk;
        bellText.Foreground = careOpen ? Ink : Dark; bellText.Text = L("care.title");
        AutomationProperties.SetName(bell, bellText.Text);
        AutomationProperties.SetItemStatus(bell, careOpen ? L("state.on") : "");
    }
    void CareForm()
    {
        var head = new DockPanel { Margin = new Thickness(0, 0, 0, 10) };
        backToEditor = Pill("care.back", Back, false); backToEditor.Background = Toy.B("000000", 0.07);
        DockPanel.SetDock(backToEditor, Dock.Right); head.Children.Add(backToEditor);
        head.Children.Add(new TextBlock { Text = L("care.title"), FontSize = 15, FontWeight = FontWeights.Bold, VerticalAlignment = VerticalAlignment.Center });
        side.Children.Add(head);
        var settings = model.set;
        CareRow("water", "M12,1 Q20,11 20,15 A8,8 0 0 1 4,15 Q4,11 12,1 Z", () => settings.water, v => settings.water = v);
        CareRow("rest", "F0 M1,5 H18 V7 H20 A5,5 0 0 1 20,17 H17 Q15,21 10,21 Q1,21 1,13 Z M18,9 V15 H20 A3,3 0 0 0 20,9 Z", () => settings.rest, v => settings.rest = v);
        CareRow("night", "M14,1 A11,11 0 1 0 23,15 A9,9 0 0 1 14,1 Z", () => settings.night, v => settings.night = v);
        CareRow("mood", Heart, () => settings.mood, v => settings.mood = v);
    }
    void CareRow(string key, string data, Func<bool> get, Action<bool> put)
    {
        string title = L("care." + key), hint = L("care." + key + ".info");
        var row = new DockPanel { Margin = new Thickness(0, 4, 0, 4), MinHeight = 56 };
        var toggle = new PlaySwitch(model, "") { VerticalAlignment = VerticalAlignment.Center, Width = 56, Margin = new Thickness(12, 0, 0, 0) };
        toggle.Click += (o, e) =>
        {
            bool enabled = toggle.IsChecked == true;
            if (enabled == get()) return;
            put(enabled);
            if (!enabled)
            {
                model.bond.CancelCare(key);
                if (key == "mood") { ++moodGeneration; motion.CancelMood(); }
            }
            model.SaveSoon();
        };
        AutomationProperties.SetName(toggle, title); AutomationProperties.SetHelpText(toggle, hint);
        DockPanel.SetDock(toggle, Dock.Right); row.Children.Add(toggle);
        var item = new DockPanel { VerticalAlignment = VerticalAlignment.Center };
        var icon = Symbol(data, 19, BondInk); icon.Margin = new Thickness(1, 0, 12, 0); item.Children.Add(icon);
        var play = Symbol(PlayMark, 17, BondInk); play.Margin = new Thickness(6, 0, 0, 0); DockPanel.SetDock(play, Dock.Right); item.Children.Add(play);
        var labels = new StackPanel();
        labels.Children.Add(new TextBlock { Text = title, TextWrapping = TextWrapping.Wrap, FontSize = 13, FontWeight = FontWeights.Bold });
        labels.Children.Add(new TextBlock { Text = hint, TextWrapping = TextWrapping.Wrap, FontSize = 12, Foreground = Soft, Margin = new Thickness(0, 3, 0, 0) });
        item.Children.Add(labels);
        var show = Bare(item, () => model.bond.PreviewCare(key));
        show.ToolTip = L("care.preview") + " · " + title; AutomationProperties.SetName(show, (string)show.ToolTip);
        row.Children.Add(show);
        side.Children.Add(row);
        updates.Add(s =>
        {
            toggle.IsChecked = get(); toggle.Redraw();
            show.IsEnabled = model.set.enabled; show.Opacity = model.set.enabled ? 1 : 0.5;
        });
    }
}
