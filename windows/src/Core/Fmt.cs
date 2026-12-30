using System.Globalization;

namespace Mensola.Core;

/// Dates and numbers, always in the English of the interface, whatever the PC is set to.
public static class Fmt
{
    public static readonly CultureInfo Culture = CultureInfo.GetCultureInfo("en-GB");
    public static string Date(DateTimeOffset d, string pattern) => d.ToString(pattern, Culture);
    public static string Time(DateTimeOffset d) => d.ToString("HH:mm", CultureInfo.InvariantCulture);
    public static string Day(DateOnly d, DateOnly today) => (d.DayNumber - today.DayNumber) switch { 0 => "Today", 1 => "Tomorrow", _ => d.ToString("dddd d MMM", Culture) };
    public static string Clock(int s) => $"{s / 60:00}:{s % 60:00}";
    public static string Number(double n, int digits = 2) => n.ToString("#,0." + new string('#', digits), Culture);
    public static string Significant(double n, int digits = 6)
    {
        if (n == 0 || !double.IsFinite(n)) return "0"; int places = Math.Clamp(digits - 1 - (int)Math.Floor(Math.Log10(Math.Abs(n))), 0, 15);
        return Number(double.Parse(n.ToString("G" + digits, CultureInfo.InvariantCulture), CultureInfo.InvariantCulture), places);
    }
    public static string Short(double n) => Math.Abs(n) >= 1e6 ? (n / 1e6).ToString("0.0", Culture) + "M" : Math.Abs(n) >= 1e4 ? (n / 1e3).ToString("0.0", Culture) + "k" : Number(n);
    /// Sizes as Windows counts them, in steps of 1024.
    public static string Bytes(double n) => n >= 1024d * 1024 * 1024 * 1024 ? (n / 1024 / 1024 / 1024 / 1024).ToString("0.0", Culture) + " TB" : $"{Math.Round(n / 1024 / 1024 / 1024)} GB";
    public static string Spent(double s) { int m = Math.Max(1, (int)Math.Round(s / 60)); return m >= 60 ? $"{m / 60}h {m % 60}m" : $"{m}m"; }
}
