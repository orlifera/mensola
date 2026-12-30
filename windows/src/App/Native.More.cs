using System;
using System.Runtime.InteropServices;
using System.Text;

namespace Kit;

public static partial class Native
{
    public const int WM_NCACTIVATE = 0x0086, WM_MOUSEACTIVATE = 0x0021, WM_WINDOWPOSCHANGED = 0x0047, WM_SYSCOMMAND = 0x0112, WM_CLIPBOARDUPDATE = 0x031D, WM_DPICHANGED = 0x02E0;
    [DllImport("user32.dll")] public static extern IntPtr DefWindowProc(IntPtr h, int message, IntPtr w, IntPtr l);

    [StructLayout(LayoutKind.Sequential)] public struct APPBARDATA { public int cbSize; public IntPtr hWnd; public uint uCallbackMessage, uEdge; public RECT rc; public IntPtr lParam; }
    public const uint ABM_NEW = 0, ABM_REMOVE = 1, ABM_QUERYPOS = 2, ABM_SETPOS = 3, ABM_WINDOWPOSCHANGED = 9;
    public const int ABN_POSCHANGED = 1, ABN_FULLSCREENAPP = 2;
    [DllImport("shell32.dll")] public static extern IntPtr SHAppBarMessage(uint message, ref APPBARDATA data);
}
