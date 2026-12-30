using System.IO.Compression;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.RegularExpressions;

namespace Mensola.Core;

/// A widget that is not in the public list. A code line holds its whole definition: names, tables and filters.
/// It counts rows in the person's own Supabase project with their own login, and can do nothing else.
public sealed record PrivateWidget
{
    public sealed record Row([property: JsonRequired] string Label, [property: JsonRequired] string Table, List<List<string>>? Filters = null);
    public sealed record Group([property: JsonRequired] string Title, [property: JsonRequired] List<Row> Rows);
    /// What the tile can show. Row and AlertRow count through all groups from 0.
    public sealed record Headline([property: JsonRequired] string Key, [property: JsonRequired] string Label, [property: JsonRequired] int Row, [property: JsonRequired] string Caption, string? Symbol = null, int? AlertRow = null, string? AlertCaption = null);
    [JsonRequired] public string Type { get; init; } = "";
    [JsonRequired] public string Name { get; init; } = "";
    public string? About { get; init; }
    public string? Symbol { get; init; }
    public int? Tone { get; init; }
    [JsonRequired] public List<Group> Groups { get; init; } = [];
    [JsonRequired] public List<Headline> Headlines { get; init; } = [];

    public const string Prefix = "mensola1.";
    static readonly JsonSerializerOptions json = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };
    [JsonIgnore] public List<Row> Rows => Groups.SelectMany(g => g.Rows).ToList();

    /// Reads a code line. The code comes from outside, so everything is checked and bounded.
    public static PrivateWidget Read(string code)
    {
        var bad = new Problem("That widget code is not valid"); var text = string.Concat(code.Where(c => !char.IsWhiteSpace(c))); if (!text.StartsWith(Prefix, StringComparison.Ordinal) || text.Length > 6000) throw bad;
        var b64 = text[Prefix.Length..].Replace('-', '+').Replace('_', '/'); b64 = b64.PadRight((b64.Length + 3) / 4 * 4, '=');
        try
        {
            using var packed = new DeflateStream(new MemoryStream(Convert.FromBase64String(b64)), CompressionMode.Decompress);
            var raw = new byte[32001]; int n = packed.ReadAtLeast(raw, raw.Length, false); if (n is 0 or > 32000) throw bad;
            return JsonSerializer.Deserialize<PrivateWidget>(raw.AsSpan(0, n), json) is { } w && w.Valid() ? w : throw bad;
        }
        catch (Exception e) when (e is FormatException or InvalidDataException or JsonException or NullReferenceException) { throw bad; }
    }
    bool Valid()
    {
        static bool Short(string? s, int n) => (s ?? "").Length <= n; int n = Rows.Count;
        return Regex.IsMatch(Type, @"\A[a-z0-9-]{1,24}\z") && Name != "" && Short(Name, 40) && Short(About, 120) && Short(Symbol, 60) && (Tone ?? 0) is >= 0 and <= 5
            && Groups.Count is >= 1 and <= 6 && n is >= 1 and <= 24 && Headlines.Count is >= 1 and <= 4 && Headlines.Select(h => h.Key).Distinct().Count() == Headlines.Count
            && Groups.All(g => Short(g.Title, 60)) && Rows.All(r => Short(r.Label, 60) && r.Table.Length <= 63 && (r.Filters ?? []).Count <= 8 && (r.Filters ?? []).All(f => f.Count == 2 && f[0] != null && f[1].Length <= 200))
            && Headlines.All(h => Short(h.Label, 30) && Short(h.Caption, 40) && Short(h.AlertCaption, 30) && h.Row >= 0 && h.Row < n && (h.AlertRow ?? 0) >= 0 && (h.AlertRow ?? 0) < n);
    }
    /// Now, with the offset of the clock on the wall, so that midnight is the one people mean.
    public List<CountQuery> Queries(DateTimeOffset now) => Rows.Select(r => new CountQuery(r.Table, (r.Filters ?? []).Select(f => (f[0], Fill(f[1], now))).ToArray())).ToList();
    /// Replaces {now}, {midnight} and offsets such as {now-7d} or {now+24h} with a time.
    public static string Fill(string test, DateTimeOffset now) => Regex.Replace(test, @"\{(now|midnight)(?:([+-]\d{1,4})([dh]))?\}", m =>
    {
        var t = m.Groups[1].Value == "now" ? now : new DateTimeOffset(now.Date, now.Offset);
        return Iso(m.Groups[2].Success ? t + (m.Groups[3].Value == "h" ? TimeSpan.FromHours(int.Parse(m.Groups[2].Value)) : TimeSpan.FromDays(int.Parse(m.Groups[2].Value))) : t);
    });
    public static string Iso(DateTimeOffset d) => d.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", System.Globalization.CultureInfo.InvariantCulture);
}
