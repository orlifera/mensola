using System.IO.Compression;
using System.Net;
using System.Text;
using System.Text.Json;
using Mensola.Core;
using Xunit;

/// Stands in for the internet: answers in the process, and remembers what was asked.
sealed class Fake(Func<HttpRequestMessage, string, HttpResponseMessage?> answer) : HttpMessageHandler
{
    public readonly List<(HttpMethod Method, Uri Url, string? Auth, string? Prefer, string Body)> Seen = []; public bool Offline;
    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage r, CancellationToken stop)
    {
        var body = r.Content == null ? "" : await r.Content.ReadAsStringAsync(stop);
        lock (Seen) Seen.Add((r.Method, r.RequestUri!, r.Headers.Authorization?.ToString(), r.Headers.TryGetValues("Prefer", out var p) ? p.First() : null, body));
        if (Offline) throw new HttpRequestException("offline");
        await Task.Yield(); HttpResponseMessage? a; lock (Seen) a = answer(r, body); if (a == null) { await Task.Delay(-1, stop); throw new InvalidOperationException(); }
        a.RequestMessage = r; return a;
    }
    public static HttpResponseMessage Say(int code, object? o = null) => new((HttpStatusCode)code) { Content = new StringContent(o as string ?? JsonSerializer.Serialize(o ?? new { }), Encoding.UTF8, "application/json") };
}
sealed class Vault : ISecret { public string? Value; public bool Shut; public string? Token => Value == null ? null : JsonDocument.Parse(Value).RootElement.GetProperty("Token").GetString(); public string? Read() => Value; public void Save(string v) { if (Shut) throw new Problem("shut"); Value = v; } public void Clear() => Value = null; }

public class SupabaseTests
{
    readonly string dir = Path.Combine(Directory.CreateTempSubdirectory().FullName, "s"); readonly Vault vault = new(); readonly Fake server;
    string live = "A1"; int refreshes; readonly Dictionary<string, (int, object)> instead = []; readonly HashSet<string> silent = [];
    public SupabaseTests()
    {
        server = new((r, body) =>
        {
            var path = r.RequestUri!.AbsolutePath; if (silent.Contains(path)) return null; if (instead.TryGetValue(path, out var a)) return Fake.Say(a.Item1, a.Item2);
            object Session() => new { access_token = live, refresh_token = $"R{refreshes + 1}", expires_in = 3600 };
            if (r.Headers.GetValues("apikey").First() != "pub") return Fake.Say(401, new { message = "Invalid API key" });
            if (path == "/auth/v1/token")
            {
                if (r.RequestUri.Query.Contains("password")) return body.Contains("\"password\":\"right\"") ? Fake.Say(200, Session()) : Fake.Say(400, new { error_code = "invalid_credentials" });
                if (!body.Contains($"\"R{refreshes + 1}\"")) return Fake.Say(400, new { msg = "bad refresh" }); refreshes++; live = $"A{refreshes + 1}"; return Fake.Say(200, Session());
            }
            if (path == "/auth/v1/logout") return Fake.Say(204);
            if (r.Headers.Authorization?.ToString() != "Bearer " + live) return Fake.Say(401); if (path.EndsWith("/nope")) return Fake.Say(404);
            var ok = Fake.Say(200); ok.Content.Headers.TryAddWithoutValidation("Content-Range", "0-9/" + (path.EndsWith("/leads") ? r.RequestUri.Query.Contains("outcome=is.null") ? "1118" : "1395" : "7")); return ok;
        });
    }
    SupabaseClient Client() => new(dir, vault, new HttpClient(server));
    async Task<SupabaseClient> SignedIn() { var s = Client(); await s.SignIn("https://x.test/rest/v1", "pub", "o@x.it", "right"); return s; }
    static CountQuery[] Tables(int n) => Enumerable.Range(0, n).Select(i => new CountQuery("t" + i)).ToArray();

    [Fact] public void Address()
    {
        foreach (var bad in new[] { "http://evil.example", "hello", "", "file:///x" }) Assert.Throws<Problem>(() => SupabaseClient.Origin(bad));
        Assert.Equal("https://abc.supabase.co", SupabaseClient.Origin(" https://abc.supabase.co/rest/v1")); Assert.Equal("https://x.test:8443", SupabaseClient.Origin("https://x.test:8443/a"));
    }
    [Fact] public async Task SignInAndCount()
    {
        var s = Client(); Assert.Equal("Wrong email or password", (await Assert.ThrowsAsync<Problem>(() => s.SignIn("https://x.test", "pub", "o@x.it", "wrong"))).Message); Assert.False(s.Status().SignedIn);
        foreach (var (k, e, p) in new[] { ("", "a", "b"), ("a b", "a", "b"), ("pub", "", "b"), ("pub", "a", "") }) await Assert.ThrowsAsync<Problem>(() => s.SignIn("https://x.test", k, e, p));
        s = await SignedIn(); Assert.Equal(new("https://x.test", "pub", "o@x.it", true), s.Status());
        var c = await s.Counts([new("leads"), new("leads", ("outcome", "is.null")), new("phone-lead"), new("nope"), new("bad name")]);
        Assert.Equal([new(1395), new(1118), new(7), new(null, "No table called nope"), new(null, "That table name does not look right")], c);
        Assert.Equal("count=exact", server.Seen.Last(x => x.Method == HttpMethod.Head).Prefer); Assert.DoesNotContain("right", File.ReadAllText(Path.Combine(dir, "supabase.json"))); Assert.Equal("R1", vault.Token);
    }
    [Fact] public async Task ARestartRefreshesOnceAndSavesTheNewToken() { await SignedIn(); var c = await Client().Counts(Tables(8)); Assert.All(c, x => Assert.Equal(7, x.N)); Assert.Equal(1, refreshes); Assert.Equal("R2", vault.Token); }
    [Fact] public async Task ExpiredOnTheServerRetriesOnce() { var s = await SignedIn(); live = "REVOKED"; var c = await s.Counts(Tables(5)); Assert.All(c, x => Assert.Equal(7, x.N)); Assert.Equal(1, refreshes); }
    [Fact] public async Task OfflineKeepsTheSessionAndABadTokenEndsIt()
    {
        await SignedIn(); server.Offline = true; var s = Client(); Assert.Equal([new(null, "No connection")], await s.Counts([new("a")])); Assert.Equal("R1", vault.Token);
        server.Offline = false; refreshes = 5; Assert.Equal("Signed out. Sign in again in Settings", (await s.Counts([new("a")]))[0].Error); Assert.Null(vault.Value); Assert.False(s.Status().SignedIn); Assert.Equal("o@x.it", s.Status().Email);
    }
    [Fact] public async Task BeforeSigningIn() { var s = Client(); Assert.Equal(new(), s.Status()); Assert.Equal([new(null, "Sign in to Supabase in Settings")], await s.Counts([new("a")])); }
    [Fact] public async Task SignInSaysWhatIsWrong()
    {
        foreach (var (body, want) in new (object, string)[] { (new { msg = "Locked" }, "Locked"), (new { error_description = "Too old" }, "Too old"), (new { message = "No such key" }, "No such key"), (new { }, "Supabase answered 500"), ("<html>", "Supabase answered 500") })
        { instead["/auth/v1/token"] = (500, body); Assert.Equal(want, (await Assert.ThrowsAsync<Problem>(SignedIn)).Message); }
        instead["/auth/v1/token"] = (200, "<html>"); Assert.Equal("Supabase did not return a session", (await Assert.ThrowsAsync<Problem>(SignedIn)).Message); Assert.Null(vault.Value);
    }
    [Fact] public async Task ASessionWithoutAnEndLastsAnHour() { instead["/auth/v1/token"] = (200, new { access_token = "A1", refresh_token = "R1" }); var s = await SignedIn(); Assert.Equal(7, (await s.Counts([new("a")]))[0].N); Assert.Equal(0, refreshes); }
    [Fact] public async Task AServerProblemKeepsTheSession() { await SignedIn(); instead["/auth/v1/token"] = (503, new { }); Assert.Equal([new(null, "Supabase answered 503")], await Client().Counts([new("a")])); Assert.Equal("R1", vault.Token); }
    [Fact] public async Task CountsSayWhatIsWrong()
    {
        var s = await SignedIn(); foreach (var (t, code) in new[] { ("bad", 400), ("shut", 403), ("down", 500), ("odd", 200) }) instead["/rest/v1/" + t] = (code, new { });
        Assert.Equal(["Check the column names for bad", "No access to shut", "Supabase answered 500", "Supabase did not return a count", "Check the column names for a"], (await s.Counts([new("bad"), new("shut"), new("down"), new("odd"), new("a", ("a b", "eq.1"))])).Select(c => c.Error));
    }
    [Fact] public async Task LeavingStopsTheQuestions() { var s = await SignedIn(); silent.Add("/rest/v1/a"); using var stop = new CancellationTokenSource(100); Assert.Null((await s.Counts([new("a")], stop.Token).WaitAsync(TimeSpan.FromSeconds(10)))[0].N); }
    [Fact] public async Task SignOut() { var s = await SignedIn(); Assert.False((await s.SignOut()).SignedIn); Assert.Null(vault.Value); Assert.Equal("/auth/v1/logout", server.Seen[^1].Url.AbsolutePath); Assert.False(Client().Status().SignedIn); }
    [Fact] public async Task ARefusedVaultIsTold() { await SignedIn(); vault.Shut = true; Assert.False((await SignedIn()).Status().Kept); Assert.Null(vault.Value); } // and the earlier token is gone
    [Fact] public async Task ATokenOnlyGoesToItsOwnAddress()
    {
        await SignedIn(); Assert.Equal("https://x.test", JsonDocument.Parse(vault.Value!).RootElement.GetProperty("Url").GetString()); var file = Path.Combine(dir, "supabase.json"); int before = server.Seen.Count;
        File.WriteAllText(file, File.ReadAllText(file).Replace("https://x.test", "https://evil.test")); var s = Client(); Assert.False(s.Status().SignedIn); Assert.Equal([new(null, "Sign in to Supabase in Settings")], await s.Counts([new("a")])); Assert.Equal(before, server.Seen.Count);
        foreach (var bad in new[] { "R1", "null", "{}", "{\"Url\":\"https://evil.test\"}" }) { vault.Value = bad; Assert.False(Client().Status().SignedIn); }
        vault.Value = "{\"Url\":\"http://x.test\",\"Token\":\"R1\"}"; File.WriteAllText(file, File.ReadAllText(file).Replace("https://evil.test", "http://x.test")); Assert.False(Client().Status().SignedIn); // never without encryption
    }
    [Fact] public async Task SettingsThatCannotBeSavedLeaveNoToken()
    {
        await SignedIn(); var file = Path.Combine(dir, "supabase.json"); File.Delete(file); Directory.CreateDirectory(file); // a folder in its place: saving fails
        var s = Client(); var now = await s.SignIn("https://y.test", "pub", "o@x.it", "right"); Assert.Equal((true, false), (now.SignedIn, now.Kept)); Assert.Null(vault.Value); Assert.Equal(7, (await s.Counts([new("a")]))[0].N); Assert.False(Client().Status().SignedIn);
    }
}

public class PrivateWidgetTests
{
    static string Code(string json)
    {
        using var m = new MemoryStream(); using (var d = new DeflateStream(m, CompressionLevel.Optimal, true)) d.Write(Encoding.UTF8.GetBytes(json));
        return PrivateWidget.Prefix + Convert.ToBase64String(m.ToArray()).Replace('+', '-').Replace('/', '_').TrimEnd('=');
    }
    const string Shop = """{"type":"shop","name":"Shop","groups":[{"title":"Orders","rows":[{"label":"Open","table":"orders","filters":[["status","eq.open"]]},{"label":"This week","table":"orders","filters":[["created_at","gte.{midnight-7d}"],["created_at","lte.{now+24h}"]]}]}],"headlines":[{"key":"open","label":"Open","row":0,"caption":"orders open","alertRow":1,"alertCaption":"new"}]}""";
    [Fact] public void ACode()
    {
        var line = Code(Shop); var w = PrivateWidget.Read("  " + line[..20] + "\n" + line[20..] + " "); Assert.Equal("Shop", w.Name); Assert.Equal(2, w.Rows.Count); var q = w.Queries(new DateTimeOffset(2026, 1, 10, 13, 0, 0, TimeSpan.FromHours(1)));
        Assert.Equal([("status", "eq.open")], q[0].Filters); Assert.Equal(["gte.2026-01-02T23:00:00.000Z", "lte.2026-01-11T12:00:00.000Z"], q[1].Filters.Select(f => f.Test));
    }
    /// Made by scripts/widget-code.py from the example in docs/private-widgets.md: the codes for the Mac work here too.
    [Fact] public void ACodeFromTheScript() { var w = PrivateWidget.Read(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "fixtures", "shop.txt"))); Assert.Equal(("Shop", "cart", 3, 4, 2), (w.Name, w.Symbol, w.Tone, w.Rows.Count, w.Headlines.Count)); }
    [Fact] public void ARowWithoutFilters()
    {
        var w = PrivateWidget.Read(Code("""{"type":"shop","name":"Shop","groups":[{"title":"Orders","rows":[{"label":"All","table":"orders"}]}],"headlines":[{"key":"all","label":"All","row":0,"caption":"orders"}]}""")); Assert.Empty(w.Queries(DateTimeOffset.Now)[0].Filters); Assert.Null(w.Headlines[0].AlertRow);
        var now = new DateTimeOffset(2026, 1, 10, 12, 0, 0, TimeSpan.Zero); Assert.Equal("gte.2026-01-10T12:00:00.000Z", PrivateWidget.Fill("gte.{now}", now)); Assert.Equal("eq.{later}", PrivateWidget.Fill("eq.{later}", now));
    }
    [Fact] public void BadCodes()
    {
        foreach (var bad in new[] { "", "hello", "mensola1.", "mensola1.!!!!", "mensola1.AAAA", Code("{}"), Code("null"), Code(Shop.Replace("\"row\":0", "\"row\":9")), Code(Shop.Replace("\"alertRow\":1", "\"alertRow\":-1")), Code(Shop.Replace("\"type\":\"shop\"", "\"type\":\"../x\"")), Code(Shop.Replace("""["status","eq.open"]""", """["status"]""")),
            Code(Shop.Replace("""["status","eq.open"]""", """[null,null]""")), Code(Shop.Replace("\"rows\":[", "\"rows\":[null,")), Code(Shop.Replace("\"name\":\"Shop\"", "\"name\":\"Shop\",\"tone\":99")), Code(new string(' ', 2_000_000) + Shop) }) Assert.Throws<Problem>(() => PrivateWidget.Read(bad));
    }
}

public class GitHubTests
{
    readonly string dir = Path.Combine(Directory.CreateTempSubdirectory().FullName, "g"); readonly Vault vault = new(); readonly Fake server; string good = "ghp_" + new string('a', 30); int notifications = 200; bool partial; readonly Dictionary<string, (int, object)> instead = [];
    public GitHubTests()
    {
        object Pr(int n, object? state) => new { title = $"PR {n}", url = $"https://github.com/o/r/pull/{n}", number = n, isDraft = false, repository = new { nameWithOwner = "o/r" }, commits = new { nodes = new[] { new { commit = new { statusCheckRollup = state } } } } };
        object Repo(string n) => new { full_name = n, stargazers_count = 5, forks_count = 1, open_issues_count = 2, pushed_at = "2026-01-01T00:00:00Z", html_url = "https://github.com/" + n };
        server = new((r, _) =>
        {
            var auth = r.Headers.Authorization?.ToString(); bool ok = auth == "Bearer " + good; var path = r.RequestUri!.AbsolutePath; if (auth != null && !ok) return Fake.Say(401); if (instead.TryGetValue(path, out var a)) return Fake.Say(a.Item1, a.Item2);
            return path switch
            {
                "/user" => ok ? Fake.Say(200, new { login = "octo" }) : Fake.Say(401),
                "/graphql" => !ok ? Fake.Say(401) : Fake.Say(200, new { data = new { review = partial ? null : new { issueCount = 2, nodes = new[] { Pr(1, new { state = "SUCCESS" }), null } }, mine = new { issueCount = 30, nodes = new[] { Pr(2, new { state = "FAILURE" }), Pr(3, null) } }, assigned = new { issueCount = 0, nodes = Array.Empty<object>() } }, errors = partial ? new[] { new { message = "Resource not accessible" } } : [] }),
                "/notifications" => Fake.Say(notifications, new[] { new { id = "1" }, new { id = "2" } }),
                "/repos/o/private" => ok ? Fake.Say(200, Repo("o/private")) : Fake.Say(404), "/repos/org/public" => auth == null ? Fake.Say(200, Repo("org/public")) : Fake.Say(403), _ => Fake.Say(404),
            };
        });
    }
    GitHubClient Client() => new(dir, vault, new HttpClient(server));
    static async Task Says(string want, Func<Task> work) => Assert.Equal(want, Problem.Say((await Record.ExceptionAsync(work))!));

    [Fact] public async Task ConnectAndInbox()
    {
        var c = Client(); foreach (var bad in new[] { "", "short", "has space in the middle of it", "ghp_" + new string('b', 30) }) await Assert.ThrowsAsync<Problem>(() => c.SignIn(bad)); Assert.Null(vault.Value);
        Assert.Equal(new("octo", true), await c.SignIn(" " + good + "\n")); Assert.Equal(good, vault.Value); Assert.DoesNotContain("ghp_", File.ReadAllText(Path.Combine(dir, "github.json")));
        var b = await Client().Inbox(); Assert.Equal(2, b.Review.Count); Assert.Equal([1], b.Review.Items.Select(i => i.Number)); Assert.Equal(30, b.Mine.Count); Assert.Equal(1, b.Failing); Assert.Null(b.Mine.Items[1].Checks); Assert.Equal(2, b.Unread); Assert.Equal("octo", Client().Status().Login);
        Assert.All(server.Seen, s => Assert.Equal(("api.github.com", "https"), (s.Url.Host, s.Url.Scheme)));
    }
    [Fact] public async Task ALimitedToken() { var c = Client(); await c.SignIn(good); notifications = 403; partial = true; var b = await c.Inbox(); Assert.Null(b.Unread); Assert.Equal(0, b.Review.Count); Assert.Equal(30, b.Mine.Count); }
    [Fact] public async Task AnExpiredTokenIsForgotten() { var c = Client(); await c.SignIn(good); good = "other"; await Says("The GitHub token has expired. Add a new one in Settings", c.Inbox); Assert.False(c.Status().SignedIn); Assert.Null(vault.Value); }
    [Fact] public async Task Repositories()
    {
        var c = Client(); Assert.Equal(5, (await c.Repository("org/public")).Stars); await Says("Not found", () => c.Repository("o/private")); foreach (var bad in new[] { "../user", "a/..", "a/b/c", "a", "a/b?x" }) await Says("Write it as owner/repository", () => c.Repository(bad));
        await c.SignIn(good); Assert.Equal("o/private", (await c.Repository("o/private")).Name); Assert.Equal("org/public", (await c.Repository("org/public")).Name); // falls back to no token
    }
    [Fact] public async Task GapsAndProblems()
    {
        var c = Client(); Assert.Equal(new(), c.Status()); await Says("Connect GitHub in Settings", c.Inbox); await c.SignIn(good); notifications = 403;
        instead["/graphql"] = (200, """{"data":{"mine":{"issueCount":1,"nodes":[{"title":"T","url":"u","number":4},{"title":"no number"}]}}}"""); var b = await c.Inbox(); Assert.Equal(new GitHubClient.Item("T", "", 4, "u"), b.Mine.Items.Single()); Assert.Equal(0, b.Failing); Assert.Equal(0, b.Review.Count);
        foreach (var (code, body, want) in new[] { (200, """{"errors":[{"message":"Try again"}]}""", "Try again"), (200, "{}", "GitHub did not answer the question"), (429, "{}", "Limit reached, try later"), (502, "<html>", "GitHub answered 502"), (200, "<html>", "The answer was not in the expected form") }) { instead["/graphql"] = (code, body); await Says(want, c.Inbox); }
        Assert.True(c.Status().SignedIn); Assert.False(c.SignOut().SignedIn); Assert.Null(vault.Value);
    }
}

public class NetTests : IDisposable
{
    readonly HttpClient real = Net.Http; readonly Dictionary<string, (int, string)> answers = []; readonly Fake web;
    public NetTests() { web = new((r, _) => answers.TryGetValue(r.RequestUri!.Host + r.RequestUri.AbsolutePath, out var a) ? Fake.Say(a.Item1, a.Item2) : Fake.Say(404)); Net.Http = Net.Client(web); }
    public void Dispose() => Net.Http = real;
    static async Task Says(string want, Func<Task> work) => Assert.Equal(want, Problem.Say((await Record.ExceptionAsync(work))!));

    [Fact] public void GivesUpInTime() { Assert.Equal(12, real.Timeout.TotalSeconds); Assert.Equal("Mensola", real.DefaultRequestHeaders.UserAgent.ToString()); }
    [Fact] public async Task OnlyWebAddresses() { foreach (var bad in new[] { "", "hello", "file:///etc/hosts", "https://", "ftp://x.test/a" }) await Says("Only web addresses work here", () => Net.Text(bad)); Assert.Empty(web.Seen); }
    [Fact] public async Task Problems()
    {
        foreach (var (code, want) in new[] { (404, "Not found"), (403, "Limit reached, try later"), (429, "Limit reached, try later"), (500, "The site answered 500") }) { answers["x.test/a"] = (code, ""); await Says(want, () => Net.Text("https://x.test/a")); }
        answers["api.frankfurter.dev/v1/latest"] = (200, "<html>"); await Says("The answer was not in the expected form", () => Net.Rates()); answers["api.frankfurter.dev/v1/latest"] = (200, "[]"); await Says("The answer was not in the expected form", () => Net.Rates());
    }
    [Fact] public async Task Cities()
    {
        const string at = "geocoding-api.open-meteo.com/v1/search"; answers[at] = (200, """{"results":[{"name":"Rome","admin1":"Lazio","country":"Italy","latitude":41.9,"longitude":12.5},{"name":"Rome","country":"United States","latitude":34.3,"longitude":-85.2}]}""");
        Assert.Equal([new("Rome", "Lazio, Italy", 41.9, 12.5), new("Rome", "United States", 34.3, -85.2)], await Net.Cities("São & Co=1")); Assert.EndsWith("name=S%C3%A3o%20%26%20Co%3D1", web.Seen[^1].Url.AbsoluteUri); answers[at] = (200, "{}"); Assert.Empty(await Net.Cities("zzz"));
    }
    [Fact] public async Task Weather()
    {
        answers["api.open-meteo.com/v1/forecast"] = (200, """{"current":{"temperature_2m":7.5,"weather_code":80,"wind_speed_10m":12,"is_day":0},"daily":{"time":["2026-01-05","2026-01-06","2026-01-07"],"weather_code":[1,2,3],"temperature_2m_max":[9,10],"temperature_2m_min":[1,2,3],"precipitation_probability_max":[40,null,5]}}""");
        var old = System.Globalization.CultureInfo.CurrentCulture; System.Globalization.CultureInfo.CurrentCulture = new("it-IT"); var w = await Net.Weather(41.9, 12.5); System.Globalization.CultureInfo.CurrentCulture = old;
        Assert.Equal((7.5, 80, 12.0, false), (w.Temp, w.Code, w.Wind, w.IsDay)); Assert.Equal([new("2026-01-05", 1, 9, 1, 40), new("2026-01-06", 2, 10, 2, 0)], w.Days); Assert.Contains("latitude=41.9&longitude=12.5", web.Seen[^1].Url.Query);
    }
    [Fact] public async Task RatesAndNumbers()
    {
        answers["api.frankfurter.dev/v1/latest"] = (200, """{"rates":{"USD":1.1,"EUR":0.9}}"""); var r = await Net.Rates(); Assert.Equal((1.1, 1.0), (r["USD"], r["EUR"])); // a euro is always a euro
        answers["x.test/stats"] = (200, """{"data":[{"visitors":"42"}]}"""); Assert.Equal(42, await Net.Number("https://x.test/stats", "data[0].visitors")); await Says("No number found at that path", () => Net.Number("https://x.test/stats", "data[1]"));
    }
    [Fact] public async Task CalendarAddress()
    {
        var now = DateTimeOffset.UtcNow; answers["x.test/me.ics"] = (200, $"BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:{now.AddDays(1):yyyyMMdd'T'HHmmss'Z'}\r\nSUMMARY:Dive\r\nEND:VEVENT\r\nEND:VCALENDAR"); Assert.Equal("Dive", (await Net.Events("webcal://x.test/me.ics", now)).Single().Title); Assert.Equal("https", web.Seen[^1].Url.Scheme);
        answers["x.test/me.ics"] = (200, "<html>"); await Says("That address is not a calendar", () => Net.Events("https://x.test/me.ics", now));
    }
}
