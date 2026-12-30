using System.Runtime.InteropServices;
using System.Text;

namespace Kit;

public static partial class Native
{
    public const int WM_NCACTIVATE = 0x0086, WM_MOUSEACTIVATE = 0x0021, WM_WINDOWPOSCHANGED = 0x0047, WM_SYSCOMMAND = 0x0112, WM_CLIPBOARDUPDATE = 0x031D, WM_DPICHANGED = 0x02E0;
    [DllImport("user32.dll")] public static extern bool InvalidateRect(IntPtr h, IntPtr part, bool erase);
    [DllImport("user32.dll")] public static extern IntPtr DefWindowProc(IntPtr h, int message, IntPtr w, IntPtr l);

    [StructLayout(LayoutKind.Sequential)] public struct APPBARDATA { public int cbSize; public IntPtr hWnd; public uint uCallbackMessage, uEdge; public RECT rc; public IntPtr lParam; }
    public const uint ABM_NEW = 0, ABM_REMOVE = 1, ABM_QUERYPOS = 2, ABM_SETPOS = 3, ABM_WINDOWPOSCHANGED = 9;
    public const int ABN_POSCHANGED = 1, ABN_FULLSCREENAPP = 2;
    [DllImport("shell32.dll")] public static extern IntPtr SHAppBarMessage(uint message, ref APPBARDATA data);

    [DllImport("user32.dll")] public static extern bool AddClipboardFormatListener(IntPtr h);
    [DllImport("user32.dll")] public static extern bool RemoveClipboardFormatListener(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SendNotifyMessage(IntPtr h, int message, IntPtr w, string l);
    [DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);
    [DllImport("kernel32.dll")] public static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    [StructLayout(LayoutKind.Sequential)] public struct MEMORYSTATUSEX { public uint dwLength, dwMemoryLoad; public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual; }
    [DllImport("kernel32.dll")] public static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX m);

    [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize, dwTime; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO i);
    public static double IdleSeconds() { var i = new LASTINPUTINFO { cbSize = 8 }; return GetLastInputInfo(ref i) ? unchecked((uint)Environment.TickCount - i.dwTime) / 1000.0 : 0; }

    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, EnumWindowsProc proc, IntPtr l);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern int GetApplicationUserModelId(IntPtr process, ref uint length, StringBuilder id);
    /// The id of an app from the Store. Null for ordinary programs.
    public static string? StoreAppOf(uint pid)
    {
        var h = OpenProcess(0x1000, false, pid); if (h == IntPtr.Zero) return null;
        try { uint n = 512; var b = new StringBuilder(512); return GetApplicationUserModelId(h, ref n, b) == 0 ? b.ToString() : null; } finally { CloseHandle(h); }
    }
    /// The process that a window is really about: Store apps live inside a frame that belongs to Windows.
    public static uint ProcessBehind(IntPtr window)
    {
        uint own = ProcessId(window), found = own; if (ClassName(window) != "ApplicationFrameWindow") return own;
        EnumChildWindows(window, (h, _) => { uint p = ProcessId(h); if (p == own) return true; found = p; return false; }, IntPtr.Zero); return found;
    }

    // Icons and names of files and apps

    [ComImport, Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItem
    {
        void BindToHandler(IntPtr ctx, ref Guid handler, ref Guid id, out IntPtr o); void GetParent(out IShellItem o);
        [PreserveSig] int GetDisplayName(uint kind, out IntPtr name);
    }
    [StructLayout(LayoutKind.Sequential)] public struct SIZE { public int W, H; }
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItemImageFactory { [PreserveSig] int GetImage(SIZE size, uint flags, out IntPtr bitmap); }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHCreateItemFromParsingName(string path, IntPtr ctx, ref Guid id, [MarshalAs(UnmanagedType.Interface)] out object? item);
    [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o);
    static object? Item(string path, Type kind) { var id = kind.GUID; return SHCreateItemFromParsingName(path, IntPtr.Zero, ref id, out var o) == 0 ? o : null; }
    public static string? ShellName(string path)
    {
        if (Item(path, typeof(IShellItem)) is not IShellItem i || i.GetDisplayName(0, out var p) != 0) return null;
        try { return Marshal.PtrToStringUni(p); } finally { Marshal.FreeCoTaskMem(p); }
    }
    /// A bitmap that the caller has to delete, or zero.
    public static IntPtr ShellImage(string path, int size) => Item(path, typeof(IShellItemImageFactory)) is IShellItemImageFactory f && f.GetImage(new SIZE { W = size, H = size }, 0x4 /* the icon, not a thumbnail */, out var b) == 0 ? b : IntPtr.Zero;

    // The Credential Manager

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct CREDENTIAL { public uint Flags, Type; public string TargetName; public string? Comment; public long LastWritten; public int BlobSize; public IntPtr Blob; public uint Persist; public int AttributeCount; public IntPtr Attributes; public string? TargetAlias, UserName; }
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CredWrite(ref CREDENTIAL c, uint flags);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CredRead(string target, uint type, uint flags, out IntPtr c);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern bool CredDelete(string target, uint type, uint flags);
    [DllImport("advapi32.dll")] static extern void CredFree(IntPtr c);
    public static bool KeepSecret(string name, string value)
    {
        var b = Encoding.Unicode.GetBytes(value); var p = Marshal.AllocHGlobal(b.Length);
        try { Marshal.Copy(b, 0, p, b.Length); var c = new CREDENTIAL { Type = 1, TargetName = name, UserName = "Mensola", Blob = p, BlobSize = b.Length, Persist = 2 /* this PC only */ }; return CredWrite(ref c, 0); }
        finally { for (int i = 0; i < b.Length; i++) Marshal.WriteByte(p, i, 0); Marshal.FreeHGlobal(p); }
    }
    public static string? ReadSecret(string name)
    {
        if (!CredRead(name, 1, 0, out var p)) return null;
        try { var c = Marshal.PtrToStructure<CREDENTIAL>(p); return Marshal.PtrToStringUni(c.Blob, c.BlobSize / 2); } finally { CredFree(p); }
    }
    public static void ForgetSecret(string name) => CredDelete(name, 1, 0);
}
