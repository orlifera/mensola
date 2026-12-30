namespace Mensola.Core;

/// Cities to pick a time zone by.
public static class Zones
{
    public static readonly string[] All = Read();
    static string[] Read() { using var s = new StreamReader(typeof(Zones).Assembly.GetManifestResourceStream("zones.txt")!); return s.ReadToEnd().Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries); }
    public static string City(string id) => id.Split('/')[^1].Replace('_', ' ');
    public static List<string> Find(string text, IReadOnlyCollection<string> except, int most = 6) => All.Where(z => z.Contains(text.Trim().Replace(' ', '_'), StringComparison.OrdinalIgnoreCase) && !except.Contains(z) && Known(z)).Take(most).ToList();
    /// Windows knows fewer zones than the list has, and which ones differs from PC to PC.
    public static bool Known(string id) => TimeZoneInfo.TryFindSystemTimeZoneById(id, out _);
    public static DateTimeOffset? Time(DateTimeOffset now, string id) => TimeZoneInfo.TryFindSystemTimeZoneById(id, out var z) ? TimeZoneInfo.ConvertTime(now, z) : null;
}
