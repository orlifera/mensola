using System;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using Kit;

namespace Mensola;

/// A window of glass without a frame, placed in real pixels: the bar, and the cards that open from it.
class Glass : Window
{
    readonly bool takesKeys;
    public IntPtr Handle { get; private set; }
    public Glass(string title, bool takesKeys)
    {
        this.takesKeys = takesKeys; Title = title; WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize; again.Tick += (_, _) => { again.Stop(); Native.InvalidateRect(Handle, IntPtr.Zero, false); }; ShowInTaskbar = false; Topmost = true; ShowActivated = false;
        WindowStartupLocation = WindowStartupLocation.Manual; Left = Top = -32000; Width = Height = 100; FontFamily = Ui.Font; UseLayoutRounding = true;
    }
    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e); Handle = new WindowInteropHelper(this).Handle;
        // A tool window is on every virtual desktop and never in Alt+Tab.
        long style = (long)Native.GetWindowLongPtr(Handle, Native.GWL_EXSTYLE) | Native.WS_EX_TOOLWINDOW | (takesKeys ? 0 : Native.WS_EX_NOACTIVATE);
        Native.SetWindowLongPtr(Handle, Native.GWL_EXSTYLE, (IntPtr)style);
        HwndSource.FromHwnd(Handle)!.AddHook(Hook); Theme.Dress(this); Native.DefWindowProc(Handle, Native.WM_NCACTIVATE, 1, -1);
    }
    IntPtr Hook(IntPtr h, int m, IntPtr w, IntPtr l, ref bool handled)
    {
        // Windows draws the glass of a window that is not in use as a plain colour, and the bar never is in use.
        if (m == Native.WM_NCACTIVATE) { handled = true; return Native.DefWindowProc(h, m, 1, -1); }
        if (m == Native.WM_MOUSEACTIVATE && !takesKeys) { handled = true; return 3; } // no activation, but the click counts
        Hear(m, w); return IntPtr.Zero;
    }
    protected virtual void Hear(int message, IntPtr w) { }
    (int, int) size; readonly DispatcherTimer again = new() { Interval = TimeSpan.FromMilliseconds(120) };
    public void PlaceAt(Native.RECT r)
    {
        Native.SetWindowPos(Handle, Native.HWND_TOPMOST, r.Left, r.Top, r.Width, r.Height, Native.SWP_NOACTIVATE);
        // What WPF paints while the window gets another size can be lost, and it only paints again what changes. So once more, all of it.
        if (size == (r.Width, r.Height) || Host.Env("ONCE") != null) return; size = (r.Width, r.Height); again.Stop(); again.Start();
    }
}
