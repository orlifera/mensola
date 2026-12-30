using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Mensola.Core;

public sealed record Count(int? N, string? Error = null);
public sealed record CountQuery(string Table, params (string Column, string Test)[] Filters);

/// Signs in as the person, so row level security decides what they see. The password is never stored.
/// The token is kept together with the address it belongs to, and is never sent to another one.
public sealed class SupabaseClient(string folder, ISecret secret, HttpClient http)
{
    public sealed record Config(string Url, string Key, string Email);
    public sealed record State(string Url = "", string Key = "", string Email = "", bool SignedIn = false, bool Kept = true);
    sealed record Session(string Url, string Token);
    sealed class Answered(int status, string text) : Exception(text) { public int Status => status; }

    readonly object gate = new(); Config? cfg; string? refresh, access; DateTime expires = DateTime.UnixEpoch; bool kept = true, loaded; Task? refreshing;
    readonly Dictionary<string, (DateTime At, int N)> cache = [];
    string File => Path.Combine(folder, "supabase.json");

    void Load()
    {
        lock (gate)
        {
            if (loaded) return; loaded = true;
            try { cfg = JsonSerializer.Deserialize<Config>(System.IO.File.ReadAllText(File)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { }
            try { if (cfg != null && secret.Read() is { } kept && JsonSerializer.Deserialize<Session>(kept) is { Token.Length: > 0 } s && s.Url == cfg.Url && Origin(s.Url) == s.Url) refresh = s.Token; } catch (Exception e) when (e is Problem or JsonException) { }
        }
    }
    public State Status() { Load(); lock (gate) return new(cfg?.Url ?? "", cfg?.Key ?? "", cfg?.Email ?? "", refresh != null, kept); }

    public static string Origin(string text)
    {
        if (!Uri.TryCreate(text.Trim(), UriKind.Absolute, out var u) || u.Host == "") throw new Problem("That project address does not look right");
        return u.Scheme == "https" ? u.GetLeftPart(UriPartial.Authority) : throw new Problem("The project address must start with https://");
    }

    async Task<JsonElement> Post(string path, object body, Config c, string? bearer = null)
    {
        using var q = new HttpRequestMessage(HttpMethod.Post, c.Url + path) { Content = new StringContent(JsonSerializer.Serialize(body), Encoding.UTF8, "application/json") };
        q.Headers.TryAddWithoutValidation("apikey", c.Key); if (bearer != null) q.Headers.Authorization = new AuthenticationHeaderValue("Bearer", bearer);
        using var r = await http.SendAsync(q); JsonElement j = default; try { j = JsonSerializer.Deserialize<JsonElement>(await r.Content.ReadAsStringAsync()); } catch (JsonException) { }
        string? S(string k) => j.ValueKind == JsonValueKind.Object && j.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        return r.IsSuccessStatusCode ? j : throw new Answered((int)r.StatusCode, S("error_code") == "invalid_credentials" ? "Wrong email or password" : S("msg") ?? S("error_description") ?? S("message") ?? $"Supabase answered {(int)r.StatusCode}");
    }
    void Take(JsonElement j, Config c)
    {
        if (j.ValueKind != JsonValueKind.Object || !j.TryGetProperty("access_token", out var a) || a.GetString() is not { } access1 || !j.TryGetProperty("refresh_token", out var f) || f.GetString() is not { } refresh1) throw new Problem("Supabase did not return a session");
        access = access1; refresh = refresh1; expires = DateTime.UtcNow.AddSeconds(j.TryGetProperty("expires_in", out var s) && s.ValueKind == JsonValueKind.Number ? s.GetDouble() : 3600);
        try { secret.Save(JsonSerializer.Serialize(new Session(c.Url, refresh1))); kept = true; } catch (Problem) { NotKept(); }
    }

    public async Task<State> SignIn(string url, string key, string email, string password)
    {
        Load(); key = key.Trim(); email = email.Trim(); if (key == "" || key.Any(char.IsWhiteSpace)) throw new Problem("Paste the publishable key"); if (email == "" || password == "") throw new Problem("Enter your email and password");
        var c = new Config(Origin(url), key, email);
        try { var j = await Post("/auth/v1/token?grant_type=password", new { email, password }, c); lock (gate) { cache.Clear(); Take(j, c); cfg = c; } } catch (Answered e) { throw new Problem(e.Message); }
        try { Directory.CreateDirectory(folder); System.IO.File.WriteAllText(File, JsonSerializer.Serialize(c)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { lock (gate) NotKept(); }
        return Status();
    }
    public async Task<State> SignOut()
    {
        Load(); string? t; Config? c; lock (gate) { t = access; c = cfg; Forget(); }
        if (t != null && c != null) try { await Post("/auth/v1/logout?scope=local", new { }, c, t); } catch (Exception e) when (e is Answered or HttpRequestException or TaskCanceledException) { }
        return Status();
    }
    /// The session goes on until the app ends, and nothing of it stays behind.
    void NotKept() { kept = false; secret.Clear(); }
    void Forget() { access = refresh = null; expires = DateTime.UnixEpoch; cache.Clear(); secret.Clear(); }

    async Task<string> Token()
    {
        Load(); Task job;
        lock (gate)
        {
            if (cfg == null || refresh == null) throw new Problem("Sign in to Supabase in Settings"); if (access != null && DateTime.UtcNow < expires.AddSeconds(-60)) return access;
            // Refresh tokens work once, so everyone waiting shares a single refresh.
            job = refreshing is { IsCompleted: false } r ? r : refreshing = Renew(cfg, refresh);
        }
        await job; lock (gate) return access ?? throw new Problem("Sign in to Supabase in Settings");
    }
    async Task Renew(Config c, string old)
    {
        await Task.Yield(); // not inside the lock of the caller
        try { var j = await Post("/auth/v1/token?grant_type=refresh_token", new { refresh_token = old }, c); lock (gate) if (refresh == old) Take(j, c); } // or signed out or in again meanwhile
        catch (Answered e)
        {
            if (e.Status is not (400 or 401 or 403)) throw new Problem(e.Message);
            lock (gate) if (refresh == old) Forget(); throw new Problem("Signed out. Sign in again in Settings");
        }
    }

    async Task<int> Ask(CountQuery q, CancellationToken stop, bool again = true)
    {
        if (!Regex.IsMatch(q.Table, @"\A[\w-]{1,63}\z")) throw new Problem("That table name does not look right"); if (!q.Filters.All(f => Regex.IsMatch(f.Column, @"\A\w{1,63}\z"))) throw new Problem("Check the column names for " + q.Table);
        var t = await Token(); Config c; lock (gate) c = cfg ?? throw new Problem("Sign in to Supabase in Settings");
        var address = $"{c.Url}/rest/v1/{Uri.EscapeDataString(q.Table)}?select=*" + string.Concat(q.Filters.Select(f => $"&{Uri.EscapeDataString(f.Column)}={Uri.EscapeDataString(f.Test)}"));
        lock (gate) if (cache.TryGetValue(address, out var hit) && DateTime.UtcNow - hit.At < TimeSpan.FromMinutes(1)) return hit.N;
        using var m = new HttpRequestMessage(HttpMethod.Head, address); m.Headers.TryAddWithoutValidation("apikey", c.Key); m.Headers.Authorization = new AuthenticationHeaderValue("Bearer", t); m.Headers.TryAddWithoutValidation("Prefer", "count=exact");
        using var r = await http.SendAsync(m, stop); int code = (int)r.StatusCode;
        if (code == 401 && again) { lock (gate) if (access == t) expires = DateTime.UnixEpoch; return await Ask(q, stop, false); }
        if (code == 404) throw new Problem("No table called " + q.Table);
        if (!r.IsSuccessStatusCode) throw new Problem(code == 400 ? "Check the column names for " + q.Table : code is 401 or 403 ? "No access to " + q.Table : $"Supabase answered {code}");
        // It comes as "0-9/1395", which is not the form .NET expects of this header.
        if (!r.Content.Headers.NonValidated.TryGetValues("Content-Range", out var range) || !int.TryParse(range.ToString().Split('/')[^1], out int n)) throw new Problem("Supabase did not return a count");
        lock (gate) { foreach (var k in cache.Where(x => DateTime.UtcNow - x.Value.At > TimeSpan.FromMinutes(1)).Select(x => x.Key).ToList()) cache.Remove(k); cache[address] = (DateTime.UtcNow, n); }
        return n;
    }
    /// One answer per question, so one bad table does not blank the rest.
    public async Task<List<Count>> Counts(IEnumerable<CountQuery> all, CancellationToken stop = default) => [.. await Task.WhenAll(all.Select(async q => { try { return new Count(await Ask(q, stop)); } catch (Exception e) { return new Count(null, Problem.Say(e)); } }))];
}
