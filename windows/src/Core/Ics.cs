using System.Text;

namespace Mensola.Core;

public sealed record CalendarEvent(string Title, DateTimeOffset Start, DateTimeOffset End, bool AllDay);

/// Reads iCalendar text and lists what is coming up, with repeating events expanded.
/// The text comes from the network, so every number in it is limited before it is used.
public static class Ics
{
    const double Longest = 3660 * 86400.0; const int MostEvents = 20000, LongestRule = 1000;
    /// Steps left for the repeating events of one calendar together. When they run out, the rest of them is left out.
    sealed class Work { public long Left = 5_000_000; }
    readonly record struct Moment(DateTime Local, TimeZoneInfo Zone, bool AllDay) { public DateTime Utc => ToUtc(Local, Zone); }
    sealed class Raw
    {
        public string Uid = "", Title = "Untitled"; public Moment? Start, End, Replaces; public double? Seconds; public string? Rule; public bool Cancelled;
        public HashSet<DateTime> Skip = []; public List<DateTime> Extra = [];
        public double Length => End is { } e && Start is { } s ? Math.Clamp((e.Utc - s.Utc).TotalSeconds, 0, Longest) : Math.Min(Longest, Seconds ?? (Start?.AllDay == true ? 86400 : 0));
    }

    static DateTime ToUtc(DateTime t, TimeZoneInfo z)
    {
        t = DateTime.SpecifyKind(t, DateTimeKind.Unspecified); if (z.IsInvalidTime(t)) t = t.AddHours(1);
        return DateTime.SpecifyKind(t - (z.IsAmbiguousTime(t) ? z.GetAmbiguousTimeOffsets(t).Max() : z.GetUtcOffset(t)), DateTimeKind.Utc);
    }

    public static List<CalendarEvent> Upcoming(string text, DateTimeOffset now, int days = 14, int limit = 40, TimeZoneInfo? here = null)
    {
        here ??= TimeZoneInfo.Local; DateTime from = now.UtcDateTime, to = from.AddDays(days); var raws = Parse(text, here); var o = new List<CalendarEvent>();
        var work = new Work();
        var moved = raws.Where(r => r.Replaces != null).GroupBy(r => r.Uid).ToDictionary(g => g.Key, g => g.Select(r => r.Replaces!.Value.Utc).ToHashSet());
        foreach (var r in raws)
        {
            if (r.Cancelled || r.Start is not { } s) continue; double length = r.Length; IEnumerable<DateTime> starts = [s.Utc];
            if (r.Replaces == null)
            {
                if (r.Rule != null) starts = Expand(r.Rule, s, from.AddSeconds(-length), to, here, work) ?? [s.Utc];
                starts = starts.Concat(r.Extra).Distinct().Where(d => !r.Skip.Contains(d) && !(moved.TryGetValue(r.Uid, out var m) && m.Contains(d))).Order().ToList();
            }
            foreach (var d in starts)
            {
                // An all-day event keeps its length in days when the clocks change.
                var e = s.AllDay ? ToUtc(TimeZoneInfo.ConvertTimeFromUtc(d, s.Zone).AddDays(Math.Max(1, Math.Round(length / 86400))), s.Zone) : d.AddSeconds(length);
                if ((s.AllDay ? e > from : e >= from) && d < to) o.Add(new(r.Title, TimeZoneInfo.ConvertTime(new DateTimeOffset(d), here), TimeZoneInfo.ConvertTime(new DateTimeOffset(e), here), s.AllDay));
            }
        }
        return o.OrderBy(e => e.Start).ThenBy(e => e.Title, StringComparer.Ordinal).Take(limit).ToList();
    }

    // Reading

    static List<Raw> Parse(string text, TimeZoneInfo here)
    {
        var all = new List<Raw>(); Raw? cur = null; int nested = 0; var zones = new Dictionary<string, TimeZoneInfo?>();
        Moment? Date(string v, string? tzid, TimeZoneInfo here) => Ics.Date(v, tzid, here, zones);
        foreach (var l in text.Replace("\r\n", "\n").Replace("\n ", "").Replace("\n\t", "").Split('\n', StringSplitOptions.RemoveEmptyEntries))
        {
            var (name, zone, value) = Line(l); if (name == "") continue;
            bool isEvent = value.Equals("VEVENT", StringComparison.OrdinalIgnoreCase);
            if (name == "BEGIN") { if (cur != null) nested++; else if (isEvent) cur = new(); continue; }
            if (name == "END") { if (nested > 0) nested--; else if (cur != null && isEvent) { all.Add(cur); cur = null; if (all.Count == MostEvents) break; } continue; }
            if (nested > 0 || cur == null) continue; // alarms inside an event have their own fields
            switch (name)
            {
                case "UID": cur.Uid = value; break;
                case "SUMMARY": if (Unescape(value) is { Length: > 0 } t) cur.Title = t; break;
                case "STATUS": cur.Cancelled = value.Equals("CANCELLED", StringComparison.OrdinalIgnoreCase); break;
                case "RRULE": cur.Rule = value; break;
                case "DURATION": cur.Seconds = Duration(value); break;
                case "DTSTART": cur.Start = Date(value, zone, here) ?? cur.Start; break;
                case "DTEND": cur.End = Date(value, zone, here); break;
                case "RECURRENCE-ID": cur.Replaces = Date(value, zone, here); break;
                case "EXDATE": foreach (var v in value.Split(',')) if (Date(v, zone, here) is { } d) cur.Skip.Add(d.Utc); break;
                case "RDATE": foreach (var v in value.Split(',')) if (Date(v.Split('/')[0], zone, here) is { } d) cur.Extra.Add(d.Utc); break;
            }
        }
        return all;
    }
    static (string Name, string? Zone, string Value) Line(string s)
    {
        bool quoted = false; var parts = new List<StringBuilder> { new() }; int i = 0;
        for (; i < s.Length; i++)
        {
            char c = s[i]; if (c == '"') quoted = !quoted; else if (c == ':' && !quoted) break; else if (c == ';' && !quoted) parts.Add(new()); else parts[^1].Append(c);
        }
        if (i == s.Length) return ("", null, "");
        var zone = parts.Skip(1).Select(p => p.ToString()).FirstOrDefault(p => p.StartsWith("TZID=", StringComparison.OrdinalIgnoreCase));
        return (parts[0].ToString().ToUpperInvariant(), zone?[5..], s[(i + 1)..].Trim());
    }
    static string Unescape(string s)
    {
        var o = new StringBuilder(); bool slash = false;
        foreach (char c in s) if (slash) { o.Append(c is 'n' or 'N' ? ' ' : c); slash = false; } else if (c == '\\') slash = true; else o.Append(c);
        return o.ToString().Trim();
    }
    static double Duration(string s)
    {
        double total = 0; var n = "";
        foreach (char c in s) if (char.IsAsciiDigit(c)) { if (n.Length < 9) n += c; } else { total += (n == "" ? 0 : double.Parse(n)) * c switch { 'W' => 604800, 'D' => 86400, 'H' => 3600, 'M' => 60, 'S' => 1, _ => 0 }; n = ""; }
        return Math.Min(total, Longest);
    }
    static Moment? Date(string v, string? tzid, TimeZoneInfo here, Dictionary<string, TimeZoneInfo?> zones)
    {
        TimeZoneInfo? Named(string? id) { if (id == null) return null; if (!zones.TryGetValue(id, out var z)) zones[id] = z = Zone(id); return z; } // looking for one that is not there is slow
        var d = v.Take(100).Where(char.IsAsciiDigit).Select(c => c - '0').ToArray(); if (d.Length < 8) return null;
        int N(int from, int n) => d.Skip(from).Take(n).Aggregate(0, (a, x) => a * 10 + x);
        bool allDay = d.Length < 14; int y = Math.Clamp(N(0, 4), 100, 9000), m = N(4, 2), day = N(6, 2); if (m is < 1 or > 12 || day < 1 || day > DateTime.DaysInMonth(y, m)) return null;
        var t = new DateTime(y, m, day); if (allDay) return new(t, here, true);
        int h = N(8, 2), min = N(10, 2), s = N(12, 2); if (h > 23 || min > 59 || s > 60) return null;
        return new(t.AddHours(h).AddMinutes(min).AddSeconds(s), v.TrimEnd().EndsWith('Z') ? TimeZoneInfo.Utc : Named(tzid) ?? here, false);
    }
    /// .NET knows both Europe/Rome and the names Outlook writes, such as W. Europe Standard Time.
    static TimeZoneInfo? Zone(string? id)
    {
        if (string.IsNullOrWhiteSpace(id)) return null; if (TimeZoneInfo.TryFindSystemTimeZoneById(id, out var z)) return z;
        var last = string.Join('/', id.Split('/', StringSplitOptions.RemoveEmptyEntries).TakeLast(2)); return last != "" && TimeZoneInfo.TryFindSystemTimeZoneById(last, out z) ? z : null;
    }

    // Repeating events

    static readonly string[] names = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];

    /// Null when the rule uses something we do not support; the caller then shows the first date only.
    static List<DateTime>? Expand(string rule, Moment start, DateTime from, DateTime to, TimeZoneInfo here, Work work)
    {
        if (rule.Length > LongestRule) return null; var r = new Dictionary<string, string>(); foreach (var p in rule.ToUpperInvariant().Split(';')) if (p.Split('=', 2) is [var k, var v] && v != "") r[k] = v;
        var freq = r.GetValueOrDefault("FREQ"); if (freq is not ("DAILY" or "WEEKLY" or "MONTHLY" or "YEARLY")) return null;
        int first = Array.IndexOf(names, r.GetValueOrDefault("WKST", "MO")); if (first < 0) first = 1;
        int step = Math.Clamp(int.TryParse(r.GetValueOrDefault("INTERVAL"), out int sn) ? sn : 1, 1, 1000); int? count = int.TryParse(r.GetValueOrDefault("COUNT"), out int cn) ? cn : null;
        var until = to;
        if (r.TryGetValue("UNTIL", out var u) && Date(u, null, start.Zone, []) is { } last) { var end = last.AllDay ? ToUtc(last.Local.AddDays(1), start.Zone).AddSeconds(-1) : last.Utc; if (end < until) until = end; }
        var untilLocal = TimeZoneInfo.ConvertTimeFromUtc(until, start.Zone);

        List<int> Ints(string k) => r.GetValueOrDefault(k, "").Split(',').Select(x => long.TryParse(x, out long n) && Math.Abs(Math.Clamp(n, -1000, 1000)) <= 366 ? (int?)n : null).OfType<int>().Distinct().Take(100).ToList();
        List<int> months = Ints("BYMONTH").Where(m => m is >= 1 and <= 12).Order().ToList(), monthDays = Ints("BYMONTHDAY"), positions = Ints("BYSETPOS");
        var weekdays = r.GetValueOrDefault("BYDAY", "").Split(',').Where(p => p.Length >= 2).Select(p => (Nth: int.TryParse(p[..^2], out int n) ? Math.Clamp(n, -60, 60) : 0, Day: Array.IndexOf(names, p[^2..]))).Where(x => x.Day >= 0).Distinct().Take(100).ToList();
        var s = start.Local; var time = s.TimeOfDay;

        bool DayOfMonth(DateTime d) => monthDays.Count == 0 || monthDays.Any(m => m == d.Day || m < 0 && DateTime.DaysInMonth(d.Year, d.Month) + m + 1 == d.Day);
        bool InMonths(DateTime d) => months.Count == 0 || months.Contains(d.Month);
        // days: a whole month or year, so "the last Friday" can be counted.
        List<DateTime> Matching(List<DateTime> days) => days.Where((d, i) => DayOfMonth(d) && (weekdays.Count == 0 || weekdays.Any(w => w.Day == (int)d.DayOfWeek && (w.Nth == 0 || w.Nth == i / 7 + 1 || w.Nth == -((days.Count - 1 - i) / 7 + 1))))).ToList();
        List<DateTime> MonthOf(int y, int m) => Enumerable.Range(0, DateTime.DaysInMonth(y, m)).Select(i => new DateTime(y, m, 1).AddDays(i)).ToList();

        (DateTime Base, List<DateTime> Days) Period(int n)
        {
            switch (freq)
            {
                case "DAILY": var d = s.Date.AddDays((double)n * step); return (d, InMonths(d) && DayOfMonth(d) && (weekdays.Count == 0 || weekdays.Any(w => w.Day == (int)d.DayOfWeek)) ? [d] : []);
                case "WEEKLY":
                    var w0 = s.Date.AddDays(-(((int)s.DayOfWeek - first + 7) % 7)).AddDays((double)n * step * 7);
                    return (w0, Enumerable.Range(0, 7).Select(i => w0.AddDays(i)).Where(x => InMonths(x) && (weekdays.Count == 0 ? x.DayOfWeek == s.DayOfWeek : weekdays.Any(w => w.Day == (int)x.DayOfWeek))).ToList());
                case "MONTHLY":
                    var m = new DateTime(s.Year, s.Month, 1).AddMonths(n * step); if (!InMonths(m)) return (m, []); var all = MonthOf(m.Year, m.Month);
                    return (m, weekdays.Count == 0 && monthDays.Count == 0 ? all.Where(x => x.Day == s.Day).ToList() : Matching(all));
                default:
                    var y = new DateTime(s.Year + n * step, 1, 1);
                    if (weekdays.Count == 0 && monthDays.Count == 0) return (y, (months.Count == 0 ? [s.Month] : months).SelectMany(x => MonthOf(y.Year, x).Where(d => d.Day == s.Day)).ToList());
                    return (y, months.Count == 0 ? Matching(Enumerable.Range(1, 12).SelectMany(x => MonthOf(y.Year, x)).ToList()) : months.SelectMany(x => Matching(MonthOf(y.Year, x))).ToList());
            }
        }
        // Without a COUNT nothing before the wanted days matters, so it starts just before them.
        int n0 = 0; var near = TimeZoneInfo.ConvertTimeFromUtc(from, start.Zone);
        if (count == null && near > s) n0 = Math.Max(0, (freq switch { "DAILY" => (int)(near - s).TotalDays, "WEEKLY" => (int)((near - s).TotalDays / 7), "MONTHLY" => (near.Year - s.Year) * 12 + near.Month - s.Month, _ => near.Year - s.Year }) / step - 1);
        int cost = (freq switch { "DAILY" => 1, "WEEKLY" => 7, "MONTHLY" => 31, _ => months.Count == 0 ? 366 : 31 * months.Count }) * (1 + weekdays.Count + monthDays.Count) + positions.Count;
        var o = new List<DateTime>(); int seen = 0;
        for (int n = n0; n < n0 + 20000; n++)
        {
            if ((work.Left -= cost) < 0) break;
            var (b, days) = Period(n); if (b > untilLocal) break;
            if (positions.Count > 0) days = positions.Select(p => p > 0 ? p - 1 : days.Count + p).Where(i => i >= 0 && i < days.Count).Select(i => days[i]).Order().ToList();
            foreach (var d in days)
            {
                var t = d + time; if (t < s) continue;
                seen++; var utc = ToUtc(t, start.Zone); if (utc > until || seen > count) return o;
                if (utc >= from) o.Add(utc);
            }
        }
        return o;
    }
}
