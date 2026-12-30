using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace Mensola;

/// A picture of all displays, frozen, with a loupe at the pointer. A click takes the colour; Escape or a right click takes none.
sealed class ColorPicker : Form
{
    const int Cells = 11, Cell = 12; readonly Bitmap screen; readonly Rectangle all = SystemInformation.VirtualScreen; Rectangle loupe; Point at; Color? picked;
    ColorPicker()
    {
        screen = new Bitmap(all.Width, all.Height); using (var g = Graphics.FromImage(screen)) g.CopyFromScreen(all.Location, Point.Empty, all.Size);
        FormBorderStyle = FormBorderStyle.None; StartPosition = FormStartPosition.Manual; AutoScaleMode = AutoScaleMode.None; ShowInTaskbar = false; TopMost = true; DoubleBuffered = true; Cursor = Cursors.Cross; Text = "Pick a colour"; Bounds = all; KeyPreview = true;
    }
    /// The colour as #RRGGBB, or null.
    public static string? Ask() { using var p = new ColorPicker(); p.ShowDialog(); return p.picked is { } c ? Hex(c) : null; }
    static string Hex(Color c) => $"#{c.R:X2}{c.G:X2}{c.B:X2}";

    // One form over displays of different scaling keeps its size in real pixels.
    protected override void WndProc(ref Message m) { if (m.Msg != Native.WM_DPICHANGED) base.WndProc(ref m); }
    protected override void OnShown(EventArgs e) { base.OnShown(e); Bounds = all; Native.SetForegroundWindow(Handle); Look(PointToClient(MousePosition)); }
    protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Escape) Close(); }
    protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) picked = At(e.Location); Close(); }
    protected override void OnMouseMove(MouseEventArgs e) => Look(e.Location);
    protected override void Dispose(bool disposing) { if (disposing) screen.Dispose(); base.Dispose(disposing); }
    Color At(Point p) => screen.GetPixel(Math.Clamp(p.X, 0, screen.Width - 1), Math.Clamp(p.Y, 0, screen.Height - 1));
    void Look(Point p)
    {
        at = p; Invalidate(Rectangle.Inflate(loupe, 2, 2)); int s = Cells * Cell, x = p.X + 24, y = p.Y + 24;
        var d = Screen.FromPoint(PointToScreen(p)).Bounds; d.Offset(-all.X, -all.Y); if (x + s > d.Right) x = p.X - 24 - s; if (y + s + 26 > d.Bottom) y = p.Y - 50 - s;
        loupe = new(x, y, s, s + 26); Invalidate(Rectangle.Inflate(loupe, 2, 2));
    }
    protected override void OnPaintBackground(PaintEventArgs e) { }
    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics; g.InterpolationMode = InterpolationMode.NearestNeighbor; g.PixelOffsetMode = PixelOffsetMode.Half; g.DrawImage(screen, e.ClipRectangle, e.ClipRectangle, GraphicsUnit.Pixel); if (loupe.IsEmpty) return;
        int half = Cells / 2; g.FillRectangle(Brushes.Black, loupe); g.DrawImage(screen, new Rectangle(loupe.X, loupe.Y, Cells * Cell, Cells * Cell), new Rectangle(at.X - half, at.Y - half, Cells, Cells), GraphicsUnit.Pixel);
        g.DrawRectangle(Pens.White, loupe.X + half * Cell, loupe.Y + half * Cell, Cell, Cell); g.DrawRectangle(Pens.Gray, loupe);
        using var f = new Font("Segoe UI", 15, GraphicsUnit.Pixel); using var middle = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        g.DrawString(Hex(At(at)), f, Brushes.White, new RectangleF(loupe.X, loupe.Bottom - 26, loupe.Width, 26), middle);
    }
}
