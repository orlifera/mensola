using System.Text.Json.Nodes;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;

namespace Mensola;

// Weather, Calendar, GitHub, Live number, Supabase and private widgets.
static partial class Widgets
{
    static (double Lat, double Lon, string City)? Place(WidgetItem w) => w.Number("lat") is { } a && w.Number("lon") is { } o ? (a, o, w.Text("city")) : null;
    static string Degrees(double v) => $"{Math.Round(v) + 0:0}°";
    static WidgetInfo Weather => new("weather", "Weather", "Now and the next five days", 1, "\uE753", w =>
    {
        var p = Place(w); var f = Feeds.Of<Net.Forecast>(w.Id).Want(p is { } x ? $"{x.Lat} {x.Lon}" : "", 900, () => Net.Weather(p!.Value.Lat, p.Value.Lon));
        if (p == null || f.Value is not { } v) return new($"{p} {f.Error}", p == null ? "Set your city" : f.Error ?? p.Value.City, l => Mensola.Face.Stack(l, Bits.Sky(1, true, 24 * l.K, l.Tone.Accent), Mensola.Face.Sub(l, p == null ? "Set your city" : f.Error ?? p.Value.City)));
        return new($"{v.Temp} {v.Code} {v.IsDay} {p.Value.City}", $"{Math.Round(v.Temp)} degrees, {Bits.SkyName(v.Code)}, {p.Value.City}", l => Mensola.Face.Stack(l, Mensola.Face.Line(l, Mensola.Face.Big(l, Degrees(v.Temp)), Bits.Sky(v.Code, v.IsDay, 24 * l.K, l.Tone.Accent)), Mensola.Face.Sub(l, p.Value.City)));
    })
    {
        Card = id =>
        {
            List<Net.City> hits = []; string note = ""; int turn = 0; Live? found = null; var feed = Feeds.Of<Net.Forecast>(id);
            var now = new Live(() => $"{Place(Item(id))} {feed.Value?.GetHashCode()} {feed.Error}", () =>
            {
                if (Place(Item(id)) is not { } p) return null; if (feed.Value is not { } v) return Ui.Column(4, Ui.Text(p.City, 16, bold: true), Bits.Hint(feed.Error ?? "Loading…"));
                return Ui.Column(4, new UIElement[] { Ui.Text(p.City, 16, bold: true), Bits.Hint($"{Bits.SkyName(v.Code)}, wind {Math.Round(v.Wind)} km/h") }.Concat(v.Days.Select(d =>
                {
                    var name = Day.Date(d.Date) is { } day ? Fmt.Day(day, App.Today) : d.Date; var hi = Bits.Digits($"{Degrees(d.Hi)} / {Degrees(d.Lo)}"); hi.MinWidth = 62; hi.TextAlignment = TextAlignment.Right; var right = d.Rain > 0 ? new UIElement[] { Bits.Line($"{d.Rain}% rain", 11, faint: true), hi } : [hi];
                    var r = Ui.Between(Ui.Line(10, Bits.Sky(d.Code, true, 24), Bits.Line(name, 13)), right); r.Margin = new Thickness(0, 3, 0, 0); return (UIElement)r.Named($"{name}, {Bits.SkyName(d.Code)}, {d.Rain}% rain, {hi.Text}");
                })).ToArray());
            });
            found = new Live(() => note + string.Join("|", hits), () => note != "" ? Bits.Hint(note) : hits.Count == 0 ? null : Ui.Column(0, hits.Select(c => (UIElement)Bits.Press(Bits.Column(0, Bits.Line(c.Name), c.Area == "" ? null : Bits.Line(c.Area, 11, faint: true)), $"{c.Name}, {c.Area}", () =>
            {
                App.Store.Update(s => s.Edit(id, w => w.With("city", c.Name).With("lat", c.Lat).With("lon", c.Lon))); hits = []; found!.Refresh();
            })).ToArray()));
            return Ui.Column(12, now, Bits.OneField("City", "Lisbon", "Find", q =>
            {
                if (q == "") return; int mine = ++turn; hits = []; note = "Searching…"; found!.Refresh(); void Done(List<Net.City> l, string n) { if (mine != turn) return; hits = l; note = n; found.Refresh(); }
                App.Run(async () => { var l = await Net.Cities(q); Done(l, l.Count == 0 ? "No city by that name." : ""); }, e => Done([], e));
            }), found);
        }
    };

    static WidgetInfo Month => new("calendar", "Calendar", "Month view and events from a calendar link", 2, "\uE787", w =>
    {
        var url = w.Text("url"); var now = App.Now; var f = Feeds.Of<List<CalendarEvent>>(w.Id).Want(url, 300, () => Net.Events(url, App.Now)); if (f.Value?.FirstOrDefault(e => !e.AllDay && e.Start > now) is not { } e) return Mensola.Face.Of(Fmt.Date(now, "%d"), Fmt.Date(now, "MMMM"));
        int m = (int)Math.Round((e.Start - now).TotalMinutes); return Mensola.Face.Of(m < 60 ? $"{m} min" : Fmt.Time(e.Start), e.Start.Date > now.Date ? $"{Fmt.Date(e.Start, "ddd")} · {e.Title}" : e.Title);
    })
    {
        Card = id =>
        {
            var feed = Feeds.Of<List<CalendarEvent>>(id); var month = new Live(() => $"{App.Today}", () =>
            {
                var t = App.Today; var first = new DateOnly(t.Year, t.Month, 1); int blank = ((int)first.DayOfWeek + 6) % 7; var g = new UniformGrid { Columns = 7 }; foreach (var d in "MTWTFSS") { var h = Bits.Line($"{d}", 11, faint: true); h.HorizontalAlignment = HorizontalAlignment.Center; g.Children.Add(h); }
                for (int i = 0; i < blank; i++) g.Children.Add(new Border());
                for (int d = 1; d <= DateTime.DaysInMonth(t.Year, t.Month); d++) { var x = Bits.Digits($"{d}", 13, bold: d == t.Day); x.HorizontalAlignment = HorizontalAlignment.Center; x.VerticalAlignment = VerticalAlignment.Center; if (d == t.Day) x.Foreground = Brushes.White; g.Children.Add(new Border { Width = 26, Height = 26, Margin = new Thickness(0, 1, 0, 1), CornerRadius = new CornerRadius(13), Background = d == t.Day ? Look.Solid(0xC42B1C) : null, Child = x }); }
                return Ui.Column(8, Ui.Text(Fmt.Date(App.Now, "MMMM yyyy"), 16, bold: true), g.Named("Today is " + Fmt.Date(App.Now, "dddd d MMMM")));
            });
            var events = new Live(() => $"{Item(id).Text("url")} {feed.Value?.GetHashCode()} {feed.Error} {App.Today}", () =>
            {
                if (Item(id).Text("url") == "") return null; if (feed.Value is not { } all) return Bits.Hint(feed.Error ?? "Loading…"); if (all.Count == 0) return Bits.Hint("Nothing in the next two weeks."); var l = new List<UIElement>();
                foreach (var g in all.GroupBy(e => e.Start < App.Now ? App.Today : DateOnly.FromDateTime(e.Start.DateTime)).OrderBy(g => g.Key))
                {
                    var h = Ui.Text(Fmt.Day(g.Key, App.Today), 12, bold: true, faint: true); h.Margin = new Thickness(0, l.Count == 0 ? 0 : 8, 0, 0); l.Add(h);
                    foreach (var e in g) { var time = Bits.Digits(e.AllDay ? "All day" : Fmt.Time(e.Start), 13); time.Width = 56; var d = new DockPanel(); DockPanel.SetDock(time, Dock.Left); d.Children.Add(time); d.Children.Add(Bits.Line(e.Title, 13)); l.Add(d); }
                }
                return Ui.Column(3, l.ToArray());
            });
            var link = new Expander { Header = "Calendar link", IsExpanded = Item(id).Text("url") == "", Content = Ui.Column(8, Bits.OneField("Secret iCal address", "https://calendar.google.com/…/basic.ics", "Save", v => App.Set(id, "url", v), Item(id).Text("url")), Bits.Hint("In Google Calendar: Settings, your calendar, Integrate calendar. It stays on this PC.")) };
            return Ui.Column(12, month, events, link);
        }
    };

    static WidgetInfo Repo => new("github", "GitHub repo", "Stars, forks and open issues of one repo", 4, "\uE734", w =>
    {
        var repo = w.Text("repo"); var f = Feeds.Of<GitHubClient.Repo>(w.Id).Want(repo == "" ? "" : repo + "|" + Accounts.Git.Login, 600, () => Accounts.GitHub.Repository(repo));
        return f.Value is { } v ? Mensola.Face.Of(Fmt.Short(v.Stars), v.Name.Split('/')[^1], "\uE735") : Mensola.Face.Of(null, repo == "" ? "Choose a repo" : f.Error ?? "Loading…", "\uE734");
    })
    {
        Card = id =>
        {
            var feed = Feeds.Of<GitHubClient.Repo>(id); return Ui.Column(12, new Live(() => $"{Item(id).Text("repo")} {feed.Value} {feed.Error}", () => feed.Value is { } v ? Bits.Column(4, Ui.Text(v.Name, 16, bold: true), Bits.Row("Stars", Fmt.Number(v.Stars)), Bits.Row("Forks", Fmt.Number(v.Forks)), Bits.Row("Open issues and pull requests", Fmt.Number(v.Issues)), v.Pushed is { } p ? Bits.Row("Last push", Fmt.Date(p.ToLocalTime(), "d MMM yyyy")) : null, Bits.Plain("Open on GitHub", () => App.Open(v.Url))) : Item(id).Text("repo") == "" ? null : Bits.Hint(feed.Error ?? "Loading…")),
                Bits.OneField("Repository", "owner/repository", "Save", v => App.Set(id, "repo", global::System.Text.RegularExpressions.Regex.Replace(v, @"^https?://github\.com/|\.git$|/$", "")), Item(id).Text("repo")));
        }
    };

    static WidgetInfo Inbox => new("ghinbox", "GitHub inbox", "Reviews, pull requests, issues and notifications", 4, "\uF003", w =>
    {
        var on = Accounts.Git; var f = Feeds.Of<GitHubClient.Box>(w.Id).Want(on.SignedIn ? "in:" + on.Login : "", 180, Accounts.GitHub.Inbox); if (!on.SignedIn) return Mensola.Face.Of(null, "Connect GitHub", "\uF003");
        return f.Value is { } v ? Mensola.Face.Of(Fmt.Short(v.Review.Count), v.Failing > 0 ? $"to review, {v.Failing} failing" : "to review", "\uF003") : Mensola.Face.Of(null, f.Error ?? "Loading…", "\uF003");
    })
    {
        Card = id =>
        {
            var feed = Feeds.Of<GitHubClient.Box>(id); return new Live(() => $"{Accounts.Git.SignedIn} {feed.Value?.GetHashCode()} {feed.Error}", () =>
            {
                if (!Accounts.Git.SignedIn) return Ui.Column(10, Bits.Hint("Connect your GitHub account first."), Bits.Strong("Open settings", () => { Shelf.CloseCards(); SettingsWindow.Show("GitHub"); })); if (feed.Value is not { } v) return Bits.Hint(feed.Error ?? "Loading…");
                void Go(string url) { App.Open(url); Shelf.CloseCards(); }
                UIElement Head(string title, string n, string url) => Bits.Press(Ui.Between(Bits.Line(title, 14, bold: true), Bits.Digits(n), Ui.Glyph("\uE8A7", 11)), $"{title}, {n}", () => Go(url));
                UIElement Part(string title, GitHubClient.Part p, int most, string url) => Ui.Column(0, new[] { Head(title, Fmt.Number(p.Count), url) }.Concat(p.Items.Take(most).Select(x =>
                {
                    var (glyph, tone, say) = x.Checks switch { "SUCCESS" => ("\uE930", 3, "Checks passed"), "FAILURE" or "ERROR" => ("\uEA39", 2, "Checks failed"), "PENDING" or "EXPECTED" => ("\uE823", 1, "Checks running"), _ => ("\uECCA", 5, x.Draft ? "Draft" : "No checks") };
                    var g = Ui.Glyph(glyph, 13, Look.Accent(tone)); g.Margin = new Thickness(0, 0, 8, 0); var d = new DockPanel(); DockPanel.SetDock(g, Dock.Left); d.Children.Add(g); d.Children.Add(Ui.Column(0, Bits.Line(x.Title, 13), Bits.Line($"{x.Repo} #{x.Number}", 11, faint: true))); var b = Bits.Press(d, $"{x.Title}, {x.Repo} #{x.Number}, {say}", () => Go(x.Url)); b.ToolTip = $"{x.Title} ({say.ToLowerInvariant()})"; return (UIElement)b;
                })).ToArray());
                return Bits.Column(12, Part("Waiting for your review", v.Review, 5, "https://github.com/pulls/review-requested"), Part("Your pull requests", v.Mine, 5, "https://github.com/pulls"), Part("Assigned to you", v.Assigned, 3, "https://github.com/issues/assigned"),
                    v.Unread is { } n ? Head("Unread notifications", n >= 50 ? "50+" : $"{n}", "https://github.com/notifications") : null, Bits.Hint(feed.Error ?? "Refreshes every three minutes."));
            });
        }
    };

    static WidgetInfo Number => new("number", "Live number", "Any number from a JSON address", 0, "\uE8EC", w =>
    {
        string url = w.Text("url"), path = w.Text("path"); if (url == "") return Mensola.Face.Of("123", "Set a source"); var f = Feeds.Of<double>(w.Id).Want(url + "|" + path, 300, () => Net.Number(url, path));
        return Mensola.Face.Of(f.Has ? Fmt.Short(f.Value) : "–", f.Error ?? (w.Text("label") is { Length: > 0 } l ? l : "Live number"));
    })
    {
        Card = id =>
        {
            var feed = Feeds.Of<double>(id); var w = Item(id); TextBox? label = null, url = null, path = null; void Save() => App.Store.Update(s => s.Edit(id, x => x.With("label", label!.Text.Trim()).With("url", url!.Text.Trim()).With("path", path!.Text.Trim())));
            (var a, label) = Bits.Field("Label", "Visitors today", w.Text("label"), Save); (var b, url) = Bits.Field("JSON address", "https://example.com/stats.json", w.Text("url"), Save); (var c, path) = Bits.Field("Path to the number", "data.visitors", w.Text("path"), Save);
            return Ui.Column(10, new Live(() => $"{Item(id).Text("url") == ""} {feed.Error} {feed.Has} {feed.Value}", () => Item(id).Text("url") == "" ? null : Bits.Hint(feed.Error ?? (feed.Has ? $"Now {Fmt.Number(feed.Value)}" : "Loading…"))), Ui.Column(4, Ui.Text("Label"), a), Ui.Column(4, Ui.Text("JSON address"), b), Ui.Column(4, Ui.Text("Path to the number"), c), Bits.Strong("Save", Save), Bits.Hint("Checked every five minutes. Point it at an endpoint of your own for sales, users or signups."));
        }
    };

    // Supabase

    public sealed record Table(string Name, string Time); public sealed record Rows(Count Total, Count? Today = null);
    static UIElement NeedLogin() => Ui.Column(10, Bits.Hint("Sign in to your Supabase project first."), Bits.Strong("Open settings", () => { Shelf.CloseCards(); SettingsWindow.Show("Supabase"); }));
    static List<Table> Tables(WidgetItem w) => w.Items("tables").OfType<JsonObject>().Select(o => { string S(string k) => o[k] is JsonValue v && v.TryGetValue(out string? s) ? s : ""; return new Table(S("table"), S("time")); }).Where(t => t.Name != "").ToList();
    static void SaveTables(string id, IEnumerable<Table> t) => App.Set(id, "tables", new JsonArray(t.Select(x => (JsonNode)new JsonObject { ["table"] = x.Name, ["time"] = x.Time }).ToArray()));
    static async Task<List<Rows>> Load(List<Table> t)
    {
        var midnight = "gte." + PrivateWidget.Iso(new DateTimeOffset(App.Now.Date, TimeZoneInfo.Local.GetUtcOffset(App.Now.Date))); var c = await Accounts.Supabase.Counts(t.SelectMany(x => x.Time == "" ? new[] { new CountQuery(x.Name) } : [new CountQuery(x.Name), new CountQuery(x.Name, (x.Time, midnight))]));
        int i = 0; return t.Select(x => x.Time == "" ? new Rows(c[i++]) : new Rows(c[i++], c[i++])).ToList();
    }
    static WidgetInfo Supabase => new("supabase", "Supabase", "Row counts for the tables you choose", 3, "\uE968", w =>
    {
        var on = Accounts.Supa; var t = Tables(w); var f = Feeds.Of<List<Rows>>(w.Id).Want(on.SignedIn && t.Count > 0 ? on.Email + on.Url + string.Join(",", t) : "", 300, () => Load(t)); if (!on.SignedIn || t.Count == 0) return Mensola.Face.Of(null, on.SignedIn ? "Add a table" : "Sign in", "\uE968");
        var r = f.Value?.FirstOrDefault(); return Mensola.Face.Of(r?.Total.N is { } n ? Fmt.Short(n) : "–", r?.Total.Error ?? (r?.Today?.N is { } d && d > 0 ? $"{t[0].Name}, +{d} today" : t[0].Name), "\uE968");
    })
    {
        Card = id =>
        {
            var feed = Feeds.Of<List<Rows>>(id); TextBox? table = null, time = null;
            void Add() { string n = table!.Text.Trim(), c = time!.Text.Trim(); var t = Tables(Item(id)); if (n == "" || t.Any(x => x.Name == n) || t.Count >= 8) return; SaveTables(id, t.Append(new(n, c))); table.Text = time.Text = ""; }
            (var a, table) = Bits.Field("Table", "orders", enter: Add); (var b, time) = Bits.Field("Date column", "created_at", enter: Add); var form = Ui.Column(8, Ui.Text("Table"), a, Ui.Text("Date column, to count new rows today (optional)"), b, Bits.Strong("Add table", Add));
            var list = new Live(() => $"{string.Join(",", Tables(Item(id)))} {feed.Value?.GetHashCode()}", () =>
            {
                var t = Tables(Item(id)); form.Visibility = t.Count < 8 ? Visibility.Visible : Visibility.Collapsed; if (t.Count == 0) return Bits.Hint("Add a table to watch its row count. Counts refresh every five minutes.");
                return Ui.Column(4, t.Select((x, i) => { var r = feed.Value is { } v && i < v.Count ? v[i] : null; return (UIElement)Beside(Bits.Row(x.Name, r == null ? "…" : r.Total.N is { } n ? Fmt.Number(n) : "–", r?.Total.Error ?? r?.Today?.Error ?? (r?.Today?.N is { } d ? $"+{Fmt.Number(d)} today" : null)), Bits.Small("\uE711", "Remove " + x.Name, () => SaveTables(id, Tables(Item(id)).Where(y => y != x)))); }).ToArray());
            });
            var all = Ui.Column(12, list, form); return new Live(() => $"{Accounts.Supa.SignedIn}", () => { if (all.Parent is Border b0) b0.Child = null; return Accounts.Supa.SignedIn ? all : NeedLogin(); });
        }
    };

    // Private widgets

    static readonly Dictionary<string, string> symbols = new() { ["cart"] = "\uE719", ["bag"] = "\uE719", ["person"] = "\uE77B", ["person.2"] = "\uE716", ["person.3"] = "\uE716", ["envelope"] = "\uE715", ["star"] = "\uE734", ["heart"] = "\uEB51", ["bell"] = "\uEA8F", ["phone"] = "\uE717", ["calendar"] = "\uE787", ["clock"] = "\uE823", ["house"] = "\uE80F", ["flag"] = "\uE7C1", ["tag"] = "\uE8EC", ["creditcard"] = "\uE8C7", ["chart.bar"] = "\uE9D2", ["shippingbox"] = "\uE7B8", ["exclamationmark.triangle"] = "\uE7BA", ["checkmark.circle"] = "\uE930", ["doc"] = "\uE8A5", ["globe"] = "\uE774" };
    /// Codes name the symbols of the Mac. The common ones have a match here, the rest get a lock.
    static string Symbol(string? name) => name != null && symbols.TryGetValue(name.EndsWith(".fill") ? name[..^5] : name, out var g) ? g : "\uE72E";
    static WidgetInfo Private(PrivateWidget d)
    {
        PrivateWidget.Headline Head(WidgetItem w) => d.Headlines.FirstOrDefault(h => h.Key == w.Text("headline")) ?? d.Headlines[0]; int rows = d.Rows.Count;
        return new(d.Type, d.Name, d.About ?? "Private widget", d.Tone ?? 0, Symbol(d.Symbol), w =>
        {
            var on = Accounts.Supa; var h = Head(w); var icon = Symbol(h.Symbol ?? d.Symbol); var f = Feeds.Of<List<Count>>(w.Id).Want(on.SignedIn ? on.Email + on.Url + global::System.Text.Json.JsonSerializer.Serialize(d) : "", 300, () => Accounts.Supabase.Counts(d.Queries(App.Now)));
            if (!on.SignedIn || f.Value is not { } v || v.Count != rows) return Mensola.Face.Of(null, on.SignedIn ? f.Error ?? "Loading…" : "Sign in", icon); var main = v[h.Row]; int alert = h.AlertRow is { } a ? v[a].N ?? 0 : 0;
            return Mensola.Face.Of(main.N is { } n ? Fmt.Short(n) : "–", main.Error ?? h.Caption + (alert > 0 ? $", {alert} {h.AlertCaption}" : ""), icon);
        })
        {
            Card = id =>
            {
                var feed = Feeds.Of<List<Count>>(id); return new Live(() => $"{Accounts.Supa.SignedIn} {feed.Value?.GetHashCode()} {feed.Error} {Item(id).Text("headline")}", () =>
                {
                    if (!Accounts.Supa.SignedIn) return NeedLogin(); var l = new List<UIElement>();
                    if (feed.Value is { } v && v.Count == rows) { int i = 0; foreach (var g in d.Groups) l.Add(Ui.Column(1, new UIElement[] { Ui.Text(g.Title, 12, bold: true, faint: true) }.Concat(g.Rows.Select(r => Bits.Row(r.Label, v[i++].N is { } n ? Fmt.Number(n) : "–"))).ToArray())); l.Add(Bits.Hint(v.Select(c => c.Error).FirstOrDefault(e => e != null) ?? "Refreshes every five minutes.")); }
                    else l.Add(Bits.Hint(feed.Error ?? "Loading…"));
                    if (d.Headlines.Count > 1) l.Add(Ui.Column(5, Ui.Text("On the tile"), Bits.Segments(d.Headlines.Select(h => (h.Key, h.Label)).ToList(), Head(Item(id)).Key, k => App.Set(id, "headline", k), " on the tile"))); return Ui.Column(12, l.ToArray());
                });
            }
        };
    }
}
