using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Documents;
using System.Windows.Media.Animation;
using System.Windows.Shapes;

namespace Mensola;

/// What a tile shows now. Key is everything in it as text, so that a tile is only drawn again when something is different.
sealed record Face(string Key, string Say, Func<TileLook, UIElement> Draw)
{
    /// Most tiles: a symbol, a large value, and a line under it that compact tiles leave out.
    public static Face Of(string? big, string sub, string? glyph = null, string? second = null) => new($"{big}|{sub}|{glyph}|{second}", string.Join(", ", new[] { big, sub }.Where(x => !string.IsNullOrEmpty(x))), l =>
        Stack(l, Line(l, glyph == null ? null : Glyph(l, glyph), big == null ? null : Big(l, big), second == null ? null : Glyph(l, second)), Sub(l, sub)));

    public static UIElement Stack(TileLook l, params UIElement?[] all) { var c = Bits.Column(2 * l.K, all); c.VerticalAlignment = l.Compact || l.Side ? VerticalAlignment.Center : VerticalAlignment.Bottom; return c; }
    public static UIElement? Line(TileLook l, params UIElement?[] all) => all.OfType<UIElement>().ToArray() switch { [] => null, [var one] => one, var many when many.Any(e => e is Viewbox) => Fitted(l, many), var many => Ui.Line(6 * l.K, many) };
    /// The value gets the width that the symbols leave, and shrinks if that is not enough.
    static UIElement Fitted(TileLook l, UIElement[] all)
    {
        var d = new DockPanel { HorizontalAlignment = HorizontalAlignment.Left }; bool after = false; UIElement? value = null;
        foreach (FrameworkElement e in all) if (e is Viewbox && value == null) { value = e; after = true; } else { DockPanel.SetDock(e, after ? Dock.Right : Dock.Left); e.Margin = after ? new Thickness(6 * l.K, 0, 0, 0) : new Thickness(0, 0, 6 * l.K, 0); d.Children.Add(e); }
        d.Children.Add(value!); return d;
    }
    public static UIElement Big(TileLook l, string s)
    {
        var t = new TextBlock { Text = s, FontFamily = Bits.Display, FontSize = 25 * l.K, FontWeight = FontWeights.SemiBold, Foreground = l.Tone.Text, LineHeight = 30 * l.K, LineStackingStrategy = LineStackingStrategy.BlockLineHeight }; Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular);
        return new Viewbox { Child = t, StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left, MaxHeight = 30 * l.K };
    }
    public static UIElement? Sub(TileLook l, string s) => l.Compact || s == "" ? null : new TextBlock { Text = s, FontFamily = Ui.Font, FontSize = 11.5 * l.K, Foreground = l.Tone.Text, Opacity = 0.82, TextTrimming = TextTrimming.CharacterEllipsis };
    public static UIElement Glyph(TileLook l, string code, double size = 18) { var g = Ui.Glyph(code, size * l.K, l.Tone.Accent); g.HorizontalAlignment = HorizontalAlignment.Left; return g; }
}

/// One tile of the bar. It is a button, so that screen readers can use it as well.
sealed class Tile : Button
{
    readonly Action<string> open; readonly Border box = new(), level = new() { Opacity = 0.26 }; readonly Grid all = new(); readonly ContentPresenter face = new(); readonly Rectangle dashes = new() { StrokeDashArray = [4, 3], IsHitTestVisible = false, StrokeThickness = 1 };
    string was = ""; bool pressable;
    public string Id => (string)Tag;
    public Tile(string id, Action<string> open)
    {
        Tag = id; this.open = open; Bits.Bare(this); Focusable = false; RenderTransformOrigin = new Point(0.5, 0.5); RenderTransform = new ScaleTransform();
        all.Children.Add(level); all.Children.Add(face); box.Child = all; var outer = new Grid(); Content = outer; outer.Children.Add(box); outer.Children.Add(dashes);
        MouseEnter += (_, _) => Grow(1.03); MouseLeave += (_, _) => { Grow(1); FileOver(false); };
        DragOver += (_, e) => { var w = Info; bool ok = w?.Drop != null && e.Data.GetDataPresent(DataFormats.FileDrop); e.Effects = ok ? DragDropEffects.Copy : DragDropEffects.None; FileOver(ok); e.Handled = true; };
        DragLeave += (_, _) => FileOver(false);
        Drop += (_, e) => { FileOver(false); if (Info?.Drop is { } d && e.Data.GetData(DataFormats.FileDrop) is string[] files) d(files); e.Handled = true; }; AllowDrop = true;
    }
    WidgetInfo? Info => App.State.Widget(Id) is { } w ? Widgets.Info(w.Type) : null;
    protected override void OnClick() { base.OnClick(); if (pressable && !Shelf.Editing) open(Id); }
    void Grow(double to)
    {
        if (!pressable || Shelf.Editing || Theme.Still) to = 1; var s = (ScaleTransform)RenderTransform; if (Theme.Still) { s.ScaleX = s.ScaleY = 1; return; }
        var a = new DoubleAnimation(to, TimeSpan.FromMilliseconds(160)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } }; s.BeginAnimation(ScaleTransform.ScaleXProperty, a); s.BeginAnimation(ScaleTransform.ScaleYProperty, a);
    }
    bool fileOver; void FileOver(bool on) { if (on == fileOver) return; fileOver = on; Edges(); }
    void Edges()
    {
        dashes.Visibility = fileOver || Shelf.Editing ? Visibility.Visible : Visibility.Collapsed; dashes.StrokeThickness = fileOver ? 2 : 1; dashes.RadiusX = dashes.RadiusY = 7 * App.State.Size;
        dashes.Stroke = fileOver ? Look.Accent(3) : new SolidColorBrush(Theme.Text) { Opacity = 0.5 };
    }
    /// The lower part in one colour, with a straight edge.
    static Brush Filled(Brush b, double part) { var c = ((SolidColorBrush)b).Color; var none = Color.FromArgb(0, c.R, c.G, c.B); return new LinearGradientBrush([new(none, 0), new(none, 1 - part), new(c, 1 - part), new(c, 1)], 90); }
    public void Refresh()
    {
        if (App.State.Widget(Id) is not { } w || Widgets.Info(w.Type) is not { } i) return; var f = i.Face(w); double? fill = i.Fill?.Invoke();
        var key = $"{Look.Signature}|{w.Look}|{i.Bare(w)}|{Shelf.Editing}|{fill:0.000}|{f.Key}"; if (key == was) return; was = key;
        var s = App.State; double k = s.Size; bool side = Placement.Side(s.Edge), bare = i.Bare(w), divider = w.Type == "divider"; pressable = !bare && i.Card != null;
        var look = new TileLook(k, side, w.Look, bare ? Look.Of(i.Tone) with { Text = new SolidColorBrush(Theme.Text) } : Look.Of(i.Tone)); face.Content = f.Draw(look); face.IsHitTestVisible = !Shelf.Editing;
        box.CornerRadius = new CornerRadius(8 * k); box.Background = bare || divider ? Brushes.Transparent : look.Tone.Fill; box.Width = side ? 100 * k : double.NaN; box.Height = side ? divider ? 7 * k : double.NaN : 66 * k; box.MinHeight = side && !bare && !divider ? 56 * k : 0;
        box.MaxWidth = side || bare || divider ? double.PositiveInfinity : (look.Wide ? 260 : i.Widest) * k;
        // Up to 1.5 px less at the bottom, where the line of text has room of its own.
        face.Margin = divider ? default : bare ? side ? new Thickness(0, 3 * k, 0, 3 * k) : new Thickness(3 * k, 0, 3 * k, 0) : new Thickness((look.Compact ? 9 : 11) * k, 7 * k, (look.Compact ? 9 : 11) * k, 7 * k);
        level.Background = Filled(look.Tone.Accent, Math.Clamp(fill ?? 0, 0, 1)); level.CornerRadius = new CornerRadius(8 * k); level.Visibility = fill > 0.001 ? Visibility.Visible : Visibility.Collapsed;
        this.Named(string.Join(", ", new[] { i.Name, f.Say }.Where(x => x != ""))); ToolTip = bare || divider ? null : i.Name; Edges();
    }
}
