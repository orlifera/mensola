using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace Mensola;

// To-do, Note, Focus timer, Water, Countdown: small things you keep yourself.
static partial class Widgets
{
    static void Todos(Func<List<Todo>, IEnumerable<Todo>> change) => App.Edit(d => d with { Todos = change(d.Todos).ToList() });
    static WidgetInfo Todo => new("todos", "To-do", "A short list you can tick off", 3, "\uE9D5", _ => { var all = App.Data.Todos; var open = all.Where(t => !t.Done).ToList(); return Mensola.Face.Of($"{open.Count}", open.FirstOrDefault()?.Text ?? (all.Count == 0 ? "Nothing to do" : "All done")); })
    {
        Card = _ =>
        {
            TextBox? text = null; (var box, text) = Bits.Field("New task", "Add a task and press Enter", enter: () => { var t = text!.Text.Trim(); if (t != "") Todos(l => l.Append(new Todo { Text = t })); text.Text = ""; });
            return Ui.Column(10, box, new Live(() => string.Join("|", App.Data.Todos), () =>
            {
                var all = App.Data.Todos; if (all.Count == 0) return null; var list = all.Where(t => !t.Done).Concat(all.Where(t => t.Done)).Select(t =>
                {
                    var c = Ui.Check(t.Text, t.Done, on => Todos(l => l.Select(x => x.Id == t.Id ? x with { Done = on } : x))); if (t.Done) { var s = (TextBlock)c.Content; s.TextDecorations = TextDecorations.Strikethrough; s.Opacity = 0.6; }
                    return (UIElement)Beside(c, Bits.Small("\uE711", "Delete " + t.Text, () => Todos(l => l.Where(x => x.Id != t.Id))));
                }).ToList();
                if (all.Any(t => t.Done)) list.Add(Bits.Plain("Clear finished", () => Todos(l => l.Where(t => !t.Done)))); return Ui.Column(4, list.ToArray());
            }));
        }
    };

    static WidgetInfo Note => new("notes", "Note", "One page of plain text, always there", 1, "\uE70B", _ => Mensola.Face.Of(null, App.Data.Note.Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).FirstOrDefault() ?? "Empty note", "\uE70B"))
    {
        Card = _ =>
        {
            var (box, t) = Bits.Field("Note", "Write anything. It saves as you type.", App.Data.Note); t.AcceptsReturn = true; t.TextWrapping = TextWrapping.Wrap; t.VerticalScrollBarVisibility = ScrollBarVisibility.Auto; t.Height = 230; t.VerticalContentAlignment = VerticalAlignment.Top; t.CaretIndex = t.Text.Length;
            ((FrameworkElement)box.Children[1]).VerticalAlignment = VerticalAlignment.Top; ((FrameworkElement)box.Children[1]).Margin = new Thickness(13, 6, 11, 0); t.TextChanged += (_, _) => App.Edit(d => d with { Note = t.Text.Replace("\r\n", "\n") }); return box;
        }
    };

    static void Focus(Func<Focus, Focus> change) => App.Edit(d => d with { Focus = change(d.Focus) });
    static WidgetInfo FocusTimer => new("focus", "Focus timer", "Timed sessions with a finish alert", 2, "\uE916", _ => { var f = App.Data.Focus; return Mensola.Face.Of(Fmt.Clock(f.Remaining(App.Now)), f.Running ? "Focusing" : f.Done > 0 ? $"{f.Done} done today" : "Focus"); })
    {
        Fill = () => { var f = App.Data.Focus; return 1 - (double)f.Remaining(App.Now) / (f.Minutes * 60); },
        Card = _ => Ui.Column(12, new Live(() => $"{App.Data.Focus.Remaining(App.Now)} {App.Data.Focus.Done}", () => Ui.Column(2, Bits.Huge(Fmt.Clock(App.Data.Focus.Remaining(App.Now))), Bits.Hint(App.Data.Focus.Done == 1 ? "1 session finished today" : $"{App.Data.Focus.Done} sessions finished today"))),
            Bits.Segments(new[] { 5, 15, 25, 45, 60 }.Select(n => (n, $"{n}")).ToList(), App.Data.Focus.Minutes, n => Focus(f => f.Reset(n)), " minutes"),
            new Live(() => $"{App.Data.Focus.Running} {App.Data.Focus.Left < App.Data.Focus.Minutes * 60}", () => { var f = App.Data.Focus; return Ui.Line(8, Bits.Strong(f.Running ? "Pause" : f.Left < f.Minutes * 60 ? "Resume" : "Start", () => Focus(x => x.Running ? x.Pause(App.Now) : x.Start(App.Now))), Bits.Plain("Reset", () => Focus(x => x.Reset()))); }))
    };

    static void Glasses(Func<Water, Water> change) => App.Edit(d => d with { Water = change(d.Water) });
    static WidgetInfo Water => new("water", "Water", "Count glasses, with optional reminders", 0, "\uEB42", _ => Mensola.Face.Of($"{App.Data.Water.Glasses}/{App.Data.Water.Goal}", "glasses"))
    {
        Fill = () => (double)App.Data.Water.Glasses / App.Data.Water.Goal,
        Card = _ => Ui.Column(12, new Live(() => $"{App.Data.Water.Glasses} {App.Data.Water.Goal}", () =>
        {
            var w = App.Data.Water; var undo = Bits.Plain("Undo", () => Glasses(x => x with { Glasses = Math.Max(0, x.Glasses - 1) })); undo.IsEnabled = w.Glasses > 0; var less = Ui.IconButton("\uE738", "Lower goal", () => Glasses(x => x with { Goal = Math.Max(1, x.Goal - 1) })); less.IsEnabled = w.Goal > 1; var more = Ui.IconButton("\uE710", "Higher goal", () => Glasses(x => x with { Goal = Math.Min(20, x.Goal + 1) })); more.IsEnabled = w.Goal < 20;
            return Ui.Column(12, Bits.Huge($"{w.Glasses} of {w.Goal}"), Ui.Line(8, Bits.Strong("Add a glass", () => Glasses(x => x with { Glasses = x.Glasses + 1, Last = Ms })), undo), Ui.Between(Ui.Text($"Daily goal: {w.Goal}"), less, more));
        }), Ui.Column(5, Ui.Text("Remind me, 9:00 to 21:00"), Ui.Pick("Remind me, 9:00 to 21:00", [(0, "Off"), (45, "Every 45 min"), (60, "Every hour"), (90, "Every 90 min"), (120, "Every 2 hours")], App.Data.Water.Every, n => Glasses(x => x with { Every = n, Last = Ms }))))
    };

    static WidgetInfo Countdown => new("countdown", "Countdown", "Days until a date", 3, "\uEC92", w =>
    {
        if (Day.Date(w.Text("date")) is not { } d) return Mensola.Face.Of("–", "Pick a date"); int n = Day.Between(App.Today, d); return Mensola.Face.Of($"{Math.Abs(n)}", $"{(Math.Abs(n) == 1 ? "day" : "days")} {(n < 0 ? "since" : "to")} {(w.Text("label") is { Length: > 0 } l ? l : "the day")}");
    })
    {
        Card = id =>
        {
            var (box, t) = Bits.Field("What is it?", "Launch", Item(id).Text("label")); t.TextChanged += (_, _) => App.Set(id, "label", t.Text.Trim()); var at = Day.Date(Item(id).Text("date"));
            var c = new Calendar { SelectedDate = at?.ToDateTime(default), DisplayDate = (at ?? App.Today).ToDateTime(default), FirstDayOfWeek = DayOfWeek.Monday, HorizontalAlignment = HorizontalAlignment.Center, Language = global::System.Windows.Markup.XmlLanguage.GetLanguage("en-GB"), LayoutTransform = new System.Windows.Media.ScaleTransform(0.94, 0.94) /* or the ring around a day is cut off */ }.Named("Date");
            c.SelectedDatesChanged += (_, _) => { if (c.SelectedDate is { } d) App.Set(id, "date", d.ToString("yyyy-MM-dd", global::System.Globalization.CultureInfo.InvariantCulture)); };
            c.PreviewMouseUp += (_, _) => { if (Mouse.Captured is not null and not Calendar) Mouse.Capture(null); }; // the calendar keeps the mouse, and the next click elsewhere would be lost
            return Ui.Column(10, Ui.Text("What is it?"), box, c);
        }
    };
}
