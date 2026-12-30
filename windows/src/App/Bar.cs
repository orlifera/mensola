using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Mensola;

/// The tiles in a row, or a column at the side of the screen. Without its window, so that pictures can use it too.
sealed class Tiles : StackPanel
{
    readonly Action<string> open; readonly Dictionary<string, Tile> all = []; readonly Canvas over; string was = "";
    public Tiles(Action<string> open, Canvas over) { this.open = open; this.over = over; HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Top; Refresh(); }
    public void Refresh()
    {
        var s = App.State; double k = s.Size; bool side = Placement.Side(s.Edge); var ids = Shelf.Drawn; var key = $"{string.Join(",", ids)}|{Look.Signature}|{Shelf.Editing}";
        if (key != was)
        {
            was = key; Children.Clear(); Orientation = side ? Orientation.Vertical : Orientation.Horizontal; Margin = new Thickness(6 * k); foreach (var gone in all.Keys.Except(ids).ToList()) all.Remove(gone);
            foreach (var id in ids)
            {
                if (!all.TryGetValue(id, out var t)) { all[id] = t = new Tile(id, open); Reorder.On(t, t, this, over, () => Shelf.Editing, () => Placement.Side(App.State.Edge), (a, b, after) => App.Store.Update(x => x.Arrange(a, b, after))); }
                Add(t);
            }
            if (ids.Count == 0) Add(Word("Add widgets", "\uE710", () => SettingsWindow.Show("Widgets"), side, k));
            if (Shelf.Editing) Add(Word("Done", null, () => Shelf.Edit(false), side, k));
        }
        foreach (var t in all.Values) t.Refresh();
    }
    void Add(FrameworkElement e) { double k = App.State.Size; e.Margin = Children.Count == 0 ? default : Orientation == Orientation.Vertical ? new Thickness(0, 6 * k, 0, 0) : new Thickness(6 * k, 0, 0, 0); Children.Add(e); }
    static Button Word(string text, string? glyph, Action a, bool side, double k)
    {
        bool main = glyph == null; var t = new TextBlock { Text = text, FontFamily = Ui.Font, FontSize = 13 * k, FontWeight = main ? FontWeights.SemiBold : FontWeights.Normal, Foreground = main ? Brushes.White : new SolidColorBrush(Theme.Text) };
        var line = main ? Ui.Line(0, t) : Ui.Line(6 * k, Ui.Glyph(glyph!, 13 * k, t.Foreground), t); line.HorizontalAlignment = HorizontalAlignment.Center;
        var b = Bits.Press(new Border { Background = main ? Look.Solid(0x0067C0) : Brushes.Transparent, CornerRadius = new CornerRadius(4 * k), Padding = new Thickness(14 * k, 7 * k, 14 * k, 8 * k), Child = line, VerticalAlignment = VerticalAlignment.Center }, main ? "Done editing" : text, a, hover: false);
        b.Focusable = false; if (side) { b.Width = 100 * k; b.Height = 44 * k; } else b.Height = 66 * k; return b;
    }
}

/// The bar on one display.
sealed class Bar : Glass
{
    readonly string display; readonly Tiles tiles; readonly ScrollViewer scroll; readonly Canvas over = new() { IsHitTestVisible = false }; readonly AppBar strip; readonly DispatcherTimer slide = new() { Interval = TimeSpan.FromMilliseconds(15) };
    Box home; bool away, shown, placing; DateTime? leaving; Card? card;
    /// A program fills this display.
    public bool Covered;

    public Bar(string display) : base("Mensola", takesKeys: false)
    {
        this.display = display; tiles = new Tiles(Toggle, over); scroll = new ScrollViewer { Content = tiles, HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, Focusable = false };
        var g = new Grid(); g.Children.Add(scroll); g.Children.Add(over); Content = g; tiles.SizeChanged += (_, _) => Soon();
        PreviewMouseWheel += (_, e) => { if (Placement.Side(App.State.Edge)) scroll.ScrollToVerticalOffset(scroll.VerticalOffset - e.Delta); else scroll.ScrollToHorizontalOffset(scroll.HorizontalOffset - e.Delta); e.Handled = true; };
        MouseLeftButtonUp += (_, _) => CloseCard(); MouseRightButtonUp += (_, e) => { CloseCard(); Menus.Bar(this, At(e.OriginalSource as DependencyObject)); e.Handled = true; };
        slide.Tick += (_, _) => Slide(); Show(); strip = new AppBar(Handle); strip.Changed += () => { Soon(); Shelf.LookForFullScreen(); }; Pulse.Moved += Refresh; Soon();
    }
    string? At(DependencyObject? d) { for (; d != null; d = d is Visual ? VisualTreeHelper.GetParent(d) : LogicalTreeHelper.GetParent(d)) if (d is Tile t) return t.Id; return null; }
    Display? Where => Kit.Display.All().FirstOrDefault(d => d.Id == display);
    void Refresh() { tiles.Refresh(); }
    protected override void Hear(int message, IntPtr w) => strip?.Hear(message, w);
    protected override void OnDpiChanged(DpiScale a, DpiScale b) { base.OnDpiChanged(a, b); Soon(); card?.Soon(); }
    /// Once the round of layout or of messages is over.
    public void Soon() { if (placing) return; placing = true; Dispatcher.BeginInvoke(DispatcherPriority.Loaded, () => { placing = false; Place(); }); }
    public void Forgotten() { strip.Forgotten(); Soon(); }

    public void Destroy() { CloseCard(); Pulse.Moved -= Refresh; slide.Stop(); strip.Release(); Close(); }
    public void Release() => strip.Release();

    static Box From(Native.RECT r) => new(r.Left, r.Top, r.Width, r.Height);
    static Native.RECT To(Box b) => new() { Left = b.X, Top = b.Y, Right = b.Right, Bottom = b.Bottom };
    public void Place()
    {
        if (Where is not { } d || tiles.ActualWidth <= 0) return; var s = App.State; bool side = Placement.Side(s.Edge); int margin = (int)Math.Round(Placement.Margin * d.Scale);
        int w = (int)Math.Ceiling((tiles.ActualWidth + 12 * s.Size) * d.Scale), h = (int)Math.Ceiling((tiles.ActualHeight + 12 * s.Size) * d.Scale); Box room;
        // Kept while a program is in full screen, or every window behind it would move.
        if (s.Reserve && !s.Autohide && !Shelf.HiddenByUser) room = From(strip.Reserve(d.Bounds, s.Edge, (side ? w : h) + 2 * margin));
        else { strip.Release(); room = From(Kit.Display.All().First(x => x.Id == d.Id).Work); }
        home = Placement.Bar(w, h, room, s.Edge, s.Align, margin); if (shown && !slide.IsEnabled) PlaceAt(To(home)); Apply(); card?.Place();
    }

    // In and out of sight

    public bool Seen => shown;
    /// The part of the way that is done, and where it goes.
    double way; bool leavingNow;
    public void Apply()
    {
        bool show = !Shelf.HiddenByUser && !(Covered && App.State.FullscreenHide) && !away; if (show == shown || home.W == 0) return; shown = show; if (!show) CloseCard();
        bool glide = App.State.Autohide && !Theme.Still && !Shelf.HiddenByUser && !Covered && Where is { } d && !Beyond(d);
        if (show) { if (glide) { PlaceAt(To(Off)); Native.ShowWindow(Handle, 8); Begin(false); } else { slide.Stop(); PlaceAt(To(home)); Native.ShowWindow(Handle, 8 /* without taking the front */); } }
        else if (glide) Begin(true); else { slide.Stop(); Native.ShowWindow(Handle, 0); }
        Rounds.Look();
    }
    Box Off => Where is { } d ? Placement.Away(home, From(d.Bounds), App.State.Edge) : home;
    /// Another display lies on that side: the bar would slide across it.
    bool Beyond(Display d) => Kit.Display.All().Any(o => o.Id != d.Id && From(o.Bounds).Meets(Placement.Away(home, From(d.Bounds), App.State.Edge)));
    void Begin(bool leave) { leavingNow = leave; way = 0; slide.Start(); }
    void Slide()
    {
        way = Math.Min(1, way + 15 / 220.0); double t = way * way * (3 - 2 * way); var (a, b) = leavingNow ? (home, Off) : (Off, home);
        PlaceAt(To(a with { X = (int)(a.X + (b.X - a.X) * t), Y = (int)(a.Y + (b.Y - a.Y) * t) })); if (way < 1) return; slide.Stop(); if (leavingNow) Native.ShowWindow(Handle, 0);
    }
    public void Come() { away = false; leaving = null; Apply(); }
    /// Four times a second, and only while the bar slides away.
    public void Pointer(int x, int y)
    {
        if (home.W == 0 || Where is not { } d) return; var screen = From(d.Bounds); var edge = App.State.Edge;
        if (away) { if (Placement.Touches(x, y, home, screen, edge)) Come(); return; }
        // The strip between the bar and the screen edge counts as inside.
        var reach = home.Union(Placement.Away(home, screen, edge)).Grow(4);
        if (card != null || Shelf.Hold > 0 || Shelf.Editing || reach.Has(x, y)) leaving = null; else if (leaving is not { } since) leaving = DateTime.UtcNow; else if ((DateTime.UtcNow - since).TotalSeconds > 0.8) { away = true; leaving = null; Apply(); }
    }

    // The card

    void Toggle(string id) { if (card?.Id == id) CloseCard(); else Open(id); }
    public void Open(string id)
    {
        if (App.State.Widget(id) is not { } w || Widgets.Info(w.Type) is not { Card: not null } i) return; Shelf.CloseCards(); if (Bits.All<Tile>(tiles).FirstOrDefault(t => t.Id == id) is not { } tile) return;
        card = new Card(id, i, CloseCard, (cw, ch, scale) =>
        {
            if (Where is not { } d) return home; Point a = tile.PointToScreen(default), b = tile.PointToScreen(new Point(tile.ActualWidth, tile.ActualHeight)); Native.GetWindowRect(Handle, out var r);
            return Placement.Card(cw, ch, new((int)a.X, (int)a.Y, (int)(b.X - a.X), (int)(b.Y - a.Y)), From(r), From(d.Work), App.State.Edge, (int)Math.Round(Placement.Margin * d.Scale));
        }, () => Where?.Scale ?? 1);
    }
    public void CloseCard() { if (card is not { } c) return; card = null; c.End(); }
}
