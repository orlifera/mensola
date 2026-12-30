using System.IO;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Win32;

namespace Mensola;

/// Everything that follows the clock, on one timer: the time on the tiles, the end of a focus session, reminders,
/// readings and the list of most used apps. Each time it looks at the clock again and works out the next wait.
static class Rounds
{
    static Beat beat = new(); static readonly DispatcherTimer timer = new(DispatcherPriority.Normal); static readonly Dictionary<string, double> pending = [];

    public static void Start()
    {
        timer.Tick += (_, _) => Look(); App.Store.Changed += Look; var d = Dispatcher.CurrentDispatcher;
        // The moments when the time on show can be wrong.
        SystemEvents.PowerModeChanged += (_, e) => { if (e.Mode == PowerModes.Resume) d.BeginInvoke(Again); };
        SystemEvents.SessionSwitch += (_, _) => d.BeginInvoke(Again); SystemEvents.TimeChanged += (_, _) => d.BeginInvoke(Again);
        Application.Current.Exit += (_, _) => SaveUsage(); Look();
    }
    static void Again() { TimeZoneInfo.ClearCachedData(); beat = new(); Look(); Pulse.Raise(); }

    public static void Look()
    {
        timer.Stop(); long now = App.Now.ToUnixTimeMilliseconds(); bool draw = false;
        if (beat.Began(60, now)) { draw = true; Minute(); }
        if (App.Data.Focus is var f && f.Over(App.Now)) { App.Edit(d => d with { Focus = d.Focus.Finish() }); App.Say("Focus session finished", $"{f.Minutes} minutes done. Time for a break."); }
        bool seconds = App.Data.Focus.Running && Shelf.Seen, readings = App.State.Uses("system") && Shelf.Seen, usage = App.State.Profiles.Any(p => p.Widgets.Any(w => w.Type == "topapps"));
        if (seconds && beat.Began(1, now)) draw = true;
        if (readings && beat.Began(3, now)) { Readings.Read(); draw = true; }
        if (usage && beat.Began(5, now)) Sample();
        if (draw) Pulse.Raise();
        List<int> rhythms = [60]; if (seconds) rhythms.Add(1); if (readings) rhythms.Add(3); if (usage) rhythms.Add(5);
        timer.Interval = TimeSpan.FromMilliseconds(Beat.Wait(App.Now.ToUnixTimeMilliseconds(), rhythms, App.Data.Focus.Running ? App.Data.Focus.EndsAt : null)); timer.Start();
    }
    static void Minute()
    {
        SaveUsage(); var today = Day.Key(App.Now);
        App.Edit(d => d with { Focus = d.Focus.Day == today ? d.Focus : d.Focus with { Day = today, Done = 0 }, Water = d.Water.Day == today ? d.Water : d.Water with { Day = today, Glasses = 0 } });
        var w = App.Data.Water; if (!App.State.Uses("water") || !w.ReminderDue(App.Now)) return;
        if (w.Last > 0) App.Say("Time for some water", $"{w.Glasses} of {w.Goal} glasses today."); App.Edit(d => d with { Water = d.Water with { Last = App.Now.ToUnixTimeMilliseconds() } });
    }

    // Most used

    static readonly HashSet<string> shell = new(StringComparer.OrdinalIgnoreCase) { "LockApp.exe", "LogonUI.exe", "SearchHost.exe", "SearchApp.exe", "StartMenuExperienceHost.exe", "ShellExperienceHost.exe", "ApplicationFrameHost.exe", "TextInputHost.exe" };
    static void Sample()
    {
        if (Native.IdleSeconds() >= 120) return; var w = Native.GetForegroundWindow(); if (w == IntPtr.Zero) return;
        uint pid = Native.ProcessBehind(w); if (pid == Environment.ProcessId || Native.ProgramOf(pid) is not { } file) return; var name = Path.GetFileName(file);
        // The desktop and the taskbar belong to Explorer too.
        if (shell.Contains(name) || name.Equals("explorer.exe", StringComparison.OrdinalIgnoreCase) && Native.ClassName(w) != "CabinetWClass") return;
        var key = Native.StoreAppOf(pid) is { } id ? Apps.Folder + id : file; pending[key] = pending.GetValueOrDefault(key) + 5;
    }
    static void SaveUsage()
    {
        if (pending.Count == 0) return; var p = new Dictionary<string, double>(pending); pending.Clear(); App.Edit(d => d with { Usage = Usage.Add(d.Usage, Day.Key(App.Now), p) });
    }
    public static void ClearUsage() { pending.Clear(); App.Edit(d => d with { Usage = [] }); }
}
