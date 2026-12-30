using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Imaging;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

namespace Mensola;

/// Names and icons of programs, Store apps, files and folders.
static class Apps
{
    public const string Folder = @"shell:AppsFolder\";
    static readonly Dictionary<string, BitmapSource?> icons = []; static readonly Dictionary<string, string> names = [];

    /// Null until it is read, which happens in the background: a file on a sleeping network drive can take long.
    public static BitmapSource? Icon(string target)
    {
        if (icons.TryGetValue(target, out var i)) return i; icons[target] = null;
        App.Run(async () => { if (await Task.Run(() => Read(target)) is { } b) { icons[target] = b; Pulse.Raise(); } }); return null;
    }
    /// Reads it now, for pictures.
    public static void Preload(string target) => icons[target] = Read(target);
    static BitmapSource? Read(string target)
    {
        var h = Native.ShellImage(target, 96); if (h == IntPtr.Zero) return null;
        try { var b = Imaging.CreateBitmapSourceFromHBitmap(h, IntPtr.Zero, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions()); b.Freeze(); return b; } finally { Native.DeleteObject(h); }
    }
    public static string Name(string target)
    {
        if (names.TryGetValue(target, out var n)) return n;
        if (target.StartsWith(Folder)) n = Native.ShellName(target) ?? target[Folder.Length..].Split('!')[0].Split('_')[0].Split('.')[^1];
        else if (Path.GetFileName(target).Equals("explorer.exe", StringComparison.OrdinalIgnoreCase)) n = "File Explorer";
        else if (target.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) try { n = FileVersionInfo.GetVersionInfo(target).FileDescription; } catch (Exception e) when (e is IOException or ArgumentException) { }
        if (string.IsNullOrWhiteSpace(n)) n = target.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) || target.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase) ? Path.GetFileNameWithoutExtension(target) : Path.GetFileName(target.TrimEnd('\\')) is { Length: > 0 } f ? f : target;
        return names[target] = n.Trim();
    }
    /// The apps of the Start menu. Slow, so not on the interface thread.
    public static Task<List<Shortcut>> Installed()
    {
        var done = new TaskCompletionSource<List<Shortcut>>();
        var t = new System.Threading.Thread(() =>
        {
            var l = new List<Shortcut>();
            try
            {
                dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")!)!;
                foreach (dynamic i in shell.NameSpace("shell:AppsFolder").Items()) if ((string)i.Name is { Length: > 0 } name && (string)i.Path is { Length: > 0 } path) l.Add(new("app", Folder + path, name));
            }
            catch (Exception e) { Host.Log("the list of apps could not be read: " + e.Message); }
            done.SetResult(l.OrderBy(x => x.Name, StringComparer.CurrentCultureIgnoreCase).ToList());
        }) { IsBackground = true }; t.SetApartmentState(System.Threading.ApartmentState.STA); t.Start(); return done.Task;
    }
    /// What the launcher starts with: what every Windows has.
    public static List<Shortcut> First()
    {
        string win = Environment.GetFolderPath(Environment.SpecialFolder.Windows), x86 = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);
        return new[] { Path.Combine(win, "explorer.exe"), Path.Combine(x86, @"Microsoft\Edge\Application\msedge.exe"), Path.Combine(win, "notepad.exe"), Path.Combine(win, @"System32\mspaint.exe") }.Where(File.Exists).Select(f => new Shortcut("path", f, Name(f))).ToList();
    }
}

/// Pictures chosen for web links. Copied and shrunk, so the original can be moved or deleted.
static class LinkIcons
{
    static readonly Dictionary<string, BitmapSource?> cache = []; static string Folder => Path.Combine(Host.DataFolder, "icons");
    static bool Unusable(Exception e) => e is IOException or NotSupportedException or UnauthorizedAccessException or COMException or ArgumentException or OverflowException;
    static BitmapSource Load(string file) { var b = new BitmapImage(); b.BeginInit(); b.CacheOption = BitmapCacheOption.OnLoad; b.UriSource = new Uri(file); b.DecodePixelWidth = 256; b.EndInit(); b.Freeze(); return b; }
    public static BitmapSource? Of(string name)
    {
        if (cache.TryGetValue(name, out var i)) return i;
        try { i = Load(Path.Combine(Folder, name)); } catch (Exception e) when (Unusable(e)) { }
        return cache[name] = i;
    }
    /// The name to keep with the link, or nothing if the file is not a picture or cannot be saved.
    public static string? Add(string file)
    {
        try { var name = Guid.NewGuid() + ".png"; Directory.CreateDirectory(Folder); var e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(Load(file))); using var f = File.Create(Path.Combine(Folder, name)); e.Save(f); return name; }
        catch (Exception e) when (Unusable(e)) { return null; }
    }
    public static void Remove(string? name) { if (name == null) return; cache.Remove(name); try { File.Delete(Path.Combine(Folder, name)); } catch (Exception e) when (Unusable(e)) { } }
}

/// Processor, memory, disk and battery.
static class Readings
{
    public sealed record Reading(int Cpu, int Memory, double Used, double Total, double Free, double Disk, int? Battery, bool Plugged, TimeSpan Up);
    public static Reading? Now; static (long Idle, long All) last;
    public static void Read()
    {
        var sw = Stopwatch.StartNew(); double T() { var t = sw.Elapsed.TotalMilliseconds; sw.Restart(); return Math.Round(t, 1); } double Cpu() => Process.GetCurrentProcess().TotalProcessorTime.TotalMilliseconds;
        Host.Log($"cpu before {Cpu()}"); T();
        if (!Native.GetSystemTimes(out long idle, out long kernel, out long user)) return; long all = kernel + user; // the kernel time has the idle time in it
        var w = last; last = (idle, all); // the first reading is the average since the PC started
        int cpu = all > w.All ? (int)Math.Clamp(Math.Round(100.0 * (1 - (double)(idle - w.Idle) / (all - w.All))), 0, 100) : 0;
        var m = new Native.MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<Native.MEMORYSTATUSEX>() }; Native.GlobalMemoryStatusEx(ref m);
        var t1 = T(); double free = 0, disk = 0; try { var d = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)!); free = d.AvailableFreeSpace; disk = d.TotalSize; } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        var t2 = T(); var p = Forms.SystemInformation.PowerStatus; bool has = (p.BatteryChargeStatus & Forms.BatteryChargeStatus.NoSystemBattery) == 0 && p.BatteryLifePercent <= 1;
        Now = new(cpu, (int)m.dwMemoryLoad, m.ullTotalPhys - m.ullAvailPhys, m.ullTotalPhys, free, disk, has ? (int)Math.Round(p.BatteryLifePercent * 100) : null, p.PowerLineStatus == Forms.PowerLineStatus.Online, TimeSpan.FromMilliseconds(Environment.TickCount64));
        var t3 = T(); Host.Log($"times {t1} disk {t2} power {t3} cpu {Cpu()}"); App.Run(async () => { await Task.Delay(300); Host.Log($"after drawing: cpu {Cpu()}, main thread {T()}"); });
    }
}

/// The last 30 texts copied. Kept in memory only.
static class Clips
{
    public static List<string> Items = []; static bool on; static int turn;
    public static void Start()
    {
        Messages.Watch((IntPtr h, int m, IntPtr w, IntPtr l, ref bool handled) => { if (m == Native.WM_CLIPBOARDUPDATE) App.Run(Read); return IntPtr.Zero; }); App.Store.Changed += Adjust; Adjust();
    }
    static void Adjust()
    {
        bool use = App.State.Uses("clipboard"); if (use == on) return; on = use;
        if (use) Native.AddClipboardFormatListener(Messages.Handle); else Native.RemoveClipboardFormatListener(Messages.Handle);
    }
    static async Task Read()
    {
        int mine = ++turn;
        for (int n = 0; n < 5; n++)
        {
            await Task.Delay(60); if (mine != turn) return;
            try
            {
                var d = Clipboard.GetDataObject(); if (d == null) return; int? keep = null; var formats = d.GetFormats(false);
                if (formats.Contains("CanIncludeInClipboardHistory") && d.GetData("CanIncludeInClipboardHistory") is MemoryStream s && s.Length >= 4) keep = BitConverter.ToInt32(s.ToArray(), 0);
                if (Secret.Marked(formats, keep) || !d.GetDataPresent(DataFormats.UnicodeText) || d.GetData(DataFormats.UnicodeText) is not string t || string.IsNullOrWhiteSpace(t) || t.Length > 20000) return;
                Items = Items.Where(x => x != t).Prepend(t).Take(30).ToList(); Pulse.Raise(); return;
            }
            catch (COMException) { } // another program has it open: a moment later
        }
    }
}

/// Things about the PC to switch from a card.
static class Controls
{
    const string Personalize = @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
    public static bool Awake { get; private set; }
    /// Holds until it is switched off or the app ends: Windows drops it by itself then.
    public static void SetAwake(bool on) { if (Native.SetThreadExecutionState(on ? 0x80000003 : 0x80000000) != 0) Awake = on; Pulse.Raise(); }
    /// Both for the apps and for the taskbar.
    public static void ToggleDark()
    {
        using (var k = Registry.CurrentUser.CreateSubKey(Personalize)) { int v = k.GetValue("AppsUseLightTheme") is 0 ? 1 : 0; k.SetValue("AppsUseLightTheme", v); k.SetValue("SystemUsesLightTheme", v); }
        Native.SendNotifyMessage(Native.HWND_BROADCAST, Native.WM_SETTINGCHANGE, IntPtr.Zero, "ImmersiveColorSet");
    }
    public static void Screenshot() => App.Open("ms-screenclip:", "the Snipping Tool");
    /// A little later, or letting go of the mouse button would wake it again.
    public static void ScreenOff() => App.Run(async () => { await Task.Delay(700); Native.DefWindowProc(Messages.Handle, Native.WM_SYSCOMMAND, 0xF170, 2); });
}

/// The volume of the current output, from 0 to 1. Null when there is no output.
static class Volume
{
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class Enumerator { }
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IEnumerator { [PreserveSig] int EnumAudioEndpoints(int flow, int state, out IntPtr o); [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IDevice device); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevice { [PreserveSig] int Activate(ref Guid id, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IVolume
    {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr n); [PreserveSig] int UnregisterControlChangeNotify(IntPtr n); [PreserveSig] int GetChannelCount(out int n);
        [PreserveSig] int SetMasterVolumeLevel(float db, IntPtr ctx); [PreserveSig] int SetMasterVolumeLevelScalar(float v, IntPtr ctx); [PreserveSig] int GetMasterVolumeLevel(out float db); [PreserveSig] int GetMasterVolumeLevelScalar(out float v);
        [PreserveSig] int SetChannelVolumeLevel(int c, float db, IntPtr ctx); [PreserveSig] int SetChannelVolumeLevelScalar(int c, float v, IntPtr ctx); [PreserveSig] int GetChannelVolumeLevel(int c, out float db); [PreserveSig] int GetChannelVolumeLevelScalar(int c, out float v);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool on, IntPtr ctx);
    }
    static IVolume? Output()
    {
        try
        {
            if (((IEnumerator)new Enumerator()).GetDefaultAudioEndpoint(0, 1, out var d) != 0) return null;
            var id = typeof(IVolume).GUID; return d.Activate(ref id, 23, IntPtr.Zero, out var o) == 0 ? o as IVolume : null;
        }
        catch (COMException) { return null; }
    }
    public static double? Get() => Output() is { } v && v.GetMasterVolumeLevelScalar(out float n) == 0 ? n : null;
    public static void Set(double to) { if (Output() is not { } v) return; v.SetMasterVolumeLevelScalar((float)Math.Clamp(to, 0, 1), IntPtr.Zero); v.SetMute(false, IntPtr.Zero); }
}

sealed class Vault(string name) : ISecret
{
    readonly string name = $"Mensola/{name}{(Host.CustomData == null ? "" : ".dev")}";
    public string? Read() => Native.ReadSecret(name);
    public void Save(string value) { if (!Native.KeepSecret(name, value)) throw new Problem("Windows refused to keep it"); }
    public void Clear() => Native.ForgetSecret(name);
}
/// The accounts that the person has connected.
static class Accounts
{
    public static readonly GitHubClient GitHub = new(Host.DataFolder, new Vault("github-token"), Net.Client());
    public static readonly SupabaseClient Supabase = new(Host.DataFolder, new Vault("supabase-session"), Net.Client());
    /// Invented ones, for pictures.
    public static GitHubClient.State? GitSample; public static SupabaseClient.State? SupaSample;
    public static GitHubClient.State Git => GitSample ?? GitHub.Status();
    public static SupabaseClient.State Supa => SupaSample ?? Supabase.Status();
}

/// The widget codes added on this PC. Without a code there is no trace of the widget anywhere in the app.
static class PrivateWidgets
{
    public static readonly List<PrivateWidget> List = []; static readonly List<string> codes = []; static string FilePath => Path.Combine(Host.DataFolder, "widgets.json");
    public static void Start()
    {
        List<string>? saved = null; try { saved = System.Text.Json.JsonSerializer.Deserialize<List<string>>(File.ReadAllText(FilePath)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException) { }
        foreach (var c in saved ?? []) try { var w = PrivateWidget.Read(c); if (Free(w.Type)) { List.Add(w); codes.Add(c); } } catch (Problem) { }
    }
    static bool Free(string type) => Widgets.BuiltIn.All(w => w.Type != type) && List.All(w => w.Type != type);
    /// Adds the widget a code describes, or replaces an earlier version of it.
    public static PrivateWidget Add(string code)
    {
        var w = PrivateWidget.Read(code); int i = List.FindIndex(x => x.Type == w.Type);
        if (i >= 0) { List[i] = w; codes[i] = code; } else { if (!Free(w.Type) || List.Count >= 12) throw new Problem("That widget code cannot be added"); List.Add(w); codes.Add(code); }
        Save(); return w;
    }
    /// Its tiles go too, but come back in place when the code is added again.
    public static void Remove(string type) { int i = List.FindIndex(x => x.Type == type); if (i < 0) return; Shelf.CloseCards(); List.RemoveAt(i); codes.RemoveAt(i); Save(); }
    static void Save()
    {
        try { File.WriteAllText(FilePath, System.Text.Json.JsonSerializer.Serialize(codes)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Host.Log("could not save the widget codes: " + e.Message); }
        Pulse.Raise();
    }
}
