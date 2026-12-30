using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;

namespace Mensola;

/// The card that opens from a tile. Closes on Escape, a click elsewhere, or when it loses the front.
sealed class Card : Glass
{
    const double Wide = 312, Tallest = 500; public string Id { get; }
    readonly Func<int, int, double, Box> where; readonly Func<double> scale; readonly FrameworkElement body; bool ended, placing, first = true;
    public Card(string id, WidgetInfo info, Action close, Func<int, int, double, Box> where, Func<double> scale) : base(info.Name, takesKeys: true)
    {
        Id = id; this.where = where; this.scale = scale; body = Make(id, info, close); Content = body; body.SizeChanged += (_, _) => Soon();
        KeyDown += (_, e) => { if (e.Key == Key.Escape) { e.Handled = true; close(); } };
        // Lists and calendars of the card can take the front for a moment.
        Deactivated += (_, _) => Dispatcher.BeginInvoke(DispatcherPriority.Background, () => { if (!ended && !IsActive && Shelf.Hold == 0 && Host.Env("KEEP") == null) close(); }); Show(); Soon();
    }
    /// The content, also for pictures.
    public static FrameworkElement Make(string id, WidgetInfo info, Action close)
    {
        var title = Ui.Line(9, Ui.Glyph(info.Glyph, 16, Look.Accent(info.Tone)), Ui.Text(info.Name, 15, bold: true)); var head = Ui.Between(title, Bits.Small("\uE711", "Close", close)); head.Margin = new Thickness(14, 7, 8, 7);
        var inside = new Border { Padding = new Thickness(14), Child = info.Card!(id) }; var scroll = new ScrollViewer { Content = inside, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, MaxHeight = Tallest - 42, Focusable = false };
        return new StackPanel { Width = Wide, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Children = { head, Ui.Divider(), scroll } };
    }
    public void Soon() { if (placing) return; placing = true; Dispatcher.BeginInvoke(DispatcherPriority.Loaded, () => { placing = false; Place(); }); }
    public void Place()
    {
        if (ended || body.ActualHeight <= 0) return; double k = scale(); var b = where((int)Math.Ceiling(Wide * k), (int)Math.Ceiling(body.ActualHeight * k), k);
        PlaceAt(new() { Left = b.X, Top = b.Y, Right = b.Right, Bottom = b.Bottom }); if (!first) return; first = false;
        Activate(); Native.SetForegroundWindow(Handle); (Bits.All<TextBox>(body).FirstOrDefault(t => t.IsVisible) as UIElement ?? this).Focus();
    }
    public void End() { ended = true; Close(); }
}
