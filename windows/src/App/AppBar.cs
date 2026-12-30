using System;
using System.Runtime.InteropServices;
using Kit;
using Mensola.Core;

namespace Mensola;

/// Asks Windows to keep a strip along a screen edge free of other windows, the way it does for the taskbar.
/// All in real pixels. The window that belongs to it must pass its messages to Hear.
sealed class AppBar
{
    static readonly uint message = Native.RegisterWindowMessage("app.mensola.appbar");
    readonly IntPtr window; Native.RECT asked, given; uint edge; bool on;
    /// Another bar or the taskbar has moved: ask again.
    public event Action? Changed;
    public AppBar(IntPtr window) { this.window = window; }
    public Native.RECT? Strip => on ? given : null;

    Native.APPBARDATA Data(Native.RECT r = default) => new() { cbSize = Marshal.SizeOf<Native.APPBARDATA>(), hWnd = window, uCallbackMessage = message, uEdge = edge, rc = r };

    /// Reserves a strip as thick as asked, next to the taskbar if that is on the same edge. The strip that Windows gives.
    public Native.RECT Reserve(Native.RECT screen, Edge at, int thickness)
    {
        if (!on) { var d = Data(); on = Native.SHAppBarMessage(Native.ABM_NEW, ref d) != 0; given = asked = default; }
        edge = at switch { Edge.Left => 0, Edge.Top => 1, Edge.Right => 2, _ => 3 };
        var q = Data(Cut(screen, at, thickness)); Native.SHAppBarMessage(Native.ABM_QUERYPOS, ref q);
        var r = Cut(q.rc, at, thickness); if (Same(r, asked)) return given; // asking again for the same would tell every other bar for nothing
        asked = r; var s = Data(r); Native.SHAppBarMessage(Native.ABM_SETPOS, ref s); return given = s.rc;
    }
    static bool Same(Native.RECT a, Native.RECT b) => a.Left == b.Left && a.Top == b.Top && a.Right == b.Right && a.Bottom == b.Bottom;
    /// The part of a rectangle along one of its edges.
    static Native.RECT Cut(Native.RECT r, Edge at, int n)
    {
        switch (at) { case Edge.Left: r.Right = r.Left + n; break; case Edge.Top: r.Bottom = r.Top + n; break; case Edge.Right: r.Left = r.Right - n; break; default: r.Top = r.Bottom - n; break; }
        return r;
    }
    public void Release() { if (!on) return; on = false; var d = Data(); Native.SHAppBarMessage(Native.ABM_REMOVE, ref d); }
    /// Explorer started again and has forgotten every bar.
    public void Forgotten() { on = false; }
    public void Hear(int m, IntPtr w)
    {
        if (m == Native.WM_WINDOWPOSCHANGED && on) { var d = Data(); Native.SHAppBarMessage(Native.ABM_WINDOWPOSCHANGED, ref d); }
        else if (m == (int)message && (int)w is Native.ABN_POSCHANGED or Native.ABN_FULLSCREENAPP) Changed?.Invoke();
    }
}
