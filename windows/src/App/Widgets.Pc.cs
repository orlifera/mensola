using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Mensola;

// Now playing, File tray, System, Quick controls, Clipboard, Colour picker, Calculator.
static partial class Widgets
{
    static WidgetInfo Media => new("media", "Now playing", "What is playing on this PC, with its controls", 4, "\uEC4F", _ => NowPlaying.Current is not { } t ? Mensola.Face.Of(null, "Nothing playing", "\uE768") : new($"{t.App}|{t.Title}|{t.Artist}|{t.Playing}|{t.Previous}|{t.Next}|{t.Cover?.GetHashCode()}", $"{t.Title}, {t.Artist}", l =>
    {
        double k = l.K; Button B(string glyph, string name, string what, bool able = true) { var b = Bits.Press(new Border { Width = (l.Side ? 24 : 26) * k, Height = 26 * k, CornerRadius = new CornerRadius(4 * k), Background = Brushes.Transparent, Child = new Border { Child = Ui.Glyph(glyph, 14 * k, l.Tone.Text), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center } }, name, () => NowPlaying.Tell(what), hover: false); b.Focusable = false; b.IsEnabled = able; b.Opacity = able ? 1 : 0.4; b.MouseEnter += (_, _) => ((Border)b.Content).Background = new SolidColorBrush(Theme.Text) { Opacity = 0.12 }; b.MouseLeave += (_, _) => ((Border)b.Content).Background = Brushes.Transparent; return b; }
        var buttons = Ui.Line(l.Side ? 1 : 2 * k, B("\uF8AC", "Previous track", "previous", t.Previous), B(t.Playing ? "\uF8AE" : "\uF5B0", t.Playing ? "Pause" : "Play", "toggle"), B("\uF8AD", "Next track", "next", t.Next)); if (l.Compact) { buttons.VerticalAlignment = VerticalAlignment.Center; return buttons; }
        TextBlock T(string s, double size, bool bold) => new() { Text = s, FontFamily = Ui.Font, FontSize = size * k, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, Foreground = l.Tone.Text, Opacity = bold ? 1 : 0.82, TextTrimming = TextTrimming.CharacterEllipsis };
        var words = Ui.Column(1, T(t.Title, 13, true), T(t.Artist, 11.5, false)); if (l.Side) return Ui.Column(2 * k, words, buttons);
        words.VerticalAlignment = VerticalAlignment.Center; var d = new DockPanel { VerticalAlignment = VerticalAlignment.Center }; buttons.Margin = new Thickness(8 * k, 0, 0, 0); DockPanel.SetDock(buttons, Dock.Right); d.Children.Add(buttons);
        if (t.Cover != null) { var c = new Border { Width = 44 * k, Height = 44 * k, CornerRadius = new CornerRadius(4 * k), Margin = new Thickness(0, 0, 8 * k, 0), Background = new ImageBrush(t.Cover) { Stretch = Stretch.UniformToFill } }; DockPanel.SetDock(c, Dock.Left); d.Children.Add(c); }
        d.Children.Add(words); return d;
    }))
    {
        Widest = 250, Card = _ => new Live(() => NowPlaying.Current is { } t ? $"{t.App}|{t.Title}|{t.Artist}|{t.Cover?.GetHashCode()}" : "", () => NowPlaying.Current is not { } t ? Bits.Hint("Start something in Spotify, a browser or almost any other player and it shows up here.") :
            Bits.Column(8, t.Cover == null ? null : new Border { Height = 284, CornerRadius = new CornerRadius(8), Background = new ImageBrush(t.Cover) { Stretch = Stretch.UniformToFill } }, Ui.Text(t.Title, 16, bold: true), Bits.Hint(t.Artist == "" ? $"In {t.App}" : $"{t.Artist}, in {t.App}")))
    };

    static void Files(Func<List<string>, IEnumerable<string>> change) => App.Edit(d => d with { Files = change(d.Files).TakeLast(50).ToList() });
    static WidgetInfo Tray => new("files", "File tray", "Drop files here, drag them out later", 3, "\uE896", _ => { int n = App.Data.Files.Count; return Mensola.Face.Of($"{n}", n > 0 ? "in the tray" : "Drop files", "\uE896"); })
    {
        Drop = files => Files(l => l.Concat(files.Where(f => !l.Contains(f)))),
        Card = _ => new Live(() => string.Join("|", App.Data.Files.Select(f => $"{f} {Apps.Icon(f) != null}")), () =>
        {
            var all = App.Data.Files; if (all.Count == 0) return Bits.Hint("Drop files on the tile to park them. The originals stay where they are.");
            return Ui.Column(4, all.Select(f =>
            {
                var name = global::System.IO.Path.GetFileName(f.TrimEnd('\\')) is { Length: > 0 } n ? n : f; bool there = File.Exists(f) || Directory.Exists(f); var icon = (FrameworkElement)Bits.Picture(Apps.Icon(f), 24); icon.Margin = new Thickness(0, 0, 10, 0); var d = new DockPanel(); DockPanel.SetDock(icon, Dock.Left); d.Children.Add(icon);
                var words = Bits.Column(0, Bits.Line(name), there ? null : Bits.Line("Moved or deleted", 11, faint: true)); words.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(words);
                var b = Bits.Press(d, name, () => App.Open(f, name)); b.ToolTip = "Drag out, or click to open"; Point from = default; b.PreviewMouseLeftButtonDown += (_, e) => from = e.GetPosition(null);
                b.PreviewMouseMove += (_, e) =>
                {
                    if (e.LeftButton != MouseButtonState.Pressed || !there || (e.GetPosition(null) - from).Length < 6) return; b.ReleaseMouseCapture(); Shelf.Hold++;
                    try { DragDrop.DoDragDrop(b, new DataObject(DataFormats.FileDrop, new[] { f }), DragDropEffects.Copy | DragDropEffects.Link); } finally { Shelf.Hold--; }
                };
                return (UIElement)Beside(b, Bits.Small("\uE711", $"Take {name} out of the tray", () => Files(l => l.Where(x => x != f))));
            }).Append(Bits.Plain("Empty tray", () => Files(_ => []))).ToArray());
        })
    };

    static WidgetInfo System => new("system", "System", "Processor, memory, disk and battery", 4, "\uEEA1", _ => Readings.Now is not { } s ? Mensola.Face.Of(null, "Reading…") : new($"{s.Cpu} {s.Memory} {s.Battery}", $"Processor {s.Cpu}%, memory {s.Memory}%{(s.Battery is { } p ? $", battery {p}%" : "")}", l =>
    {
        double k = l.K, wide = (l.Wide ? 110 : l.Compact ? 30 : 46) * k; TextBlock T(string t, double w, TextAlignment a) { var x = new TextBlock { Text = t, FontFamily = Ui.Font, FontSize = 11 * k, Width = w * k, TextAlignment = a, Foreground = l.Tone.Text }; global::System.Windows.Documents.Typography.SetNumeralAlignment(x, FontNumeralAlignment.Tabular); return x; }
        UIElement Meter(string name, int v)
        {
            var g = new Grid { Width = wide, Height = 6 * k }; g.Children.Add(new Rectangle { RadiusX = 3 * k, RadiusY = 3 * k, Fill = l.Tone.Text, Opacity = 0.16 }); g.Children.Add(new Rectangle { RadiusX = 3 * k, RadiusY = 3 * k, Fill = l.Tone.Accent, HorizontalAlignment = HorizontalAlignment.Left, Width = Math.Max(4 * k, wide * v / 100) });
            return l.Compact || l.Side ? Ui.Line(4 * k, T(name, 27, TextAlignment.Left), g) : Ui.Line(5 * k, T(name, 27, TextAlignment.Left), g, T($"{v}%", 32, TextAlignment.Right));
        }
        var c = Bits.Column(1 * k, Meter("CPU", s.Cpu), Meter("Mem", s.Memory), s.Battery is { } b ? Meter("Bat", b) : null); c.VerticalAlignment = VerticalAlignment.Center; return c;
    }))
    {
        Card = _ => new Live(() => $"{Readings.Now}", () => Readings.Now is not { } s ? Bits.Hint("Reading…") : Bits.Column(4, Bits.Row("Processor", $"{s.Cpu}%"), Bits.Row("Memory in use", FormattableString.Invariant($"{s.Used / 1073741824:0.0} of {s.Total / 1073741824:0} GB")), s.Disk > 0 ? Bits.Row("Disk free", $"{Fmt.Bytes(s.Free)} of {Fmt.Bytes(s.Disk)}") : null,
            s.Battery is { } b ? Bits.Row("Battery", $"{b}%{(s.Plugged ? ", plugged in" : "")}") : null, Bits.Row("On for", $"{(int)s.Up.TotalDays}d {s.Up.Hours}h")))
    };

    static WidgetInfo Quick => new("controls", "Quick controls", "Volume, dark mode, stay awake, screenshot", 2, "\uE9E9", _ => Mensola.Face.Of(null, Controls.Awake ? "Staying awake" : "Controls", "\uE9E9", Controls.Awake ? "\uEC32" : null))
    {
        Card = _ =>
        {
            var v = App.Frozen != null ? 0.6 : Volume.Get(); var s = new Slider { Maximum = 1, Value = v ?? 0, IsEnabled = v != null, IsMoveToPointEnabled = true, SmallChange = 0.02, LargeChange = 0.1, VerticalAlignment = VerticalAlignment.Center }.Named("Volume"); s.ValueChanged += (_, e) => Volume.Set(e.NewValue);
            var d = new DockPanel(); var g = Ui.Glyph("\uE767", 16); g.Margin = new Thickness(0, 0, 10, 0); d.Children.Add(g); d.Children.Add(s); Button B(string glyph, string text, Action a) { var b = Bits.Plain(text, a).Named(text); b.Content = Ui.Line(8, Ui.Glyph(glyph, 14), Ui.Text(text)); b.HorizontalAlignment = HorizontalAlignment.Stretch; b.HorizontalContentAlignment = HorizontalAlignment.Left; return b; }
            return Bits.Column(10, d, v == null ? Bits.Hint("There is no sound output right now.") : null, Ui.Check("Keep the PC awake", Controls.Awake, Controls.SetAwake), B("\uE793", "Light or dark", Controls.ToggleDark), B("\uE722", "Screenshot", () => { Shelf.CloseCards(); Controls.Screenshot(); }), B("\uE7E8", "Screen off", Controls.ScreenOff), Bits.Hint("Screenshots are made with the Snipping Tool, and go to the clipboard."));
        }
    };

    static string OneLine(string s) { s = s.Trim(); return s[..Math.Min(120, s.Length)].ReplaceLineEndings(" "); }
    static WidgetInfo Clipboard => new("clipboard", "Clipboard", "The last 30 things you copied", 5, "\uF0E3", _ => Mensola.Face.Of($"{Clips.Items.Count}", Clips.Items.Count > 0 ? OneLine(Clips.Items[0]) : "Copy something", "\uF0E3"))
    {
        Card = _ => Ui.Column(10, new Live(() => string.Join("\0", Clips.Items), () => Clips.Items.Count == 0 ? Bits.Hint("Copied text collects here. Click an entry to copy it again.") :
            Ui.Column(0, Clips.Items.Select(t => (UIElement)Bits.Press(Bits.Line(OneLine(t)), OneLine(t), () => { App.Copy(t); Shelf.CloseCards(); })).Append(Spaced(Bits.Plain("Clear", () => { Clips.Items = []; Pulse.Raise(); }))).ToArray())), Bits.Hint("Forgotten when you quit. Text that password managers mark as secret is skipped."))
    };
    static UIElement Spaced(FrameworkElement e) { e.Margin = new Thickness(0, 8, 0, 0); return e; }

    static WidgetInfo Colour => new("color", "Colour picker", "Pick any colour on screen and copy it", 5, "\uEF3C", _ =>
    {
        var c = App.Data.Colors; var show = c.Count == 0 ? ["#007AFF", "#FF9F0A", "#FF453A"] : c.Take(3).ToList(); var sub = c.FirstOrDefault() ?? "Pick a colour";
        return new(string.Join(",", show) + sub, sub, l => Mensola.Face.Stack(l, Ui.Line(4 * l.K, show.Select(h => (UIElement)new Ellipse { Width = 20 * l.K, Height = 20 * l.K, Fill = Look.Hex(h), Stroke = new SolidColorBrush(Theme.Text) { Opacity = 0.2 }, StrokeThickness = 1, Margin = new Thickness(0, 4 * l.K, 0, 4 * l.K) }).ToArray()), Mensola.Face.Sub(l, sub)));
    })
    {
        Card = _ =>
        {
            var note = Bits.Hint("Click a swatch to copy its hex code."); void Add(string h) { App.Copy(h); note.Text = h + " copied"; App.Edit(d => d with { Colors = d.Colors.Where(x => x != h).Prepend(h).Take(24).ToList() }); }
            return Ui.Column(12, Bits.Strong("Pick from screen", () => { Shelf.Hold++; string? c; try { c = ColorPicker.Ask(); } finally { Shelf.Hold--; } if (c != null) Add(c); }), new Live(() => string.Join(",", App.Data.Colors), () =>
            {
                if (App.Data.Colors.Count == 0) return null; var g = new global::System.Windows.Controls.Primitives.UniformGrid { Columns = 8, Margin = new Thickness(-3) };
                foreach (var h in App.Data.Colors) { var b = Bits.Press(new Border { Height = 30, CornerRadius = new CornerRadius(4), Background = Look.Hex(h), BorderThickness = new Thickness(1), BorderBrush = new SolidColorBrush(Theme.Text) { Opacity = 0.2 } }, "Copy " + h, () => Add(h), hover: false); b.ToolTip = h; b.Margin = new Thickness(3); g.Children.Add(b); }
                return g;
            }), note);
        }
    };

    static string? answer; static (DateTime At, Dictionary<string, double> All)? rates;
    static WidgetInfo Calc => new("calc", "Calculator", "Sums, units and currencies", 1, "\uE8EF", _ => Mensola.Face.Of(answer ?? "=", "Calculator"))
    {
        Card = _ =>
        {
            var big = new Border(); bool copied = false; TextBox? sum = null; string kind = "Length", from = "m", to = "km"; Dictionary<string, double> money = []; var result = Ui.Text("", bold: true); global::System.Windows.Documents.Typography.SetNumeralAlignment(result, FontNumeralAlignment.Tabular); result.MinHeight = 20;
            void Show() { var v = Calculator.Try(sum!.Text); big.Child = Bits.Huge(sum.Text.Trim() == "" ? "0" : (v is { } n ? Fmt.Number(n, 8) : "…") + (copied ? " copied" : "")); if (v is { } x) { answer = Fmt.Short(x); Pulse.Raise(); } }
            (var box, sum) = Bits.Field("Sum", "(120 + 35) * 1.22", enter: () => { if (Calculator.Try(sum!.Text) is { } v) { copied = App.Copy(v.ToString("0.###############", global::System.Globalization.CultureInfo.InvariantCulture)); Show(); } }); sum.TextChanged += (_, _) => { copied = false; Show(); }; Show();
            var (amountBox, amount) = Bits.Field("Amount", "Amount", "1"); var pickers = new Border();
            void Answer()
            {
                if (!double.TryParse(amount.Text.Replace(',', '.'), global::System.Globalization.NumberStyles.Float, global::System.Globalization.CultureInfo.InvariantCulture, out var v)) { result.Text = "Enter an amount"; return; }
                double? r = kind != "Currency" ? Units.Convert(kind, v, from, to) : money.TryGetValue(from, out var a) && money.TryGetValue(to, out var b) ? v * b / a : null; result.Text = r is { } n ? $"{Fmt.Number(v, 6)} {from} = {Fmt.Significant(n)} {to}" : "";
            }
            void Names(IReadOnlyList<string> all)
            {
                if (!all.Contains(from) || !all.Contains(to)) (from, to) = kind == "Currency" ? ("EUR", "USD") : (all[0], all[1]); var l = all.Select(n => (n, n)).ToList(); var a = Ui.Pick("From", l, from, n => { from = n; Answer(); }); var b = Ui.Pick("To", l, to, n => { to = n; Answer(); }); a.MinWidth = b.MinWidth = 118; pickers.Child = Ui.Line(10, a, Ui.Glyph("\uE72A", 12), b); Answer();
            }
            void Kind(string k)
            {
                kind = k; if (k != "Currency") { Names(Units.Names(k)); return; }
                if (rates is { } r && DateTime.UtcNow - r.At < TimeSpan.FromHours(6)) { money = r.All; Names(Order(money)); return; }
                pickers.Child = null; result.Text = "Loading…"; App.Run(async () => { var m = await Net.Rates(); rates = (DateTime.UtcNow, m); if (kind == "Currency") { money = m; Names(Order(m)); } }, e => { if (kind == "Currency") result.Text = e; });
            }
            static List<string> Order(Dictionary<string, double> m) => m.Keys.OrderBy(k => k == "EUR" ? "" : k, StringComparer.Ordinal).ToList();
            amount.TextChanged += (_, _) => Answer(); var what = Ui.Pick("Kind", Units.Groups.Select(g => g.Name).Append("Currency").Select(n => (n, n)).ToList(), kind, Kind); what.MinWidth = 140; Kind(kind); var row = new DockPanel(); what.Margin = new Thickness(0, 0, 8, 0); DockPanel.SetDock(what, Dock.Left); row.Children.Add(what); row.Children.Add(amountBox);
            return Ui.Column(10, big, box, Bits.Hint("Enter copies the result."), Ui.Divider(), row, pickers, result);
        }
    };
}
