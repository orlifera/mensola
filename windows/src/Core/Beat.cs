namespace Mensola.Core;

/// When something that follows the clock has to be drawn again. It only ever asks what time it is now, so sleep, a
/// clock that is set and a late timer all come right at the next look.
public sealed class Beat
{
    /// Never wait longer than this, so that nothing on show can stay wrong for more than a minute.
    public const int Longest = 60000;
    readonly Dictionary<int, long> seen = [];

    /// The next whole minute for 60, the next whole second for 1. In milliseconds since 1970.
    public static long Next(long now, int seconds) => (long)Math.Floor(now / (seconds * 1000.0)) * seconds * 1000 + seconds * 1000;
    /// Whether another minute (or second) is on the clock than at the last look, also an earlier one.
    public bool Began(int seconds, long now)
    {
        long n = Next(now, seconds); if (seen.TryGetValue(seconds, out var old) && old == n) return false;
        seen[seconds] = n; return true;
    }
    /// How long to wait until the first of these rhythms, or that moment.
    public static int Wait(long now, IEnumerable<int> seconds, long? moment = null) =>
        (int)Math.Clamp(seconds.Select(s => Next(now, s)).Append(moment ?? long.MaxValue).Min() - now, 1, Longest);
}
