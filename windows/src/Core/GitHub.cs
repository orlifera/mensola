using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Mensola.Core;

/// Where a token lives. The app uses the Credential Manager of Windows; tests use memory. Save throws when it is refused.
public interface ISecret { string? Read(); void Save(string value); void Clear(); }

/// GitHub with the person's own token. The token goes to api.github.com and nowhere else, and is only used to read.
public sealed class GitHubClient(string folder, ISecret secret, HttpClient http)
{
    public sealed record State(string Login = "", bool SignedIn = false, bool Kept = true);
    public sealed record Item(string Title, string Repo, int Number, string Url, string? Checks = null, bool Draft = false);
    public sealed record Part(int Count, List<Item> Items) { public static Part None => new(0, []); }
    /// Unread is null when the token may not read notifications.
    public sealed record Box(Part Review, Part Mine, Part Assigned, int? Unread) { public int Failing => Mine.Items.Count(i => i.Checks is "FAILURE" or "ERROR"); }
    public sealed record Repo(string Name, int Stars, int Forks, int Issues, DateTimeOffset? Pushed, string Url);

    const string Api = "https://api.github.com";
    string? token; string login = ""; bool kept = true, loaded;
    string File => Path.Combine(folder, "github.json");

    void Load()
    {
        if (loaded) return; loaded = true; try { token = secret.Read(); } catch (Problem) { }
        try { login = JsonSerializer.Deserialize<Dictionary<string, string>>(System.IO.File.ReadAllText(File))?.GetValueOrDefault("login") ?? ""; } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { }
    }
    public State Status() { Load(); return new(token == null ? "" : login, token != null, kept); }

    public async Task<State> SignIn(string text)
    {
        Load(); var t = text.Trim(); if (!Regex.IsMatch(t, @"\A[A-Za-z0-9_]{20,255}\z")) throw new Problem("Paste a GitHub token. It starts with github_pat_ or ghp_");
        var (d, code) = await Send("/user", t); if (code == 401) throw new Problem("GitHub does not accept that token");
        if (code != 200 || S(d, "login") is not { } name) throw Wrong(code);
        token = t; login = name; try { secret.Save(t); kept = true; } catch (Problem) { kept = false; }
        try { Directory.CreateDirectory(folder); System.IO.File.WriteAllText(File, JsonSerializer.Serialize(new Dictionary<string, string> { ["login"] = login })); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return Status();
    }
    public State SignOut() { Load(); Forget(); return Status(); }
    void Forget() { token = null; login = ""; secret.Clear(); try { System.IO.File.Delete(File); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } }

    async Task<(JsonElement, int)> Send(string path, string? with, string? body = null)
    {
        using var q = new HttpRequestMessage(body == null ? HttpMethod.Get : HttpMethod.Post, Api + path); q.Headers.Accept.ParseAdd("application/vnd.github+json");
        if (with != null) q.Headers.Authorization = new AuthenticationHeaderValue("Bearer", with); if (body != null) q.Content = new StringContent(body, Encoding.UTF8, "application/json");
        using var r = await http.SendAsync(q); var text = await r.Content.ReadAsStringAsync();
        try { return (JsonSerializer.Deserialize<JsonElement>(text), (int)r.StatusCode); } catch (JsonException) when (!r.IsSuccessStatusCode) { return (default, (int)r.StatusCode); }
    }
    static Problem Wrong(int code) => new(code == 404 ? "Not found" : code is 403 or 429 ? "Limit reached, try later" : $"GitHub answered {code}");
    /// Ends the session when GitHub turns the token down, unless another one was added meanwhile.
    Problem Refused(string used) { if (token == used) Forget(); return new("The GitHub token has expired. Add a new one in Settings"); }

    static JsonElement At(JsonElement e, string k) => e.ValueKind == JsonValueKind.Object && e.TryGetProperty(k, out var v) ? v : default;
    static string? S(JsonElement e, string k) => At(e, k) is { ValueKind: JsonValueKind.String } v ? v.GetString() : null;
    static int? N(JsonElement e, string k) => At(e, k) is { ValueKind: JsonValueKind.Number } v && v.TryGetInt32(out int n) ? n : null;
    static IEnumerable<JsonElement> L(JsonElement e) => e.ValueKind == JsonValueKind.Array ? e.EnumerateArray() : [];

    public const string Query = """
        query {
          review: search(query: "is:open is:pr review-requested:@me archived:false", type: ISSUE, first: 5) { issueCount nodes { ...pr } }
          mine: search(query: "is:open is:pr author:@me archived:false", type: ISSUE, first: 20) { issueCount nodes { ...pr } }
          assigned: search(query: "is:open is:issue assignee:@me archived:false", type: ISSUE, first: 5) { issueCount nodes { ... on Issue { title url number repository { nameWithOwner } } } }
        }
        fragment pr on PullRequest { title url number isDraft repository { nameWithOwner } commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } }
        """;
    public async Task<Box> Inbox()
    {
        Load(); if (token is not { } t) throw new Problem("Connect GitHub in Settings");
        var (j, code) = await Send("/graphql", t, JsonSerializer.Serialize(new { query = Query })); if (code == 401) throw Refused(t); if (code != 200) throw Wrong(code);
        // A token without access to some details still gets the rest, next to a list of errors.
        var data = At(j, "data"); if (At(data, "mine").ValueKind != JsonValueKind.Object) throw new Problem(S(L(At(j, "errors")).FirstOrDefault(), "message") ?? "GitHub did not answer the question");
        Part Read(string k) => new(N(At(data, k), "issueCount") ?? 0, L(At(At(data, k), "nodes")).Select(n => S(n, "title") is { } title && S(n, "url") is { } url && N(n, "number") is { } number
            ? new Item(title, S(At(n, "repository"), "nameWithOwner") ?? "", number, url, S(At(At(L(At(At(n, "commits"), "nodes")).FirstOrDefault(), "commit"), "statusCheckRollup"), "state"), At(n, "isDraft").ValueKind == JsonValueKind.True) : null).OfType<Item>().ToList());
        int? unread = null; try { var (l, c) = await Send("/notifications?per_page=50", t); if (c == 200) unread = L(l).Count(); } catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException) { }
        return new(Read("review"), Read("mine"), Read("assigned"), unread);
    }
    /// A repository, private ones too when the token may read them. Works without a token for public ones.
    public async Task<Repo> Repository(string name)
    {
        if (!Regex.IsMatch(name, @"\A[A-Za-z0-9_-]+/(?!\.{1,2}\z)[A-Za-z0-9_.-]+\z")) throw new Problem("Write it as owner/repository");
        Load(); var t = token; var (d, code) = await Send("/repos/" + name, t); if (t != null && code == 401) Refused(t);
        // Some organisations turn a token down even for what everyone may see.
        if (t != null && code is 401 or 403 or 404) (d, code) = await Send("/repos/" + name, null);
        if (code != 200) throw Wrong(code); if (S(d, "full_name") is not { } full) throw new JsonException();
        return new(full, N(d, "stargazers_count") ?? 0, N(d, "forks_count") ?? 0, N(d, "open_issues_count") ?? 0, DateTimeOffset.TryParse(S(d, "pushed_at"), System.Globalization.CultureInfo.InvariantCulture, out var p) ? p : null, S(d, "html_url") ?? "https://github.com/" + full);
    }
}
