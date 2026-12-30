using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Mensola;

/// Draws the bar, a card or a page of the settings with invented data, for the tests and the README.
/// MENSOLA_SHOW is "bar", "card <widget>", "tile <widget>" or "page <name>". With " out" at the end nobody is signed in.
/// "+2" after a page leaves out its first two groups, because a picture cannot be taller than the screen. MENSOLA_CODE is the code of a private widget.
static class Samples
{
    public static void Draw(string show, string path)
    {
        bool nobody = show.EndsWith(" out"); if (nobody) show = show[..^4]; App.Frozen = new DateTimeOffset(2026, 5, 13, 10, 12, 0, TimeZoneInfo.Local.GetUtcOffset(new DateTime(2026, 5, 13))); Fill(nobody); var (what, name) = show.Split(' ', 2) is [var a, var b] ? (a, b) : (show, "");
        if (what == "page") { var (page, skip) = name.Split('+') is [var p1, var n] ? (p1, int.Parse(n)) : (name, 0); var c = (StackPanel)SettingsWindow.Page(page); c.Children.RemoveRange(1, skip); Shot.Save(c, 640, path); return; }
        if (what == "card") { var w = App.State.Profiles.SelectMany(p => p.Widgets).First(x => x.Type == name); Shot.Save(Card.Make(w.Id, Widgets.Info(name)!, () => { }), double.NaN, path); return; }
        var over = new Canvas(); var g = new Grid(); g.Children.Add(new Tiles(_ => { }, over)); g.Children.Add(over); Shot.Save(g, double.NaN, path);
    }
    static void Fill(bool signedOut)
    {
        Readings.Now = new(23, 58, 9.3 * 1073741824, 16.0 * 1073741824, 212.0 * 1073741824, 476.0 * 1073741824, 84, false, new TimeSpan(3, 7, 20, 0)); NowPlaying.Current = new("Media Player", "Low Tide", "The Harbour Lights", true, Cover());
        Clips.Items = ["Meet at the north pier at 13:00", "https://example.com/tides", "(120 + 35) * 1.22"];
        static GitHubClient.Item Pr(string t, string r, int n, string? c) => new(t, "acme/" + r, n, $"https://github.com/acme/{r}/pull/{n}", c); Accounts.GitSample = signedOut ? new("", false) : new("octocat", true); Accounts.SupaSample = signedOut ? new("", "", "", false) : new("https://example.supabase.co", "", "sam@example.com", true);
        if (Host.Env("CODE") is { } code) PrivateWidgets.Add(code);
        foreach (var w in App.State.Profiles.SelectMany(p => p.Widgets))
        {
            if (PrivateWidgets.List.FirstOrDefault(d => d.Type == w.Type) is { } own) Feeds.Of<List<Count>>(w.Id).Show(own.Rows.Select((_, i) => new Count(new[] { 7, 31, 2, 1204 }[i % 4])).ToList());
            foreach (var x in Shortcut.Read(w)) if (x.Kind != "url") Apps.Preload(x.Target);
            if (w.Type == "weather") Feeds.Of<Net.Forecast>(w.Id).Show(new(19, 2, 11, true, [new("2026-05-13", 2, 21, 13, 0), new("2026-05-14", 0, 24, 14, 0), new("2026-05-15", 61, 18, 12, 80), new("2026-05-16", 3, 19, 11, 20), new("2026-05-17", 95, 17, 10, 65)]));
            if (w.Type == "calendar") { CalendarEvent E(string t, double h, bool all = false) { var s = App.Now.AddHours(h - 10.2); return new(t, s, s.AddHours(all ? 24 : 1), all); } Feeds.Of<List<CalendarEvent>>(w.Id).Show([E("Bakery site review", 10.75), E("Lunch with Sam", 13), E("Tide clock demo", 34.5), E("Harbour festival", 72, true)]); }
            if (w.Type == "github") Feeds.Of<GitHubClient.Repo>(w.Id).Show(new("acme/tides", 12840, 311, 27, App.Now.AddDays(-2), "https://github.com/acme/tides"));
            if (w.Type == "ghinbox") Feeds.Of<GitHubClient.Box>(w.Id).Show(new(new(2, [Pr("Add dark mode to the invoice page", "billing", 482, "SUCCESS"), Pr("Speed up the search index", "search", 119, "PENDING")]), new(3, [Pr("Let people export their data", "web", 1204, "SUCCESS"), Pr("Retry failed webhooks", "api", 877, "FAILURE"), Pr("Update the onboarding copy", "web", 1198, "SUCCESS")]), new(1, [Pr("Totals are off by one cent", "billing", 475, null)]), 6));
            if (w.Type == "number") Feeds.Of<double>(w.Id).Show(1284); if (w.Type == "supabase") Feeds.Of<List<Widgets.Rows>>(w.Id).Show([new(new(1395), new(12)), new(new(248))]);
        }
        foreach (var f in App.Data.Usage.Values.SelectMany(d => d.Keys).Concat(App.Data.Files)) Apps.Preload(f);
    }
    static BitmapSource Cover()
    {
        var v = new DrawingVisual(); using (var c = v.RenderOpen())
        {
            c.DrawRectangle(new LinearGradientBrush(Color.FromRgb(0xF6, 0xA8, 0x5C), Color.FromRgb(0x2D, 0x4B, 0x73), 90), null, new Rect(0, 0, 300, 300)); c.DrawEllipse(Brushes.Moccasin, null, new Point(200, 120), 38, 38);
            for (int i = 0; i < 4; i++) c.DrawGeometry(new SolidColorBrush(Color.FromRgb((byte)(40 - i * 8), (byte)(90 - i * 18), (byte)(130 - i * 22))), null, Geometry.Parse(FormattableString.Invariant($"M0,{180 + i * 30}C80,{160 + i * 30} 160,{205 + i * 30} 300,{175 + i * 30}V300H0Z")));
        }
        var b = new RenderTargetBitmap(300, 300, 96, 96, PixelFormats.Pbgra32); b.Render(v); b.Freeze(); return b;
    }
}
