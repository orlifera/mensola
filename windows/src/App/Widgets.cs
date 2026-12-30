using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Mensola;

/// One widget: a face for the tile and a card that opens from it.
sealed record WidgetInfo(string Type, string Name, string About, int Tone, string Glyph, Func<WidgetItem, Face> Face)
{
    /// Makes the content of the card for a tile, by its id. It is made once; the parts that change are Live.
    public Func<string, UIElement>? Card { get; init; }
    /// Drawn straight on the bar, without a tile behind it.
    public Func<WidgetItem, bool> Bare { get; init; } = _ => false;
    public Func<double>? Fill { get; init; }
    public Action<string[]>? Drop { get; init; }
    public bool NoSize { get; init; }
    /// Its apps are edited in the settings.
    public bool Edit { get; init; }
    public double Widest { get; init; } = 155;
}

static partial class Widgets
{
    public static readonly (string Value, string Label)[] Sizes = [("compact", "Compact"), ("regular", "Regular"), ("wide", "Wide")];
    public static readonly WidgetInfo[] BuiltIn = [Clock, Weather, Launcher, MostUsed, Todo, Note, FocusTimer, Water, Media, Tray, System, Quick, Clipboard, Calc, Month, Repo, Number, Inbox, Supabase, Divider, Countdown, Colour];
    /// The built-in widgets and any that a code has added.
    public static IEnumerable<WidgetInfo> All => BuiltIn.Concat(PrivateWidgets.List.Select(Private));
    public static WidgetInfo? Info(string type) => BuiltIn.FirstOrDefault(w => w.Type == type) ?? PrivateWidgets.List.Where(w => w.Type == type).Select(Private).FirstOrDefault();
    static WidgetItem Item(string id) => App.State.Widget(id) ?? WidgetItem.Of("");
    static long Ms => App.Now.ToUnixTimeMilliseconds();

    static WidgetInfo Clock => new("clock", "Clock", "Time and date, plus other time zones", 0, "\uE823", _ => Mensola.Face.Of(Fmt.Time(App.Now), Fmt.Date(App.Now, "ddd d MMM")))
    {
        Card = id =>
        {
            List<string> Zones() => Item(id).Texts("zones"); void Save(IEnumerable<string> z) => App.Set(id, "zones", new global::System.Text.Json.Nodes.JsonArray(z.Select(x => (global::System.Text.Json.Nodes.JsonNode?)x).ToArray()));
            Live? hits = null; var (box, text) = Bits.Field("Add a time zone", "Add a city, such as Tokyo"); text.TextChanged += (_, _) => hits!.Refresh();
            hits = new Live(() => text.Text + string.Join(",", Zones()), () =>
            {
                if (text.Text.Trim() == "") return null; var found = Core.Zones.Find(text.Text, Zones()); if (found.Count == 0) return Bits.Hint("No time zone by that name.");
                return Ui.Column(0, found.Select(z => Bits.Press(Ui.Line(8, Ui.Glyph("\uE710", 11), Bits.Line(z.Replace('_', ' '))), "Add " + Core.Zones.City(z), () => { Save(Zones().Append(z)); text.Text = ""; text.Focus(); })).ToArray());
            });
            return Ui.Column(10, new Live(() => string.Join(",", Zones()) + Fmt.Time(App.Now), () => Zones().Count == 0 ? Bits.Hint("Add a city to see its time next to yours.") : Ui.Column(4, Zones().Select(z =>
            {
                var t = Core.Zones.Time(App.Now, z); return (UIElement)Beside(Bits.Row(Core.Zones.City(z), t is { } at ? Fmt.Time(at) : "–", t is { } day ? Fmt.Date(day, "dddd") : "Windows does not know this one"), Bits.Small("\uE711", "Remove " + Core.Zones.City(z), () => Save(Zones().Where(x => x != z))));
            }).ToArray())), box, hits);
        }
    };
    /// Something wide with small buttons after it.
    static DockPanel Beside(FrameworkElement wide, params UIElement[] small)
    {
        var d = new DockPanel(); var r = Ui.Line(2, small); r.Margin = new Thickness(6, 0, 0, 0); DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); wide.VerticalAlignment = VerticalAlignment.Center; d.Children.Add(wide); return d;
    }

    // Launcher and Most used

    static Face Strip(IReadOnlyList<Shortcut> all) => new(string.Join("|", all.Select(x => $"{x} {x.Kind != "url" && Apps.Icon(x.Target) != null}")), string.Join(", ", all.Select(x => x.Name)), l =>
    {
        double s = (l.Compact ? 36 : l.Wide ? 52 : 46) * l.K; var p = new StackPanel { Orientation = l.Side ? Orientation.Vertical : Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };
        foreach (var x in all)
        {
            var i = Bits.Icon(x, s * 0.8); var b = Bits.Press(new Border { Width = s, Height = s, CornerRadius = new CornerRadius(6 * l.K), Background = Brushes.Transparent, Child = i }, "Open " + x.Name, () => { Shelf.CloseCards(); App.Open(x.Target, x.Name); }, hover: false);
            ((FrameworkElement)i).HorizontalAlignment = HorizontalAlignment.Center; ((FrameworkElement)i).VerticalAlignment = VerticalAlignment.Center; b.Focusable = false; b.ToolTip = x.Name; b.Margin = p.Children.Count == 0 ? default : l.Side ? new Thickness(0, 2 * l.K, 0, 0) : new Thickness(2 * l.K, 0, 0, 0);
            // As on the taskbar: a light plate under the pointer.
            b.MouseEnter += (_, _) => ((Border)b.Content).Background = new SolidColorBrush(Theme.Text) { Opacity = 0.1 }; b.MouseLeave += (_, _) => ((Border)b.Content).Background = Brushes.Transparent; p.Children.Add(b);
        }
        return p;
    });
    static WidgetInfo Launcher => new("launcher", "Launcher", "Apps, folders, files and web links", 5, "\uECA5", w => Shortcut.Read(w) is { Count: > 0 } l ? Strip(l) : new("empty", "Add apps", l =>
    {
        var b = Bits.Press(Ui.Line(6 * l.K, Ui.Glyph("\uE710", 13 * l.K, l.Tone.Text), new TextBlock { Text = "Add apps", FontSize = 13 * l.K, Foreground = l.Tone.Text }), "Add apps", () => SettingsWindow.EditLauncher(w.Id), hover: false); b.Focusable = false; b.Padding = new Thickness(6 * l.K); b.VerticalAlignment = VerticalAlignment.Center; return b;
    })) { Bare = _ => true, Edit = true };

    static int Many(WidgetItem w) => (int)Math.Clamp(w.Number("count") ?? 5, 3, 8);
    static WidgetInfo MostUsed => new("topapps", "Most used", "The apps you spend the most time in, ranked automatically", 5, "\uE734", w => Usage.Ranked(App.Data.Usage).Take(Many(w)).Select(x => new Shortcut("path", x.Path, Apps.Name(x.Path))).ToList() is { Count: > 0 } l ? Strip(l) : Mensola.Face.Of(null, "Learning your apps", "\uE734"))
    {
        Bare = _ => App.Data.Usage.Values.Any(d => d.Count > 0),
        Card = id => Ui.Column(12, new Live(() => string.Join("|", Usage.Ranked(App.Data.Usage).Take(10).Select(x => $"{x} {Apps.Icon(x.Path) != null}")), () =>
        {
            var r = Usage.Ranked(App.Data.Usage).Take(10).ToList(); if (r.Count == 0) return Bits.Hint("Nothing yet. Keep working and your apps appear here within a minute.");
            return Ui.Column(2, r.Select(x =>
            {
                var bar = new ProgressBar { Maximum = r[0].Seconds, Value = x.Seconds, Height = 3 }; var time = Bits.Digits(Fmt.Spent(x.Seconds)); time.MinWidth = 60; time.TextAlignment = TextAlignment.Right; time.Margin = new Thickness(10, 0, 0, 0); time.VerticalAlignment = VerticalAlignment.Center;
                var i = (FrameworkElement)Bits.Picture(Apps.Icon(x.Path), 26); i.Margin = new Thickness(0, 0, 10, 0); var d = new DockPanel(); DockPanel.SetDock(i, Dock.Left); DockPanel.SetDock(time, Dock.Right); d.Children.Add(i); d.Children.Add(time); d.Children.Add(Ui.Column(4, Bits.Line(Apps.Name(x.Path)), bar));
                return (UIElement)Bits.Press(d, $"{Apps.Name(x.Path)}, {Fmt.Spent(x.Seconds)}", () => { Shelf.CloseCards(); App.Open(x.Path, Apps.Name(x.Path)); });
            }).ToArray());
        }), Ui.Between(Ui.Text("Show on the bar"), Ui.Pick("Show on the bar", Enumerable.Range(3, 6).Select(n => (n, $"{n} apps")).ToList(), Many(Item(id)), n => App.Set(id, "count", n))), Bits.Plain("Start over", Rounds.ClearUsage), Bits.Hint("Counts the app in front while you are at the PC. Covers the last 7 days and stays on this PC."))
    };

    static WidgetInfo Divider => new("divider", "Divider", "A thin line to separate groups of tiles", 5, "\uE700", _ => new("", "", l => new Rectangle { Fill = new SolidColorBrush(Theme.Text), Opacity = 0.3, Width = l.Side ? 68 * l.K : 1, Height = l.Side ? 1 : 45 * l.K, Margin = l.Side ? default : new Thickness(3 * l.K, 0, 3 * l.K, 0), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center })) { NoSize = true };
}
