using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Mensola;

/// A part of a card or a page that is made again when what it shows has changed. The rest stays, so nobody is interrupted while typing.
sealed class Live : Border
{
    readonly Func<string> key; readonly Func<UIElement?> build; string? was; bool heard;
    public Live(Func<string> key, Func<UIElement?> build)
    {
        this.key = key; this.build = build; Refresh();
        Loaded += (_, _) => { if (heard) return; heard = true; Pulse.Moved += Refresh; Refresh(); }; Unloaded += (_, _) => { heard = false; Pulse.Moved -= Refresh; };
    }
    public void Refresh()
    {
        var k = key() + Theme.Dark; if (k == was) return; was = k;
        // Someone on the keyboard stays where they were.
        var name = IsKeyboardFocusWithin && Keyboard.FocusedElement is DependencyObject d ? AutomationProperties.GetName(d) : "";
        Child = build(); Visibility = Child == null ? Visibility.Collapsed : Visibility.Visible;
        if (name != "") Dispatcher.BeginInvoke(() => (Bits.All<Control>(this).FirstOrDefault(c => c.Focusable && AutomationProperties.GetName(c) == name) ?? Bits.All<Control>(this).FirstOrDefault(c => c.Focusable && c.IsVisible))?.Focus());
    }
}

/// The pieces of tiles, cards and pages.
static class Bits
{
    public static readonly FontFamily Display = new("Segoe UI Variable Display, Segoe UI");
    public static IEnumerable<T> All<T>(DependencyObject at) where T : DependencyObject
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(at); i++) { var c = VisualTreeHelper.GetChild(at, i); if (c is T t) yield return t; foreach (var x in All<T>(c)) yield return x; }
    }
    public static T Named<T>(this T e, string name) where T : DependencyObject { AutomationProperties.SetName(e, name); return e; }

    // Buttons without the frame of a button

    static ControlTemplate Shape(bool hover)
    {
        var p = new FrameworkElementFactory(typeof(ContentPresenter)); p.SetValue(ContentPresenter.ContentProperty, new TemplateBindingExtension(ContentControl.ContentProperty));
        p.SetValue(FrameworkElement.HorizontalAlignmentProperty, new TemplateBindingExtension(Control.HorizontalContentAlignmentProperty)); p.SetValue(FrameworkElement.VerticalAlignmentProperty, new TemplateBindingExtension(Control.VerticalContentAlignmentProperty));
        var b = new FrameworkElementFactory(typeof(Border), "back"); b.SetValue(Border.BackgroundProperty, Brushes.Transparent); b.SetValue(Border.CornerRadiusProperty, new CornerRadius(4)); b.SetValue(Border.PaddingProperty, new TemplateBindingExtension(Control.PaddingProperty)); b.AppendChild(p);
        var t = new ControlTemplate(typeof(Button)) { VisualTree = b };
        if (hover) t.Triggers.Add(new Trigger { Property = UIElement.IsMouseOverProperty, Value = true, Setters = { new Setter(Border.BackgroundProperty, new DynamicResourceExtension("SubtleFillColorSecondaryBrush"), "back") } });
        return t;
    }
    static readonly ControlTemplate plain = Shape(false), soft = Shape(true); static readonly Style none = new(typeof(Button));
    public static void Bare(Button b, bool hover = false) { b.Style = none; b.Template = hover ? soft : plain; b.BorderThickness = b.Padding = default; b.HorizontalContentAlignment = HorizontalAlignment.Stretch; b.VerticalContentAlignment = VerticalAlignment.Stretch; }
    /// Anything that can be clicked: a line of a list, an icon.
    public static Button Press(UIElement content, string name, Action a, bool hover = true)
    {
        var b = new Button { Content = content }; Bare(b, hover); if (hover) { b.Padding = new Thickness(6, 4, 6, 4); b.Margin = new Thickness(-6, 0, -6, 0); }
        b.Click += (_, _) => a(); return b.Named(name);
    }
    public static Button Small(string glyph, string name, Action a) { var b = Ui.IconButton(glyph, name, a); ((TextBlock)b.Content).FontSize = 11; b.Padding = new Thickness(6); return b; }
    public static Button Strong(string s, Action a) { var b = Ui.Button(s, a, main: true); b.HorizontalAlignment = HorizontalAlignment.Left; return b; }
    public static Button Plain(string s, Action a) { var b = Ui.Button(s, a); b.HorizontalAlignment = HorizontalAlignment.Left; return b; }

    // Text

    public static TextBlock Hint(string s) => Ui.Text(s, 12, faint: true);
    public static TextBlock Line(string s, double size = 14, bool bold = false, bool faint = false) { var t = Ui.Text(s, size, bold, faint); t.TextWrapping = TextWrapping.NoWrap; t.TextTrimming = TextTrimming.CharacterEllipsis; return t; }
    public static TextBlock Digits(string s, double size = 14, bool bold = true) { var t = Line(s, size, bold); Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular); return t; }
    public static UIElement Huge(string s) { var t = Digits(s, 42); t.FontFamily = Display; return new Viewbox { Child = t, StretchDirection = StretchDirection.DownOnly, HorizontalAlignment = HorizontalAlignment.Left, MaxHeight = 58 }; }
    public static DockPanel Row(string label, string value, string? note = null)
    {
        var left = string.IsNullOrEmpty(note) ? (UIElement)Line(label) : Ui.Column(0, Line(label), Line(note, 11, faint: true)); var p = Ui.Between(left, Digits(value)); p.Margin = new Thickness(0, 2, 0, 2); return p;
    }

    // Fields

    public static (Grid Box, TextBox Text) Field(string name, string prompt, string value = "", Action? enter = null)
    {
        var t = new TextBox { Text = value, VerticalContentAlignment = VerticalAlignment.Center }.Named(name); var p = Line(prompt, faint: true); p.IsHitTestVisible = false; p.Margin = new Thickness(13, 0, 11, 1); p.VerticalAlignment = VerticalAlignment.Center;
        AutomationProperties.SetHelpText(t, prompt); void Show() => p.Visibility = t.Text == "" ? Visibility.Visible : Visibility.Hidden; Show(); t.TextChanged += (_, _) => Show();
        if (enter != null) t.KeyDown += (_, e) => { if (e.Key == Key.Enter) { e.Handled = true; enter(); } };
        var g = new Grid(); g.Children.Add(t); g.Children.Add(p); return (g, t);
    }
    /// A labelled field with one button.
    public static StackPanel OneField(string label, string prompt, string button, Action<string> go, string value = "", bool clears = false)
    {
        TextBox? t = null; void Go() { go(t!.Text.Trim()); if (clears) t.Text = ""; }
        (var box, t) = Field(label, prompt, value, Go); var b = Ui.Button(button, Go); b.Margin = new Thickness(8, 0, 0, 0); var d = new DockPanel(); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); d.Children.Add(box); return Ui.Column(5, Ui.Text(label), d);
    }
    public static Grid Password(string name, string prompt, Action enter, out PasswordBox box)
    {
        var t = new PasswordBox { VerticalContentAlignment = VerticalAlignment.Center }.Named(name); box = t; var p = Line(prompt, faint: true); p.IsHitTestVisible = false; p.Margin = new Thickness(13, 0, 11, 1); p.VerticalAlignment = VerticalAlignment.Center;
        t.PasswordChanged += (_, _) => p.Visibility = t.SecurePassword.Length == 0 ? Visibility.Visible : Visibility.Hidden; t.KeyDown += (_, e) => { if (e.Key == Key.Enter) enter(); }; var g = new Grid(); g.Children.Add(t); g.Children.Add(p); return g;
    }
    /// A few choices next to each other.
    public static UniformGrid Segments<T>(IReadOnlyList<(T Value, string Label)> options, T value, Action<T> set, string what = "") where T : notnull
    {
        var g = new UniformGrid { Rows = 1 };
        foreach (var (v, label) in options)
        {
            var b = new ToggleButton { Content = Line(label, 13), IsChecked = v.Equals(value), HorizontalAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(4, 5, 4, 6), Margin = new Thickness(g.Children.Count == 0 ? 0 : 4, 0, 0, 0) }.Named(label + what);
            // The white of the theme on the accent colour, as on any chosen button.
            void Tint() { var t = (TextBlock)b.Content; t.SetResourceReference(TextBlock.ForegroundProperty, b.IsChecked == true ? "TextOnAccentFillColorPrimaryBrush" : "TextFillColorPrimaryBrush"); }
            Tint(); b.Click += (_, _) => { foreach (ToggleButton o in g.Children) o.IsChecked = o == b; foreach (ToggleButton o in g.Children) ((TextBlock)o.Content).SetResourceReference(TextBlock.ForegroundProperty, o.IsChecked == true ? "TextOnAccentFillColorPrimaryBrush" : "TextFillColorPrimaryBrush"); set(v); };
            g.Children.Add(b);
        }
        return g;
    }
    public static StackPanel Column(double gap, params UIElement?[] all) => Ui.Column(gap, all.OfType<UIElement>().ToArray());

    // Pictures

    public static UIElement Picture(ImageSource? i, double size) { var p = new Image { Source = i, Width = size, Height = size }; RenderOptions.SetBitmapScalingMode(p, BitmapScalingMode.HighQuality); return p; }
    /// The icon of something in the launcher. A web link has the picture chosen for it, or its first letter.
    public static UIElement Icon(Shortcut x, double size)
    {
        if (x.Kind != "url") return Picture(Apps.Icon(x.Target), size);
        double s = size * 0.82; var b = new Border { Width = s, Height = s, CornerRadius = new CornerRadius(size * 0.17), Margin = new Thickness((size - s) / 2) };
        if (x.Icon != null && LinkIcons.Of(x.Icon) is { } i) { b.Background = new ImageBrush(i) { Stretch = Stretch.UniformToFill }; return b; }
        b.Background = new LinearGradientBrush(Color.FromRgb(0x3D, 0x9B, 0xFF), Color.FromRgb(0x0A, 0x6C, 0xFF), 90);
        b.Child = new TextBlock { Text = x.Name[..Math.Min(1, x.Name.Length)].ToUpperInvariant(), FontFamily = Display, FontWeight = FontWeights.Bold, FontSize = size * 0.42, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }; return b;
    }

    /// The sky, drawn here because the symbols of Windows have too few. One colour on a tile, several in a card.
    public static FrameworkElement Sky(int code, bool day, double size, Brush? one = null)
    {
        Brush sun = one ?? Look.Accent(1), cloud = one ?? Look.Accent(5), rain = one ?? Look.Accent(0); var c = new Canvas { Width = 24, Height = 24 };
        void Add(string d, Brush b, bool line = false) => c.Children.Add(line ? new Path { Data = Geometry.Parse(d), Stroke = b, StrokeThickness = 1.7, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round } : new Path { Data = Geometry.Parse(d), Fill = b });
        const string rays = "M12,1.5V4 M12,20V22.5 M1.5,12H4 M20,12H22.5 M4.6,4.6L6.3,6.3 M17.7,17.7L19.4,19.4 M4.6,19.4L6.3,17.7 M17.7,6.3L19.4,4.6", disc = "M12,7A5,5 0 1 1 11.99,7Z", moon = "M14.5,3A9,9 0 1 0 21,14.5A7.2,7.2 0 0 1 14.5,3Z";
        string Cloud(double y) => FormattableString.Invariant($"M6.5,{y + 11}A4.2,4.2 0 0 1 6.3,{y + 2.6}A6,6 0 0 1 17.6,{y + 3.2}A4,4 0 0 1 17.8,{y + 11}Z");
        bool some = code is 1 or 2, wet = code is >= 49 and <= 67 or >= 78 and <= 82, snow = code is >= 68 and <= 77 or >= 83 and <= 86, fog = code is >= 4 and <= 48;
        if (code == 0) { Add(day ? disc : moon, sun); if (day) Add(rays, sun, true); }
        else if (some)
        {
            if (day) { Add("M17,3.2A4.3,4.3 0 0 1 20.2,10.4A7,7 0 0 0 12.9,6.2A4.3,4.3 0 0 1 17,3.2Z", sun); Add("M17,0.6V1 M22.6,3.4L22.9,3.1 M23.4,8.4H23.8", sun, true); } else Add("M18,1.6A5,5 0 0 0 22.8,8.2A5.4,5.4 0 0 1 20.4,10.6A7,7 0 0 0 13.6,5.6A5.4,5.4 0 0 1 18,1.6Z", sun);
            Add(Cloud(8.5), cloud);
        }
        else if (code == 3) Add(Cloud(6), cloud);
        else
        {
            Add(Cloud(2.5), cloud);
            if (fog) Add("M5,17H19 M7,20.5H17", cloud, true); else if (snow) Add("M7.5,17V17.1 M12,18.5V18.6 M16.5,17V17.1 M9.5,21.5V21.6 M14.5,21.5V21.6", rain, true);
            else if (wet) Add("M8,16.5L6.8,19.5 M12.4,16.5L10.6,21 M16.8,16.5L15.6,19.5", rain, true); else { Add("M12.8,14.8L9,19.4H11.6L10.4,23.2L15,18H12.2Z", sun); Add("M7,16.5L5.8,19.5 M18,16.5L16.8,19.5", rain, true); }
        }
        return new Viewbox { Child = c, Width = size, Height = size };
    }
    public static string SkyName(int c) => c switch { 0 => "Clear", 1 or 2 => "Some cloud", 3 => "Overcast", <= 48 => "Fog", <= 67 => "Rain", <= 77 => "Snow", <= 82 => "Showers", <= 86 => "Snow showers", _ => "Thunderstorm" };
}

/// Puts things of a list in another order by dragging. Not the drag and drop of Windows: nothing leaves the window.
static class Reorder
{
    /// grip is what is held, item the thing in the list. The things have their id in Tag. over lies on top of the list and shows where it goes.
    public static void On(FrameworkElement grip, FrameworkElement item, Panel list, Canvas over, Func<bool> able, Func<bool> side, Action<string, string, bool> move)
    {
        Point from = default; bool held = false, moving = false; (string Id, bool After)? to = null; var line = new Border { Background = Look.Accent(0), CornerRadius = new CornerRadius(1.5) };
        void End() { held = moving = false; to = null; item.Opacity = 1; over.Children.Remove(line); }
        grip.PreviewMouseLeftButtonDown += (_, e) => { if (!able()) return; from = e.GetPosition(list); held = grip.CaptureMouse(); e.Handled = true; };
        grip.LostMouseCapture += (_, _) => { if (held) End(); };
        grip.PreviewMouseMove += (_, e) =>
        {
            if (!held) return; var p = e.GetPosition(list); if (!moving && (p - from).Length < 5) return; bool down = side();
            if (!moving) { moving = true; item.Opacity = 0.45; over.Children.Add(line); }
            var near = list.Children.OfType<FrameworkElement>().Where(c => c.Tag is string && c.IsVisible).Select(c => (Id: (string)c.Tag, At: c.TranslatePoint(default, list), c.ActualWidth, c.ActualHeight)).OrderBy(c => down ? Off(p.Y, c.At.Y, c.ActualHeight) : Off(p.X, c.At.X, c.ActualWidth)).First();
            bool after = down ? p.Y > near.At.Y + near.ActualHeight / 2 : p.X > near.At.X + near.ActualWidth / 2; to = (near.Id, after);
            var o = list.TranslatePoint(near.At, over); line.Width = down ? near.ActualWidth : 3; line.Height = down ? 3 : near.ActualHeight;
            Canvas.SetLeft(line, down ? o.X : o.X + (after ? near.ActualWidth + 1.5 : -4.5)); Canvas.SetTop(line, down ? o.Y + (after ? near.ActualHeight + 0.5 : -3.5) : o.Y); e.Handled = true;
        };
        grip.PreviewMouseLeftButtonUp += (_, e) => { if (!held) return; var t = moving ? to : null; End(); grip.ReleaseMouseCapture(); e.Handled = true; if (t is var (id, after) && id != (string)item.Tag) move((string)item.Tag, id, after); };
    }
    static double Off(double v, double from, double size) => v < from ? from - v : v > from + size ? v - from - size : 0;
}
