using System.Windows;
using System.Windows.Threading;
using Microsoft.Win32;

namespace Mensola;

/// All the bars, one per chosen display, and the reasons they may be out of sight.
static class Shelf
{
    static readonly Dictionary<string, Bar> bars = []; static readonly List<Native.WinEventProc> kept = []; static IntPtr moves; static uint watched; static string layout = "";
    static readonly DispatcherTimer pointer = new() { Interval = TimeSpan.FromMilliseconds(250) }, settle = new() { Interval = TimeSpan.FromMilliseconds(250) };
    public static bool HiddenByUser { get; private set; }
    /// Tiles can be dragged to a new place and do nothing else. Not saved.
    public static bool Editing { get; private set; }
    /// Above zero while a menu, a file window or the loupe is open on behalf of a card.
    public static int Hold;
    public static bool Seen => bars.Values.Any(b => b.Seen);
    /// The tiles on the bar, in order, without any that this version cannot draw.
    public static List<string> Drawn => App.State.Profile.Widgets.Where(w => Widgets.Info(w.Type) != null).Select(w => w.Id).ToList();
    public static void Step(string id, int n) { var d = Drawn; int i = d.IndexOf(id); if (i >= 0 && i + n >= 0 && i + n < d.Count) App.Store.Update(s => s.Arrange(id, d[i + n], n > 0)); }

    public static void Start()
    {
        var d = Dispatcher.CurrentDispatcher; layout = Signature; Rebuild();
        App.Store.Changed += () => { if (Signature is var s && s != layout) { bool theme = !s.EndsWith(layout.Split('|')[^1]); layout = s; if (theme) Dress(); Rebuild(); } Pulse.Raise(); };
        SystemEvents.DisplaySettingsChanged += (_, _) => d.BeginInvoke(Rebuild);
        SystemEvents.UserPreferenceChanged += (_, _) => d.BeginInvoke(() => { Dress(); foreach (var b in bars.Values) b.Soon(); Pulse.Raise(); });
        int created = (int)Native.RegisterWindowMessage("TaskbarCreated"); Messages.Watch((IntPtr h, int m, IntPtr w, IntPtr l, ref bool handled) => { if (m == created) foreach (var b in bars.Values) b.Forgotten(); return IntPtr.Zero; });
        pointer.Tick += (_, _) => { if (HiddenByUser) return; Native.GetCursorPos(out var p); foreach (var b in bars.Values) b.Pointer(p.X, p.Y); };
        settle.Tick += (_, _) => { settle.Stop(); CheckFullScreen(); }; Hook(Native.EVENT_SYSTEM_FOREGROUND, 0); LookForFullScreen();
        // Windows takes the space back by itself if the app dies; this is for every other way to end.
        Application.Current.Exit += (_, _) => Release(); AppDomain.CurrentDomain.ProcessExit += (_, _) => Release(); Application.Current.SessionEnding += (_, _) => Release();
    }
    static void Release() { foreach (var b in bars.Values) b.Release(); }
    static string Signature { get { var s = App.State; return $"{s.Edge} {s.Align} {s.Display} {s.Size} {s.Autohide} {s.Reserve} {s.FullscreenHide}|{s.Theme}"; } }
    static void Dress() { Look.Apply(); Application.Current.Dispatcher.BeginInvoke(DispatcherPriority.Loaded, () => { foreach (Window w in Application.Current.Windows) if (w is Glass) Theme.Dress(w); }); }

    static void Rebuild()
    {
        var all = Display.All(); var want = App.State.Display; var targets = want == "all" ? all : [all.FirstOrDefault(d => d.Id == want) ?? all.FirstOrDefault(d => d.Primary) ?? all[0]];
        foreach (var gone in bars.Keys.Except(targets.Select(t => t.Id)).ToList()) { bars[gone].Destroy(); bars.Remove(gone); }
        foreach (var t in targets) if (bars.TryGetValue(t.Id, out var b)) b.Soon(); else bars[t.Id] = new Bar(t.Id);
        if (App.State.Autohide) pointer.Start(); else { pointer.Stop(); foreach (var b in bars.Values) b.Come(); }
        CheckFullScreen();
    }
    public static void Hide(bool on) { HiddenByUser = on; if (on) Edit(false); foreach (var b in bars.Values) { if (!on) b.Come(); b.Apply(); b.Soon(); } Pulse.Raise(); }
    public static void Edit(bool on) { if (on == Editing) return; Editing = on; CloseCards(); if (on && HiddenByUser) Hide(false); Pulse.Raise(); }
    public static void CloseCards() { foreach (var b in bars.Values) b.CloseCard(); }
    public static void OpenCard(string id) => bars.Values.FirstOrDefault()?.Open(id);

    // Programs in full screen

    static IntPtr Hook(uint what, uint process)
    {
        Native.WinEventProc p = (_, e, h, o, _, _, _) =>
        {
            if (o != Native.OBJID_WINDOW) return; if (e == Native.EVENT_SYSTEM_FOREGROUND) Follow(h); LookForFullScreen();
        }; if (process == 0) kept.Add(p); else moved = p;
        return Native.SetWinEventHook(what, what, IntPtr.Zero, p, process, 0, Native.WINEVENT_OUTOFCONTEXT | Native.WINEVENT_SKIPOWNPROCESS);
    }
    static Native.WinEventProc? moved;
    /// Only the program in front is followed closely: it may go into full screen without another window coming up.
    static void Follow(IntPtr window)
    {
        uint pid = Native.ProcessId(window); if (pid == watched) return; watched = pid; if (moves != IntPtr.Zero) Native.UnhookWinEvent(moves); moves = pid == 0 || pid == Environment.ProcessId ? IntPtr.Zero : Hook(Native.EVENT_OBJECT_LOCATIONCHANGE, pid);
    }
    public static void LookForFullScreen() { if (!settle.IsEnabled) settle.Start(); }
    static void CheckFullScreen() { if (moves == IntPtr.Zero) Follow(Native.GetForegroundWindow()); foreach (var (id, b) in bars) { bool c = Fills(id); if (c != b.Covered) { b.Covered = c; if (c) Edit(false); } b.Apply(); } }
    /// Is the frontmost real window of a display as large as the display?
    static bool Fills(string display)
    {
        if (Display.All().FirstOrDefault(d => d.Id == display) is not { } d) return false; var screen = new Box(d.Bounds.Left, d.Bounds.Top, d.Bounds.Width, d.Bounds.Height); bool found = false; uint own = (uint)Environment.ProcessId;
        Native.EnumWindows((h, _) =>
        {
            if (!Native.IsWindowVisible(h) || Native.IsIconic(h) || Native.IsCloaked(h) || Native.ProcessId(h) == own || Native.MonitorFromWindow(h, Native.MONITOR_DEFAULTTONULL) != d.Handle) return true;
            if (((long)Native.GetWindowLongPtr(h, Native.GWL_EXSTYLE) & (Native.WS_EX_TOOLWINDOW | Native.WS_EX_NOACTIVATE | Native.WS_EX_TRANSPARENT)) != 0) return true;
            Native.GetWindowRect(h, out var r); var kind = Native.ClassName(h); bool titled = ((long)Native.GetWindowLongPtr(h, Native.GWL_STYLE) & Native.WS_CAPTION) == Native.WS_CAPTION;
            if (FullScreen.Is(new(r.Left, r.Top, r.Width, r.Height), screen, kind, Native.IsZoomed(h), titled)) { found = true; return false; }
            return !titled && kind is not ("Progman" or "WorkerW"); // small windows without a title, such as a hint, can lie over a film
        }, IntPtr.Zero); return found;
    }

    /// For the report of the settings. Nothing of the person's own is in it.
    public static string Report()
    {
        var s = App.State; return string.Join(Environment.NewLine, new[] { $"Mensola {Host.Version} · {Environment.OSVersion.VersionString} · {System.Runtime.InteropServices.RuntimeInformation.ProcessArchitecture}", $"settings: edge {s.Edge}, align {s.Align}, size {s.Size}, display {s.Display}, reserve {s.Reserve}, slide away {s.Autohide}, hide in full screen {s.FullscreenHide}", $"hidden by me: {HiddenByUser} · last save: {(App.Store.Saved ? "fine" : "failed")}" }
            .Concat(Display.All().Select(d => $"display {d.Id}: {Text(d.Bounds)} usable {Text(d.Work)} scale {d.Scale}")).Concat(bars.Select(b => { Native.GetWindowRect(b.Value.Handle, out var r); return $"bar on {b.Key}: {Text(r)} seen {b.Value.Seen} covered {b.Value.Covered}"; })));
    }
    static string Text(Native.RECT r) => $"{r.Left} {r.Top} {r.Width}x{r.Height}";
}

/// The menus of the bar and of the icon next to the clock.
static class Menus
{
    static System.Windows.Controls.MenuItem Item(string text, Action go, bool on = false, bool able = true) { var i = new System.Windows.Controls.MenuItem { Header = text, IsChecked = on, IsEnabled = able }; i.Click += (_, _) => go(); return i; }
    static void Open(System.Windows.Controls.ContextMenu m, UIElement? at)
    {
        Shelf.Hold++; m.Closed += (_, _) => Shelf.Hold--; m.PlacementTarget = at; m.Placement = System.Windows.Controls.Primitives.PlacementMode.MousePoint;
        // In front, so that a click elsewhere closes it: neither the bar nor the icon takes the front.
        m.Opened += (_, _) => { if (PresentationSource.FromVisual(m) is System.Windows.Interop.HwndSource h) Native.SetForegroundWindow(h.Handle); }; m.IsOpen = true;
    }
    public static void Bar(UIElement bar, string? id)
    {
        var m = new System.Windows.Controls.ContextMenu();
        if (id != null && App.State.Widget(id) is { } w && Widgets.Info(w.Type) is { } i)
        {
            if (i.Edit) m.Items.Add(Item("Edit apps…", () => SettingsWindow.EditLauncher(id)));
            if (i.Bare(w) && i.Card != null) m.Items.Add(Item(i.Name + "…", () => Shelf.OpenCard(id)));
            if (Shelf.Editing) { var d = Shelf.Drawn; int n = d.IndexOf(id); m.Items.Add(Item("Move back", () => Shelf.Step(id, -1), able: n > 0)); m.Items.Add(Item("Move forward", () => Shelf.Step(id, 1), able: n < d.Count - 1)); }
            if (!i.NoSize) { var s = new System.Windows.Controls.MenuItem { Header = "Size" }; foreach (var (v, t) in Widgets.Sizes) s.Items.Add(Item(t, () => App.Store.Update(x => x.Edit(id, y => y with { Size = v })), w.Look == v)); m.Items.Add(s); }
            m.Items.Add(Item("Remove from bar", () => App.Store.Update(s => s.Remove(id)))); m.Items.Add(new System.Windows.Controls.Separator());
        }
        m.Items.Add(Item(Shelf.Editing ? "Done editing" : "Edit bar", () => Shelf.Edit(!Shelf.Editing))); m.Items.Add(Item("Add widgets…", () => SettingsWindow.Show("Widgets"))); m.Items.Add(Item("Hide bar", () => Shelf.Hide(true))); m.Items.Add(Item("Quit Mensola", Host.Quit)); Open(m, bar);
    }
    public static void Tray()
    {
        var m = new System.Windows.Controls.ContextMenu(); m.Items.Add(Item(Shelf.HiddenByUser ? "Show bar" : "Hide bar", () => Shelf.Hide(!Shelf.HiddenByUser))); m.Items.Add(new System.Windows.Controls.Separator());
        foreach (var p in App.State.Profiles) m.Items.Add(Item(p.Name, () => App.Store.Update(s => s with { Active = p.Id }), p.Id == App.State.Active)); m.Items.Add(new System.Windows.Controls.Separator());
        m.Items.Add(Item("Settings…", () => SettingsWindow.Show())); m.Items.Add(Item("Quit Mensola", Host.Quit)); Open(m, null);
    }
}
