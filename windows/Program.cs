using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;
using System.Windows.Threading;

static class Program
{
    public static readonly string Exe = Process.GetCurrentProcess().MainModule.FileName;
    const string Id = @"Local\CatCursor.App";
    static Tray tray;

    [DllImport("kernel32.dll")] static extern bool AttachConsole(int pid);

    [STAThread]
    static int Main(string[] args)
    {
        string After(string flag) { int i = Array.IndexOf(args, flag); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
        if (After("--guard") is string pid) return Guard(int.Parse(pid));
        bool testing = args.Any(a => a.EndsWith("test") || a == "--sheet" || a == "--icon");
        try
        {
            if (After("--sheet") is string sheet) { Still.Sheet(sheet); Toys.Sheet(Path.ChangeExtension(sheet, null) + "-toys.png"); return 0; }
            if (After("--icon") is string icon)
            {
                Still.Ico(Style.Builtins[0], icon);
                if (After("--wizard") is string art) Still.Wizard(art);
                return 0;
            }
            // File-writing diagnostics only run with an explicit test profile.
            if (After("--bondtest") is string dir && !string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("CATCURSOR_DIR")))
                return SelfTest.BondTest(dir) ? 0 : 1;
            if (After("--logictest") is string log) return SelfTest.Logic(log) ? 0 : 1;
            if (After("--screentest") is string shots) return SelfTest.Screen(shots) ? 0 : 1;
            if (After("--studiotest") is string win) return SelfTest.StudioTest(win) ? 0 : 1;
            return Run(args);
        }
        catch (Exception e)
        {
            SystemPointer.Restore();
            if (testing) { File.AppendAllText(Path.Combine(Path.GetTempPath(), "catcursor-error.txt"), e + "\n"); return 3; }
            Oops(e); return 2;
        }
    }

    static int Run(string[] args)
    {
        // Keep the original cursor lock. Two independent guards must never replace
        // the same system cursor. Only ask our own build to show the affinity panel.
        using (var one = new Mutex(true, Id, out bool first))
        using (var show = new EventWaitHandle(false, EventResetMode.AutoReset, Id + ".Affinity.Show", out bool newSignal))
        {
            if (!first)
            {
                if (!newSignal) show.Set();
                else if (!args.Contains("--background"))
                {
                    Lang.Use("");
                    bool zh = Lang.Now.id == "zh-Hans";
                    MessageBox.Show(zh ? "原版 Cat Cursor 正在运行。请先从任务栏托盘退出原版，再打开亲密版。" :
                        "Please quit the original Cat Cursor from the notification area, then open Cat Cursor Affinity again.",
                        "Cat Cursor 亲密版", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
                return 0;
            }       // already running: just open its window
            AppDomain.CurrentDomain.UnhandledException += (o, e) => SystemPointer.Restore(true);
            AppDomain.CurrentDomain.ProcessExit += (o, e) => SystemPointer.Restore();
            Process.Start(new ProcessStartInfo(Exe, "--guard " + Process.GetCurrentProcess().Id) { UseShellExecute = false });
            Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false);
            var app = new System.Windows.Application { ShutdownMode = System.Windows.ShutdownMode.OnExplicitShutdown };
            var model = new Model(); var overlay = new Overlay(model); tray = new Tray(model, overlay, app);
            model.Toggled += () => { if (model.set.enabled) overlay.Start(); else overlay.Stop(); };
            if (model.set.enabled) overlay.Start();
            if (!args.Contains("--background")) tray.OpenStudio();
            app.SessionEnding += (o, e) => { overlay.Stop(); model.Save(); };
            var wait = ThreadPool.RegisterWaitForSingleObject(show, (o, t) => app.Dispatcher.BeginInvoke(new Action(tray.OpenStudio)), null, -1, false);
            app.Run();
            wait.Unregister(null); overlay.Stop(); model.Save(); tray.Dispose(); return 0;
        }
    }

    /// A second, sleeping copy of the app that gives the arrow back if the first one is killed.
    static int Guard(int pid)
    {
        try { using (var p = Process.GetProcessById(pid)) p.WaitForExit(); } catch (ArgumentException) { }
        Thread.Sleep(150);
        if (!Mutex.TryOpenExisting(Id, out var again)) SystemPointer.Restore(true); else again.Dispose();     // unless it was started anew
        return 0;
    }

    static int told;
    public static void Oops(Exception e)
    {
        try { File.AppendAllText(Path.Combine(Store.Folder, "errors.txt"), DateTime.Now + " " + e + "\n\n"); } catch (IOException) { }
        if (Interlocked.Exchange(ref told, 1) == 0 && Environment.GetEnvironmentVariable("CATCURSOR_DIR") == null)
            MessageBox.Show(Lang.L("error.stopped", "reason", e.Message) + "\n\n" + Lang.L("error.details", "file", Path.Combine(Store.Folder, "errors.txt")), "Cat Cursor", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }
}

/// The icon in the corner of the taskbar, its menu, and the shortcut.
sealed class Tray : NativeWindow, IDisposable
{
    readonly Model model; readonly Overlay overlay; readonly System.Windows.Application app; readonly NotifyIcon icon; Studio studio; string drawn; IntPtr handle;

    public Tray(Model m, Overlay o, System.Windows.Application a)
    {
        model = m; overlay = o; app = a; CreateHandle(new CreateParams());
        Native.RegisterHotKey(Handle, 1, 0x4000 | 1 | 2 | 4, 'C');       // Ctrl + Alt + Shift + C
        icon = new NotifyIcon { Text = "Cat Cursor 亲密版", ContextMenuStrip = new ContextMenuStrip { ImageScalingSize = new Size(28, 28) } };
        icon.MouseDown += (s, e) => overlay.TouchTray();
        icon.MouseUp += (s, e) => overlay.TouchTray();
        icon.MouseClick += (s, e) => { if (e.Button == MouseButtons.Left) OpenStudio(); };
        icon.ContextMenuStrip.Opening += (s, e) => { overlay.TrayOpen = true; Fill(icon.ContextMenuStrip.Items); e.Cancel = false; };
        icon.ContextMenuStrip.Closed += (s, e) => overlay.TrayOpen = false;
        Fill(icon.ContextMenuStrip.Items); Draw(); icon.Visible = true; model.Changed += Draw;
    }
    protected override void WndProc(ref Message m) { if (m.Msg == 0x312) model.Toggle(!model.set.enabled); base.WndProc(ref m); }

    /// The icon follows the chosen style.
    void Draw()
    {
        var s = model.Current; if (drawn == s.Key) return; drawn = s.Key;
        using (var b = Still.Head(s, Math.Max(16, SystemInformation.SmallIconSize.Width))) { var h = b.GetHicon(); icon.Icon = Icon.FromHandle(h); if (handle != IntPtr.Zero) Native.DestroyIcon(handle); handle = h; }
    }
    void Fill(ToolStripItemCollection l)
    {
        void Add(string t, Action a, bool on = false, string keys = null, bool ok = true) => l.Add(new ToolStripMenuItem(t, null, (s, e) => a()) { Checked = on, ShortcutKeyDisplayString = keys, Enabled = ok });
        // Release the images owned by the old style picker on each re-open.
        while (l.Count != 0)
        {
            if (l[0] is ToolStripMenuItem old)
                foreach (ToolStripItem item in old.DropDownItems) item.Image?.Dispose();
            var remove = l[0]; l.RemoveAt(0); remove.Dispose();
        }
        bool enabled = model.set.enabled;
        var status = model.bond.Status;
        var stage = Lang.L("bond.stage." + Math.Min(status.Level, 5));
        string progress = $"{status.Total} / {status.Goal}     " + Lang.L("bond.today", "n", status.Today.ToString());
        l.Add(new ToolStripMenuItem($"♥  {Lang.L("bond.title")}    Lv.{status.Level} · {stage}", null,
            (sender, e) => OpenStudio()) { ShortcutKeyDisplayString = progress, ToolTipText = Lang.L("bond.help") });
        Add(Lang.L("bond.pet"), model.bond.Pet, ok: enabled);
        Add(Lang.L("care.title") + "…", () => { OpenStudio(); studio.OpenCare(); });
        l.Add(new ToolStripSeparator());
        Add(Lang.L(model.set.enabled ? "menu.off" : "menu.on"), () => model.Toggle(!model.set.enabled), false, "Ctrl+Alt+Shift+C"); l.Add(new ToolStripSeparator());
        var styles = new ToolStripMenuItem(Lang.L("menu.style")); ((ToolStripDropDownMenu)styles.DropDown).ImageScalingSize = new Size(28, 28);
        foreach (var s in model.All) { string id = s.id; styles.DropDownItems.Add(new ToolStripMenuItem(s.Title.Replace("&", "&&"), Studio.ThumbPicture(s, 56), (o, e) => model.Select(id)) { Checked = id == model.Current.id }); }
        l.Add(styles);
        Add(Lang.L(overlay.HasYarn ? "menu.yarnAway" : "menu.yarnThrow"), overlay.ToggleYarn, ok: model.set.enabled);
        Add(Lang.L("menu.sounds"), () => { model.set.sounds = !model.set.sounds; model.SaveSoon(); model.Sound(Act.meow); }, model.set.sounds); l.Add(new ToolStripSeparator());
        Add(Lang.L("menu.customize"), OpenStudio); Add(Lang.L("menu.quit"), app.Shutdown);
    }
    internal void CheckMenu(string dir, Action<string, bool> check)
    {
        var menu = icon.ContextMenuStrip;
        int before = model.bond.Status.Total;
        menu.Show(new Point(70, 70)); Application.DoEvents();
        check("tray exposes level and score", menu.Visible && menu.Items[0].Text.Contains("Lv.") &&
              ((ToolStripMenuItem)menu.Items[0]).ShortcutKeyDisplayString.Contains(before + " / "));
        menu.Items[1].PerformClick(); menu.Close(); Application.DoEvents();
        menu.Show(new Point(70, 70)); Application.DoEvents();
        check("tray pet updates score on reopen", model.bond.Status.Total == before + 3 &&
              ((ToolStripMenuItem)menu.Items[0]).ShortcutKeyDisplayString.Contains((before + 3) + " / "));
        using (var image = new Bitmap(menu.Width, menu.Height))
        {
            menu.DrawToBitmap(image, new Rectangle(Point.Empty, menu.Size));
            image.Save(Path.Combine(dir,"tray.png"), System.Drawing.Imaging.ImageFormat.Png);
        }
        menu.Items[2].PerformClick(); menu.Close(); Application.DoEvents();
        check("tray opens reminder settings", studio != null && studio.IsVisible);
        studio?.Close();
    }
    public void OpenStudio()
    {
        if (studio == null) { studio = new Studio(model); studio.Closed += (o, e) => studio = null; System.Windows.Forms.Integration.ElementHost.EnableModelessKeyboardInterop(studio); }
        if (studio.WindowState == System.Windows.WindowState.Minimized) studio.WindowState = System.Windows.WindowState.Normal;
        studio.Show(); studio.Activate();
    }
    public void Dispose() { Native.UnregisterHotKey(Handle, 1); model.Changed -= Draw; icon.Visible = false; icon.ContextMenuStrip?.Dispose(); icon.Dispose(); if (handle != IntPtr.Zero) Native.DestroyIcon(handle); DestroyHandle(); }
}
