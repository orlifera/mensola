using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Mensola.Core;
using Xunit;

public class CoreTests
{
    static string Temporary() => Directory.CreateTempSubdirectory().FullName;
    static DateTimeOffset At(string s) => DateTimeOffset.Parse(s, System.Globalization.CultureInfo.InvariantCulture);

    // The clock

    [Fact] public void NextBeat()
    {
        Assert.Equal(180_000, Beat.Next(125_000, 60)); Assert.Equal(240_000, Beat.Next(180_000, 60)); Assert.Equal(8_000, Beat.Next(7_250, 1)); // on the minute, the next one
        Assert.Equal(0, Beat.Next(-1, 60));
    }
    [Fact] public void EveryMinuteIsSeenOnce()
    {
        var b = new Beat(); Assert.True(b.Began(60, 60_000)); Assert.False(b.Began(60, 60_000)); Assert.False(b.Began(60, 119_999)); Assert.True(b.Began(60, 120_000));
        Assert.True(b.Began(60, 9_000_000)); // after hours of sleep, at the first look
        Assert.True(b.Began(60, 300_000)); Assert.False(b.Began(60, 300_500)); // the clock was set back: it does not wait for the old time to come round
        Assert.True(b.Began(1, 300_500)); Assert.True(b.Began(1, 301_000));
    }
    [Fact] public void TheTimerNeverWaitsLong()
    {
        Assert.Equal(55_000, Beat.Wait(5_000, [60])); Assert.Equal(750, Beat.Wait(7_250, [60, 1])); Assert.Equal(1, Beat.Wait(59_999, [60])); Assert.Equal(Beat.Longest, Beat.Wait(5_000, []));
        Assert.Equal(2_000, Beat.Wait(5_000, [60], 7_000)); Assert.Equal(1, Beat.Wait(5_000, [60], 3_000)); Assert.Equal(Beat.Longest, Beat.Wait(5_000, [], 99_000_000)); // the end of a focus session, also one that has passed
    }

    // Small tools

    [Fact] public void Sums()
    {
        foreach (var (s, v) in new[] { ("2+3*4", 14), ("(120+35)*1.22", 189.1), ("-2^2", -4), ("2^3^2", 512), ("10%*50", 5), ("1,5+1", 2.5), ("0.1+0.2", 0.3), ("2e3", 2000), ("6÷2×3", 9), (".5+5.", 5.5), ("2e", double.NaN) })
            if (double.IsNaN(v)) Assert.Throws<Problem>(() => Calculator.Run(s)); else Assert.Equal(v, Calculator.Run(s));
        foreach (var s in new[] { "2+", "1/0", "alert(1)", "(2", "", ".", new string('(', 5000), new string('(', 499) }) { Assert.Throws<Problem>(() => Calculator.Run(s)); Assert.Null(Calculator.Try(s)); }
    }
    [Fact] public void UnitsConvert()
    {
        Assert.Equal(100, Units.Convert("Temperature", 212, "°F", "°C")!.Value, 9); Assert.Equal(1.609344, Units.Convert("Length", 1, "mi", "km")!.Value, 12); Assert.Null(Units.Convert("Length", 1, "kg", "m"));
        foreach (var g in Units.Groups) foreach (var u in Units.Names(g.Name)) Assert.Equal(5, Units.Convert(g.Name, 5, u, u)!.Value, 9);
        Assert.Empty(Units.Names("Colour")); Assert.Null(Units.Convert("Colour", 1, "a", "b"));
    }
    [Fact] public void NumbersInJson()
    {
        var j = JsonSerializer.Deserialize<JsonElement>("""{"a":[{"b":"12.5"}],"t":true}"""); Assert.Equal(12.5, Net.Pick(j, "a[0].b"));
        foreach (var bad in new[] { "x.y", "a[7].b", "a[-1]", "t", "", "a[0].b.c" }) Assert.Throws<Problem>(() => Net.Pick(j, bad));
    }
    [Fact] public void Texts()
    {
        Assert.Equal("1,234.5", Fmt.Number(1234.5)); Assert.Equal("0.33", Fmt.Number(1 / 3.0)); Assert.Equal("70.8k", Fmt.Short(70_800)); Assert.Equal("1.2M", Fmt.Short(1_200_000)); Assert.Equal("9,999", Fmt.Short(9_999));
        Assert.Equal("0.000621371", Fmt.Significant(0.000621371192)); Assert.Equal("123,457", Fmt.Significant(123456.789)); Assert.Equal("0", Fmt.Significant(0)); Assert.Equal("1.1", Fmt.Significant(1.1));
        Assert.Equal("25:00", Fmt.Clock(1500)); Assert.Equal("60:05", Fmt.Clock(3605)); Assert.Equal("1m", Fmt.Spent(5)); Assert.Equal("2h 5m", Fmt.Spent(7500)); Assert.Equal("1h 0m", Fmt.Spent(3599)); Assert.Equal("465 GB", Fmt.Bytes(499e9)); Assert.Equal("1.8 TB", Fmt.Bytes(2e12));
        Assert.Equal("Wed 13 May", Fmt.Date(At("2026-05-13T10:12:00Z"), "ddd d MMM")); Assert.Equal("10:12", Fmt.Time(At("2026-05-13T10:12:00Z")));
        var d = new DateOnly(2026, 5, 13); Assert.Equal("Today", Fmt.Day(d, d)); Assert.Equal("Tomorrow", Fmt.Day(d.AddDays(1), d)); Assert.Equal("Saturday 16 May", Fmt.Day(d.AddDays(3), d));
    }
    [Fact] public void Cities()
    {
        Assert.Equal(["Asia/Tokyo"], Zones.Find("tokyo", [])); Assert.Empty(Zones.Find("tokyo", ["Asia/Tokyo"])); Assert.Contains("America/New_York", Zones.Find("new york", [])); Assert.Equal("New York", Zones.City("America/New_York"));
        Assert.InRange(Zones.All.Count(Zones.Known), Zones.All.Length * 95 / 100, Zones.All.Length); foreach (var z in Zones.All) if (!Zones.Known(z)) Assert.DoesNotContain(z, Zones.Find(Zones.City(z), [], 99));
        Assert.Equal("19:12", Fmt.Time(Zones.Time(At("2026-05-13T10:12:00Z"), "Asia/Tokyo")!.Value)); Assert.Null(Zones.Time(At("2026-05-13T10:12:00Z"), "Nowhere"));
    }

    // Saved data

    const string Old = """
        {"version":1,"theme":"dark","size":1,"edge":"left","align":"center","display":"primary","autohide":false,"active":"p1","profiles":[
         {"id":"p1","name":"Everyday","widgets":[{"id":"w1","type":"clock","cfg":{"zones":["Asia/Tokyo"]}},{"id":"w2","type":"something-new","cfg":{"deep":{"x":[1,true,null]}}},{"id":"w3","type":"todos","size":"wide","cfg":{}}]}],
         "data":{"usage":{"2026-12-24":{"/A.app":60}},"todos":[{"id":"t1","text":"Milk","done":false}],"note":"hi","files":["/a"],"colors":[],"focus":{"minutes":25,"left":900,"running":false,"endsAt":1766700000123,"done":2,"day":"2026-12-24"},"water":{"goal":8,"glasses":3,"every":0,"day":"2026-12-24","last":0}}}
        """;
    static Store<AppState> Open(string text) { var d = Temporary(); File.WriteAllText(Path.Combine(d, "state.json"), text); return new(d); }
    static string[] Ids(Store<AppState> s) => s.State.Profile.Widgets.Select(w => w.Id).ToArray();

    [Fact] public void ReadsWhatTheMacWrites()
    {
        var s = Open(Old); Assert.Equal("dark", s.State.Theme); Assert.Equal(Edge.Left, s.State.Edge); Assert.True(s.State.FullscreenHide); // a missing setting reads as its default
        Assert.Equal(["Milk"], s.State.Data.Todos.Select(t => t.Text)); Assert.Equal(1766700000123, s.State.Data.Focus.EndsAt); Assert.Equal(60, s.State.Data.Usage["2026-12-24"]["/A.app"]);
        s.Update(x => x.With(d => d with { Note = "changed" })); var r = new Store<AppState>(s.Folder);
        Assert.Equal("changed", r.State.Data.Note); Assert.Equal("""{"x":[1,true,null]}""", r.State.Widget("w2")!.Cfg["deep"]!.ToJsonString()); Assert.Equal("wide", r.State.Widget("w3")!.Look); Assert.Equal(["Asia/Tokyo"], r.State.Widget("w1")!.Texts("zones"));
    }
    [Fact] public void TheFirstStart()
    {
        AppState.FirstApps = () => [new("path", @"C:\Windows\explorer.exe", "File Explorer")];
        var s = new Store<AppState>(Temporary()); Assert.True(File.Exists(Path.Combine(s.Folder, "state.json"))); Assert.Equal(["Everyday", "Work"], s.State.Profiles.Select(p => p.Name)); Assert.Equal(s.State.Profiles[0].Id, s.State.Active);
        Assert.Equal("File Explorer", Shortcut.Read(s.State.Profile.Widgets.First(w => w.Type == "launcher")).Single().Name); Assert.Equal(Ids(s), Ids(new(s.Folder)));
    }
    [Fact] public void ADamagedFileIsKept() { var s = Open("{bad"); Assert.NotEmpty(s.State.Profiles); Assert.Equal("{bad", File.ReadAllText(Path.Combine(s.Folder, "state.json.damaged"))); }
    [Fact] public void OneBadFieldDoesNotLoseTheRest()
    {
        var s = Open("""{"theme":5,"edge":"middle","size":"big","align":2,"profiles":[7,{"id":"a","name":"A","widgets":[{"nope":1},{"id":"w","type":"clock","cfg":[1]},{"id":"v","type":"water","size":4}]}],"data":{"todos":"x","note":"keep","focus":{"minutes":0,"left":"x","done":3},"water":[],"files":["a",{},"b"]}}""").State;
        Assert.Equal("system", s.Theme); Assert.Equal(Edge.Bottom, s.Edge); Assert.Equal(Align.Center, s.Align); Assert.Equal(1, s.Size); Assert.Equal(["w", "v"], s.Profile.Widgets.Select(w => w.Id)); Assert.Empty(s.Profile.Widgets[0].Cfg); Assert.Equal("a", s.Active);
        Assert.Equal("keep", s.Data.Note); Assert.Equal(3, s.Data.Focus.Done); Assert.Equal(1, s.Data.Focus.Minutes); Assert.Equal(8, s.Data.Water.Goal); Assert.Equal(["a", "b"], s.Data.Files);
    }
    [Fact] public void Arrange()
    {
        var s = Open(Old); s.Update(x => x.Arrange("w1", "w3", true)); Assert.Equal(["w2", "w3", "w1"], Ids(s)); s.Update(x => x.Arrange("w1", "w2", false)); Assert.Equal(["w1", "w2", "w3"], Ids(s));
        s.Update(x => x.Arrange("w1", "gone", true)); s.Update(x => x.Arrange("gone", "w1", true)); s.Update(x => x.Arrange("w1", "w1", true)); Assert.Equal(["w1", "w2", "w3"], Ids(s)); s.Update(x => x.Arrange("w3", "w1", true)); Assert.Equal(["w1", "w3", "w2"], Ids(new(s.Folder)));
        s.Update(x => x.DeleteProfile("p1")); Assert.Single(s.State.Profiles); // the last profile stays
    }
    [Fact] public void WidgetsAreAddedChangedAndRemoved()
    {
        var s = new Store<AppState>(Temporary()); int told = 0; s.Changed += () => told++;
        s.Update(x => x.Add("dice")); var id = s.State.Profile.Widgets[^1].Id; Assert.True(s.State.Uses("dice")); Assert.False(s.State.Uses("nothing"));
        s.Update(x => x.Set(id, "sides", 20)); Assert.Equal(20, s.State.Widget(id)!.Number("sides")); Assert.Equal(2, told);
        s.Update(x => x.Set("gone", "sides", 6)); s.Update(x => x.Set(id, "sides", 20)); Assert.Equal(2, told); // nothing changed, so nobody is told
        var other = s.State.Profiles[1]; s.Update(x => x.Set(other.Widgets[0].Id, "x", true)); Assert.True((bool)s.State.Profiles[1].Widgets[0].Cfg["x"]!); // also on a profile that is not in view
        s.Update(x => x.Remove(id)); Assert.Null(s.State.Widget(id)); s.Update(x => x.DeleteProfile(x.Active)); Assert.Equal(other.Id, s.State.Active);
        s.Update(x => x.AddProfile("New")); Assert.Equal("New", s.State.Profile.Name); Assert.Empty(s.State.Profile.Widgets); s.Update(x => x.DeleteProfile(other.Id)); Assert.Equal("New", s.State.Profile.Name);
    }
    [Fact] public void ASaveWaitsForAReader()
    {
        if (!OperatingSystem.IsWindows()) return; // only Windows refuses to replace a file that is open
        var s = Open(Old); using (var f = new FileStream(Path.Combine(s.Folder, "state.json"), FileMode.Open, FileAccess.Read, FileShare.Read)) { var t = Task.Delay(100).ContinueWith(_ => f.Dispose()); s.Update(x => x.With(d => d with { Note = "b" })); t.Wait(); }
        Assert.True(s.Saved); Assert.Equal("b", new Store<AppState>(s.Folder).State.Data.Note);
    }
    [Fact] public void AFailedSaveIsTold()
    {
        var d = Temporary(); File.WriteAllText(Path.Combine(d, "x"), ""); string? m = null; var s = new Store<AppState>(Path.Combine(d, "x", "y")) { Problem = t => m = t };
        s.Update(x => x with { Theme = "dark" }); Assert.NotNull(m); Assert.False(s.Saved); Assert.Equal("dark", s.State.Theme);
    }
    [Fact] public void Launcher()
    {
        var a = new Shortcut("path", @"C:\A.exe", "A"); var l = Shortcut.Link(" www.example.com/x "); Assert.Equal(new("url", "https://www.example.com/x", "example.com"), l);
        foreach (var bad in new[] { "", "  ", "file:///C:/x", "javascript:alert(1)", "hello", "https://" }) Assert.Null(Shortcut.Link(bad));
        var w = WidgetItem.Of("launcher", Shortcut.Save([a, l! with { Icon = "p.png" }])); Assert.Equal([a, l with { Icon = "p.png" }], Shortcut.Read(w));
        Assert.Equal("evil.png", Shortcut.Read(WidgetItem.Of("launcher", (JsonObject)JsonNode.Parse("""{"items":[{"target":"https://a.b","kind":"url","icon":"..\\..\\evil.png"},{"name":"no target"},3]}""")!)).Single().Icon);
    }
    [Fact] public void MostUsed()
    {
        var u = Usage.Add(new() { ["2026-12-10"] = new() { ["A"] = 500 }, ["2026-12-24"] = new() { ["A"] = 60 }, ["junk"] = new() { ["A"] = 5 } }, "2026-12-25", new Dictionary<string, double> { ["A"] = 5, ["B"] = 10 });
        Assert.Equal(["2026-12-24", "2026-12-25"], u.Keys.Order()); Assert.Equal([("A", 65.0), ("B", 10.0)], Usage.Ranked(u)); u = Usage.Add(u, "2026-12-25", new Dictionary<string, double> { ["B"] = 5 }); Assert.Equal(15, u["2026-12-25"]["B"]);
        Assert.Equal(["2026-12-25", "2026-12-31"], Usage.Add(u, "2026-12-31", new Dictionary<string, double>()).Keys.Order()); Assert.Equal(["2027-1-1"], Usage.Add(u, "2027-1-1", new Dictionary<string, double>()).Keys);
    }
    [Fact] public void DayKeys()
    {
        Assert.Equal("2026-1-5", Day.Key(At("2026-01-05T23:59:00+01:00"))); Assert.Equal(new DateOnly(2026, 1, 5), Day.Date("2026-01-05")); foreach (var bad in new[] { "", "2026-2-30", "x-1-1", "2026-13-1", "2026-1" }) Assert.Null(Day.Date(bad));
        Assert.Equal(-1, Day.Between(new(2026, 1, 1), new(2025, 12, 31)));
    }

    // Focus and water

    /// Lanterna for Windows reads the focus timer from state.json, so these names, a plain true or false, and whole milliseconds since 1970 have to stay.
    [Fact] public void FocusFormatForLanterna()
    {
        var s = new Store<AppState>(Temporary()); var file = Path.Combine(s.Folder, "state.json"); var now = DateTimeOffset.FromUnixTimeMilliseconds(1798648500000);
        s.Update(x => x.With(d => d with { Focus = d.Focus.Start(now) })); var text = File.ReadAllText(file); using (var j = JsonDocument.Parse(text))
        {
            var f = j.RootElement.GetProperty("data").GetProperty("focus"); Assert.Equal(JsonValueKind.True, f.GetProperty("running").ValueKind); Assert.Equal(JsonValueKind.Number, f.GetProperty("endsAt").ValueKind); Assert.Equal("1798650000000", f.GetProperty("endsAt").GetRawText());
        }
        // The sample that Lanterna is tested with says the same.
        using var sample = JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "fixtures", "mensola-state.json"))); using var mine = JsonDocument.Parse(text);
        foreach (var p in sample.RootElement.GetProperty("data").GetProperty("focus").EnumerateObject()) Assert.Equal(p.Value.GetRawText(), mine.RootElement.GetProperty("data").GetProperty("focus").GetProperty(p.Name).GetRawText());
        s.Update(x => x.With(d => d with { Focus = d.Focus.Pause(now.AddMinutes(5)) })); using var k = JsonDocument.Parse(File.ReadAllText(file)); Assert.Equal(JsonValueKind.False, k.RootElement.GetProperty("data").GetProperty("focus").GetProperty("running").ValueKind);
    }
    [Fact] public void FocusCountsDown()
    {
        DateTimeOffset T(double s) => DateTimeOffset.FromUnixTimeMilliseconds((long)(s * 1000)); var f = new Focus { Left = 90 }; Assert.Equal(90, f.Remaining(T(0)));
        f = f.Start(T(1000)); Assert.Equal(1_090_000, f.EndsAt); Assert.Equal(90, f.Remaining(T(1000))); Assert.Equal(90, f.Remaining(T(1000.4))); Assert.Equal(61, f.Remaining(T(1029.5))); Assert.Equal(0, f.Remaining(T(5000))); Assert.Same(f, f.Start(T(1010)));
        var p = f.Pause(T(1030)); Assert.False(p.Running); Assert.Equal(60, p.Left); Assert.Equal(60, p.Remaining(T(9999))); Assert.Equal(1_260_000, p.Start(T(1200)).EndsAt);
        Assert.False(f.Over(T(1089.9))); Assert.True(f.Over(T(1090))); Assert.False(p.Over(T(9999))); var e = f.Finish(); Assert.Equal((false, 1500, 1), (e.Running, e.Left, e.Done)); Assert.Equal((45, 2700, false), (f.Reset(45).Minutes, f.Reset(45).Left, f.Reset(45).Running));
        Assert.Equal(1500, (new Focus { Left = 0 }).Start(T(0)).Remaining(T(0))); // paused in the last second, then resumed: a new session, not one of no length
    }
    [Fact] public void WaterReminder()
    {
        var noon = At("2026-01-05T12:00:00+01:00"); var w = new Water(); Assert.False(w.ReminderDue(noon)); w = w with { Every = 60, Last = noon.ToUnixTimeMilliseconds() - 61 * 60000 }; Assert.True(w.ReminderDue(noon));
        Assert.False(w.ReminderDue(noon.AddHours(9))); Assert.True(w.ReminderDue(noon.AddHours(8.9))); Assert.False(w.ReminderDue(noon.AddHours(-3.1))); Assert.False((w with { Glasses = 8 }).ReminderDue(noon)); Assert.False((w with { Last = noon.ToUnixTimeMilliseconds() - 59 * 60000 }).ReminderDue(noon));
    }

    // Placement

    static readonly Edge[] edges = Enum.GetValues<Edge>();
    [Fact] public void WhereTheBarGoes()
    {
        var room = new Box(0, 30, 1000, 700); Assert.Equal(new Box(300, 642, 400, 80), Placement.Bar(400, 80, room, Edge.Bottom, Align.Center, 8)); Assert.Equal(new Box(592, 38, 400, 80), Placement.Bar(400, 80, room, Edge.Top, Align.End, 8));
        Assert.Equal(new Box(8, 38, 80, 300), Placement.Bar(80, 300, room, Edge.Left, Align.Start, 8)); Assert.Equal(984, Placement.Bar(5000, 80, room, Edge.Bottom, Align.Center, 8).W);
        foreach (var e in edges) foreach (var a in Enum.GetValues<Align>())
            {
                var (w, h) = Placement.Side(e) ? (80, 400) : (400, 80); var b = Placement.Bar(w, h, room, e, a, 8); Assert.True(room.Holds(b));
                foreach (var t in new[] { new Box(b.X, b.Y, 50, 50), new Box(b.Right - 50, b.Bottom - 50, 50, 50) }) { var c = Placement.Card(312, 300, t, b, room, e, 8); Assert.True(room.Holds(c), $"{e} {a}"); Assert.False(c.Meets(b), $"{e} {a}"); }
            }
    }
    [Fact] public void SlidingAway()
    {
        var s = new Box(100, 0, 1000, 800);
        foreach (var (e, b, x, y) in new[] { (Edge.Bottom, new Box(400, 642, 400, 80), 600, 799), (Edge.Top, new Box(400, 8, 400, 80), 600, 0), (Edge.Left, new Box(108, 200, 80, 400), 100, 300), (Edge.Right, new Box(1012, 200, 80, 400), 1099, 300) })
        {
            Assert.True(Placement.Touches(x, y, b, s, e), $"{e}"); Assert.False(Placement.Touches(600, 400, b, s, e)); Assert.False(Placement.Touches(Placement.Side(e) ? x : 150, Placement.Side(e) ? 700 : y, b, s, e), $"beside the bar, {e}");
            Assert.False(Placement.Away(b, s, e).Meets(s)); Assert.False(Placement.Touches(x, y + 5000, b, s, e)); // on another display
        }
    }
    [Fact] public void FullScreenPrograms()
    {
        var s = new Box(0, 0, 1920, 1080); Assert.True(FullScreen.Is(s, s, "Chrome_WidgetWin_1", false, false)); Assert.True(FullScreen.Is(s, s, "Game", true, false)); Assert.False(FullScreen.Is(new(-8, -8, 1936, 1096), s, "Notepad", true, true)); // maximised, with a taskbar that hides
        Assert.False(FullScreen.Is(new(0, 0, 1920, 1040), s, "Notepad", false, false)); foreach (var k in new[] { "Progman", "WorkerW", "Shell_TrayWnd" }) Assert.False(FullScreen.Is(s, s, k, false, false));
    }
    [Fact] public void Secrets()
    {
        Assert.True(Secret.Marked(["Text", "ExcludeClipboardContentFromMonitorProcessing"], null)); Assert.True(Secret.Marked(["Text", "Clipboard Viewer Ignore"], null)); Assert.True(Secret.Marked(null, null)); Assert.True(Secret.Marked([], null));
        Assert.True(Secret.Marked(["Text", "CanIncludeInClipboardHistory"], 0)); Assert.False(Secret.Marked(["Text", "CanIncludeInClipboardHistory"], 1)); Assert.False(Secret.Marked(["Text"], null));
    }
    [Fact] public void ProblemsInWords() { Assert.Equal("No connection", Problem.Say(new HttpRequestException("x"))); Assert.Equal("No connection", Problem.Say(new TaskCanceledException())); Assert.Equal("The answer was not in the expected form", Problem.Say(new JsonException())); Assert.Equal("Oops", Problem.Say(new Problem("Oops"))); Assert.Equal("y", Problem.Say(new ArgumentException("y"))); }
}
