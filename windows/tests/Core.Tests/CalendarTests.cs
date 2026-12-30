using Mensola.Core;
using Xunit;

public class CalendarTests
{
    static readonly TimeZoneInfo utc = TimeZoneInfo.Utc, rome = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
    static string File(params string[][] events) => string.Join("\r\n", (string[])["BEGIN:VCALENDAR", "VERSION:2.0", .. events.SelectMany(e => (string[])["BEGIN:VEVENT", .. e, "END:VEVENT"]), "END:VCALENDAR"]);
    static DateTimeOffset At(string s) => DateTimeOffset.Parse(s, System.Globalization.CultureInfo.InvariantCulture);
    static List<CalendarEvent> Read(string t, string from, int days = 14, TimeZoneInfo? here = null) => Ics.Upcoming(t, At(from), days, 40, here ?? utc);

    [Fact] public void Events()
    {
        var e = Read(File(["UID:1", "DTSTART:20260105T090000Z", "DTEND:20260105T093000Z", "RRULE:FREQ=WEEKLY", "SUMMARY:Standup"], ["UID:2", "DTSTART:20260107T120000Z", "DTEND:20260107T130000Z", "SUMMARY:Lunch"], ["UID:3", "DTSTART:20250107T120000Z", "DTEND:20250107T130000Z", "SUMMARY:Old"]), "2026-01-05T00:00:00Z");
        Assert.Equal(["Standup", "Lunch", "Standup"], e.Select(x => x.Title)); Assert.Equal(At("2026-01-12T09:00:00Z"), e[2].Start); Assert.Equal(TimeSpan.FromMinutes(30), e[0].End - e[0].Start);
        Assert.Equal(10, Read(File(["DTSTART:20260105T090000Z"]), "2026-01-05T00:00:00Z", here: rome)[0].Start.Hour); // on the clock of the PC
    }
    [Fact] public void Exceptions()
    {
        var e = Read(File(["UID:1", "DTSTART;TZID=Europe/Rome:20260105T090000", "DURATION:PT1H", "RRULE:FREQ=DAILY;COUNT=5", "EXDATE;TZID=Europe/Rome:20260106T090000", "SUMMARY:Call\\, long", " er name", "BEGIN:VALARM", "SUMMARY:Alarm", "DURATION:PT5M", "END:VALARM"],
            ["UID:1", "RECURRENCE-ID;TZID=Europe/Rome:20260107T090000", "DTSTART;TZID=Europe/Rome:20260107T150000", "DTEND;TZID=Europe/Rome:20260107T160000", "SUMMARY:Moved"], ["UID:1", "RECURRENCE-ID;TZID=Europe/Rome:20260108T090000", "DTSTART;TZID=Europe/Rome:20260108T090000", "STATUS:CANCELLED"]), "2026-01-05T00:00:00Z");
        Assert.Equal(["Call, longer name", "Moved", "Call, longer name"], e.Select(x => x.Title)); Assert.Equal([At("2026-01-05T08:00:00Z"), At("2026-01-07T14:00:00Z"), At("2026-01-09T08:00:00Z")], e.Select(x => x.Start)); Assert.Equal(TimeSpan.FromHours(1), e[0].End - e[0].Start);
    }
    static string[] Starts(string rule, string start, string from, int days) => Read(File(["UID:1", "DTSTART;TZID=Europe/Rome:" + start, "DURATION:PT1H", "RRULE:" + rule]), from, days).Select(e => e.Start.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm")).ToArray();
    [Fact] public void Rules()
    {
        Assert.Equal(["2026-03-27T09:00", "2026-04-24T08:00"], Starts("FREQ=MONTHLY;BYDAY=-1FR", "20250131T100000", "2026-03-01T00:00:00Z", 60)); // local time holds across the clock change
        Assert.Equal(["2026-03-31T08:00"], Starts("FREQ=MONTHLY", "20260131T100000", "2026-02-01T00:00:00Z", 60)); // months without a 31st are skipped
        Assert.Equal(["2026-01-06T09:00", "2026-01-08T09:00", "2026-01-20T09:00"], Starts("FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH;UNTIL=20260120T230000Z", "20260106T100000", "2026-01-01T00:00:00Z", 40));
        Assert.Equal(["2026-06-15T08:00"], Starts("FREQ=YEARLY", "20100615T100000", "2026-06-10T00:00:00Z", 14)); Assert.Equal(["2026-02-27T09:00"], Starts("FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1", "20260130T100000", "2026-02-01T00:00:00Z", 30));
        Assert.Equal(["2026-03-28T01:30", "2026-03-29T01:30", "2026-03-30T00:30"], Starts("FREQ=DAILY", "20260301T023000", "2026-03-28T00:00:00Z", 3)); // 2:30 does not exist on the 29th
    }
    /// A broken or hostile feed must never take the app down.
    [Fact] public void Nonsense()
    {
        const string big = "9223372036854775807", from = "2026-01-05T00:00:00Z";
        foreach (var f in new[] { "DAILY", "WEEKLY", "MONTHLY", "YEARLY" })
            foreach (var p in new[] { $"INTERVAL={big}", "INTERVAL=1000", "INTERVAL=-5", $"BYMONTH={big},0,99", $"BYMONTHDAY=-{big},{big}", $"BYDAY={big}MO,-{big}TU,XX", $"BYDAY=MO;BYSETPOS={big},-{big},0", "COUNT=-1", "UNTIL=99999999T999999Z", "UNTIL=00000101", "BYMONTH=;BYDAY=" })
                foreach (var start in new[] { "DTSTART:20260105T090000Z", "DTSTART;VALUE=DATE:20260105", "DTSTART:00010101T000000Z", "DTSTART:99991231T235959Z" }) Read(File(["UID:1", start, $"RRULE:FREQ={f};{p}"]), from, here: rome);
        foreach (var l in new[] { "RDATE:/,/", "RDATE:", "EXDATE:,", $"DURATION:P{big}{big}W", "DURATION:" + new string('9', 400) + "P1D", "DTEND:99991231T235959Z", "DTEND:00000000T000000Z", "SUMMARY", ":", ";=:", "DTSTART:99999999" })
            foreach (var start in new[] { "DTSTART:20260105T090000Z", "DTSTART;VALUE=DATE:20260105", "DTSTART:99991231T235959Z", "DTSTART:00010101T000000Z" }) Read(File(["UID:1", start, l]), from, here: rome);
        Assert.Empty(Read("BEGIN:VEVENT\nEND:VEVENT\nEND:VEVENT\nBEGIN:", from));
    }
    /// A calendar made to be slow: thousands of rules that repeat for ever, with long lists, from long ago.
    [Fact] public void ACalendarMadeToBeSlow()
    {
        const string from = "2026-01-05T00:00:00Z"; var numbers = string.Join(",", Enumerable.Range(0, 180).Select(i => i % 31 + 1)); var days = string.Join(",", Enumerable.Range(0, 200).Select(i => $"{i % 5 + 1}MO"));
        string[] Slow(int i, string rule) => [$"UID:{i}", "DTSTART:19000101T000000Z", "RRULE:" + rule, $"SUMMARY:Slow {i}"];
        var watch = System.Diagnostics.Stopwatch.StartNew();
        foreach (var rule in new[] { $"FREQ=YEARLY;BYMONTHDAY={numbers}", $"FREQ=YEARLY;BYDAY={days}", "FREQ=YEARLY;COUNT=99999;BYMONTHDAY=1,2,3,4,5,6,7,8,9", "FREQ=DAILY;COUNT=2000000000", "FREQ=DAILY;BYMONTH=2;BYMONTHDAY=30", $"FREQ=MONTHLY;BYSETPOS={numbers}", "FREQ=DAILY;BYDAY=" + string.Join(",", Enumerable.Repeat("MO", 100000)) })
            Assert.InRange(Read(File([["UID:n", "DTSTART:20260106T090000Z", "SUMMARY:Dentist"], .. Enumerable.Range(0, rule.Length > 9999 ? 20 : 5000).Select(i => Slow(i, rule))]), from).Count, 1, 40);
        // One event that is moved thousands of times, by thousands of others, in zones that do not exist.
        Read(File([.. Enumerable.Range(0, 8000).Select(i => (string[])["UID:same", $"RECURRENCE-ID:20260106T{i % 24:00}{i % 60:00}00Z", $"DTSTART;TZID=No/Where{i % 50}:20260106T090000", "DTEND:20350101T000000Z"]), .. Enumerable.Range(0, 8000).Select(i => (string[])["UID:same", "DTSTART:19000101T090000Z", "DTEND:20260101T000000Z", "RRULE:FREQ=DAILY"])]), from);
        Assert.InRange(watch.Elapsed.TotalSeconds, 0, 15);
    }
    [Fact] public void TheLimitsLeaveNormalCalendarsAlone()
    {
        Assert.Equal(["2026-01-05", "2026-01-06"], Days("FREQ=DAILY", 2, "2026-01-05T00:00:00Z", "19000101T090000Z")); // 126 years of days
        Assert.Equal(["2026-01-03", "2026-01-07"], Days("FREQ=DAILY;INTERVAL=4", 7, "2026-01-01T00:00:00Z", "20240712T090000Z").Take(2).ToArray()); Assert.Equal(["2026-01-05"], Days("FREQ=MONTHLY;BYDAY=MO,MO,MO;BYSETPOS=1,1,1", 14)); // a day named three times is one day
        var many = Read(File([.. Enumerable.Range(0, 3000).Select(i => (string[])[$"UID:{i}", "DTSTART:20150105T090000Z", "DURATION:PT1H", $"RRULE:FREQ=WEEKLY;BYDAY=MO,WE{(i == 2999 ? "" : ";UNTIL=20200101T000000Z")}", $"SUMMARY:E{i}"])]), "2026-01-05T00:00:00Z", 7);
        Assert.Equal(["E2999", "E2999"], many.Select(e => e.Title)); // ten years of old events, and the last of them still counts
    }
    static string[] Days(string rule, int n = 60, string from = "2026-01-01T00:00:00Z", string start = "20260101T090000Z") => Read(File(["UID:1", "DTSTART:" + start, "DURATION:PT1H", "RRULE:" + rule]), from, n).Select(e => e.Start.ToString("yyyy-MM-dd")).ToArray();
    [Fact] public void RulesWithMonthsAndDays()
    {
        Assert.Equal(["2026-01-01", "2026-01-31", "2026-02-01", "2026-02-28", "2026-03-01"], Days("FREQ=MONTHLY;BYMONTHDAY=1,-1")); Assert.Equal(["2026-01-15", "2026-01-31", "2026-02-15", "2026-02-28"], Days("FREQ=DAILY;BYMONTHDAY=15,-1"));
        Assert.Equal(["2026-02-02", "2026-02-09", "2026-02-16", "2026-02-23"], Days("FREQ=DAILY;BYMONTH=2;BYDAY=MO")); Assert.Equal(["2026-02-01", "2026-02-08", "2026-02-15", "2026-02-22"], Days("FREQ=WEEKLY;BYMONTH=2;BYDAY=SU"));
        Assert.Equal(["2026-02-01", "2026-03-01"], Days("FREQ=MONTHLY;BYMONTH=2,3")); Assert.Equal(["2026-11-26", "2027-11-25"], Days("FREQ=YEARLY;BYMONTH=11;BYDAY=4TH", 700)); // Thanksgiving
        Assert.Equal(["2026-01-01"], Days("FREQ=HOURLY")); // a rule we do not know shows the first date only
    }
    /// The example from the standard, RFC 5545: the day a week starts on changes the result.
    [Fact] public void WeekStart()
    {
        string[] Week(string s) => Days("FREQ=WEEKLY;INTERVAL=2;COUNT=4;BYDAY=TU,SU" + s, 60, "1997-08-01T00:00:00Z", "19970805T090000Z");
        Assert.Equal(["1997-08-05", "1997-08-10", "1997-08-19", "1997-08-24"], Week(";WKST=MO")); Assert.Equal(["1997-08-05", "1997-08-17", "1997-08-19", "1997-08-31"], Week(";WKST=SU")); Assert.Equal(Week(";WKST=MO"), Week("")); Assert.Equal(Week(";WKST=MO"), Week(";WKST=XX"));
    }
    [Fact] public void TimeZones()
    {
        DateTimeOffset Start(string z, TimeZoneInfo here) => Read(File(["UID:1", $"DTSTART{z}:20260105T090000", "DURATION:PT1H"]), "2026-01-04T00:00:00Z", here: here)[0].Start;
        foreach (var z in new[] { "Europe/Rome", "W. Europe Standard Time", "/freeassociation.sourceforge.net/Europe/Rome", "\"Europe/Rome\"" }) Assert.Equal(At("2026-01-05T08:00:00Z"), Start(";TZID=" + z, utc));
        foreach (var z in new[] { "", ";TZID=Nowhere", ";TZID=/" }) Assert.Equal(At("2026-01-05T08:00:00Z"), Start(z, rome)); // local time
    }
    [Fact] public void AllDay()
    {
        var e = Read(File(["UID:1", "DTSTART;VALUE=DATE:20260329", "DTEND;VALUE=DATE:20260331", "SUMMARY:Holiday"]), "2026-03-29T15:00:00+02:00", here: rome); Assert.Single(e); Assert.True(e[0].AllDay); Assert.Equal(At("2026-03-29T00:00:00+01:00"), e[0].Start);
        Assert.Equal(At("2026-03-31T00:00:00+02:00"), e[0].End); Assert.Empty(Read(File(["DTSTART;VALUE=DATE:20260105"]), "2026-01-06T00:00:00Z")); // over at midnight
    }
}
