using System.Security.Cryptography;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;

namespace Mensola.Core;

/// An error whose text is meant for the person using the app.
public sealed class Problem(string text) : Exception(text)
{
    public static string Say(Exception e) => e switch
    {
        Problem => e.Message, HttpRequestException or TaskCanceledException or IOException => "No connection",
        System.Text.Json.JsonException or InvalidOperationException or FormatException => "The answer was not in the expected form", _ => e.Message,
    };
}

public enum Edge { Bottom, Top, Left, Right }
public enum Align { Start, Center, End }

/// One tile. Its settings stay as raw JSON, so nothing this version does not understand is lost.
[Lenient] public sealed record WidgetItem
{
    public string Id { get; init; } = AppState.Uid();
    [JsonRequired] public string Type { get; init; } = "";
    public string? Size { get; init; }
    public JsonObject Cfg { get; init; } = [];

    public static WidgetItem Of(string type, JsonObject? cfg = null) => new() { Type = type, Cfg = cfg ?? [] };
    [JsonIgnore] public string Look => Size ?? "regular";
    public string Text(string key) => Cfg[key] is JsonValue v && v.TryGetValue(out string? s) ? s : "";
    /// Through its text: a number set as an int doesn't give a double until it has been saved and read again.
    public double? Number(string key) => Cfg[key] is JsonValue v && v.GetValueKind() == System.Text.Json.JsonValueKind.Number && double.TryParse(v.ToJsonString(), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out double n) ? n : null;
    public IEnumerable<JsonNode> Items(string key) => Cfg[key] is JsonArray a ? a.OfType<JsonNode>() : [];
    /// The strings of a list.
    public List<string> Texts(string key) => Items(key).Select(n => n is JsonValue v && v.TryGetValue(out string? s) ? s : null).OfType<string>().ToList();
    public WidgetItem With(string key, JsonNode? value) { var c = (JsonObject)Cfg.DeepClone(); c[key] = value; return this with { Cfg = c }; }
}
[Lenient] public sealed record Profile
{
    public string Id { get; init; } = AppState.Uid();
    public string Name { get; init; } = "Profile";
    public List<WidgetItem> Widgets { get; init; } = [];
}
[Lenient] public sealed record Todo
{
    public string Id { get; init; } = Guid.NewGuid().ToString();
    [JsonRequired] public string Text { get; init; } = "";
    public bool Done { get; init; }
}
/// Lanterna reads Running and EndsAt from state.json: these names, and the whole milliseconds since 1970, have to stay.
[Lenient] public sealed record Focus : IChecked<Focus>
{
    public int Minutes { get; init; } = 25;
    /// Seconds left while it is paused.
    public int Left { get; init; } = 1500;
    public bool Running { get; init; }
    public long EndsAt { get; init; }
    public int Done { get; init; }
    public string Day { get; init; } = "";
    public Focus Checked() { int m = Math.Clamp(Minutes, 1, 600); return this with { Minutes = m, Left = Math.Clamp(Left, 0, m * 60) }; }

    public int Remaining(DateTimeOffset now) => Running ? (int)Math.Clamp((EndsAt - now.ToUnixTimeMilliseconds() + 999) / 1000, 0, int.MaxValue) : Left;
    public Focus Start(DateTimeOffset now) => Running ? this : this with { Running = true, EndsAt = now.ToUnixTimeMilliseconds() + (Left > 0 ? Left : Minutes * 60) * 1000L };
    public Focus Pause(DateTimeOffset now) => Running ? this with { Running = false, Left = Remaining(now) } : this;
    public Focus Reset(int? minutes = null) => this with { Running = false, Minutes = minutes ?? Minutes, Left = (minutes ?? Minutes) * 60 };
    public bool Over(DateTimeOffset now) => Running && now.ToUnixTimeMilliseconds() >= EndsAt;
    public Focus Finish() => Reset() with { Done = Done + 1 };
}
[Lenient] public sealed record Water : IChecked<Water>
{
    public int Goal { get; init; } = 8;
    public int Glasses { get; init; }
    /// Minutes between reminders. 0 is off.
    public int Every { get; init; }
    public string Day { get; init; } = "";
    public long Last { get; init; }
    public Water Checked() => this with { Goal = Math.Clamp(Goal, 1, 100), Glasses = Math.Max(0, Glasses) };
    /// Between 9:00 and 21:00 on the clock of the PC, as long as the goal is not reached.
    public bool ReminderDue(DateTimeOffset now) => Every > 0 && Glasses < Goal && now.Hour is >= 9 and < 21 && now.ToUnixTimeMilliseconds() - Last > Every * 60000L;
}
[Lenient] public sealed record WidgetData
{
    /// Seconds per day and program.
    public Dictionary<string, Dictionary<string, double>> Usage { get; init; } = [];
    public List<Todo> Todos { get; init; } = [];
    public string Note { get; init; } = "";
    public List<string> Files { get; init; } = [];
    public List<string> Colors { get; init; } = [];
    public Focus Focus { get; init; } = new();
    public Water Water { get; init; } = new();
}

[Lenient] public sealed record AppState : IChecked<AppState>
{
    /// What the launcher holds on the first start. The app fills it in, because it depends on the PC.
    public static Func<List<Shortcut>> FirstApps = () => [];

    public int Version { get; init; } = 1;
    public string Theme { get; init; } = "system";
    public double Size { get; init; } = 1;
    public Edge Edge { get; init; } = Edge.Bottom;
    public Align Align { get; init; } = Align.Center;
    public string Display { get; init; } = "primary";
    /// Keep other windows clear of the bar.
    public bool Reserve { get; init; } = true;
    public bool Autohide { get; init; }
    public bool FullscreenHide { get; init; } = true;
    public string Active { get; init; } = "";
    public List<Profile> Profiles { get; init; } = [];
    public WidgetData Data { get; init; } = new();

    public AppState Checked()
    {
        var s = this with { Size = Math.Clamp(Size, 0.5, 2), Theme = Theme is "light" or "dark" or "vivid" ? Theme : "system" };
        if (s.Profiles.Count == 0) s = s with { Profiles = First() };
        return s.Profiles.Any(p => p.Id == s.Active) ? s : s with { Active = s.Profiles[0].Id };
    }
    static List<Profile> First()
    {
        var apps = FirstApps();
        return [
            new() { Name = "Everyday", Widgets = [WidgetItem.Of("clock"), WidgetItem.Of("weather"), WidgetItem.Of("launcher", Shortcut.Save(apps)), WidgetItem.Of("topapps"), WidgetItem.Of("todos"), WidgetItem.Of("focus"), WidgetItem.Of("media"), WidgetItem.Of("files"), WidgetItem.Of("system")] },
            new() { Name = "Work", Widgets = [WidgetItem.Of("clock", new() { ["zones"] = new JsonArray("America/New_York") }), WidgetItem.Of("calendar"), WidgetItem.Of("launcher", Shortcut.Save(apps.Take(1))), WidgetItem.Of("supabase"), WidgetItem.Of("ghinbox"), WidgetItem.Of("clipboard"), WidgetItem.Of("calc"), WidgetItem.Of("controls")] }];
    }
    public static string Uid() => Convert.ToHexString(RandomNumberGenerator.GetBytes(5)).ToLowerInvariant();

    [JsonIgnore] public Profile Profile => Profiles.FirstOrDefault(p => p.Id == Active) ?? Profiles[0];
    /// Also finds widgets of a profile that is not on the bar.
    public WidgetItem? Widget(string id) => Profiles.SelectMany(p => p.Widgets).FirstOrDefault(w => w.Id == id);
    public bool Uses(string type) => Profile.Widgets.Any(w => w.Type == type);

    public AppState WithProfile(string id, Func<Profile, Profile> change) => this with { Profiles = Profiles.Select(p => p.Id == id ? change(p) : p).ToList() };
    AppState WithWidgets(Func<List<WidgetItem>, List<WidgetItem>> change) => WithProfile(Profile.Id, p => p with { Widgets = change(p.Widgets.ToList()) });
    public AppState Edit(string id, Func<WidgetItem, WidgetItem> change) => this with { Profiles = Profiles.Select(p => p with { Widgets = p.Widgets.Select(w => w.Id == id ? change(w) : w).ToList() }).ToList() };
    public AppState Set(string id, string key, JsonNode? value) => Edit(id, w => w.With(key, value));
    public AppState Add(string type) => WithWidgets(l => [.. l, WidgetItem.Of(type)]);
    public AppState Remove(string id) => WithWidgets(l => l.Where(w => w.Id != id).ToList());
    /// Puts a tile next to another one. Works by id, so tiles this version cannot draw never shift the result.
    public AppState Arrange(string id, string beside, bool after) => id == beside ? this : WithWidgets(l =>
    {
        int i = l.FindIndex(w => w.Id == id), j = l.FindIndex(w => w.Id == beside); if (i < 0 || j < 0) return l;
        var x = l[i]; l.RemoveAt(i); j = l.FindIndex(w => w.Id == beside); l.Insert(after ? j + 1 : j, x); return l;
    });
    public AppState AddProfile(string name) { var p = new Profile { Name = name }; return this with { Profiles = [.. Profiles, p], Active = p.Id }; }
    /// The last profile stays.
    public AppState DeleteProfile(string id)
    {
        if (Profiles.Count < 2) return this; var l = Profiles.Where(p => p.Id != id).ToList();
        return this with { Profiles = l, Active = l.Any(p => p.Id == Active) ? Active : l[0].Id };
    }
    public AppState With(Func<WidgetData, WidgetData> change) => this with { Data = change(Data) };
}

/// Something the launcher opens. Kind is "path", "app" for an app of the Start menu, or "url".
public sealed record Shortcut(string Kind, string Target, string Name, string? Icon = null)
{
    public static List<Shortcut> Read(WidgetItem w) => w.Items("items").OfType<JsonObject>().Select(o =>
    {
        string? S(string k) => o[k] is JsonValue v && v.TryGetValue(out string? s) ? s : null;
        // The picture is a file in the icons folder of the app, never a path to somewhere else.
        return S("target") is { Length: > 0 } t ? new Shortcut(S("kind") ?? "path", t, S("name") ?? t, S("icon") is { } i ? i.Split('/', '\\')[^1] : null) : null;
    }).OfType<Shortcut>().ToList();
    public static JsonArray List(IEnumerable<Shortcut> all) => new(all.Select(s =>
    {
        var o = new JsonObject { ["kind"] = s.Kind, ["target"] = s.Target, ["name"] = s.Name }; if (s.Icon != null) o["icon"] = s.Icon; return (JsonNode)o;
    }).ToArray());
    public static JsonObject Save(IEnumerable<Shortcut> all) => new() { ["items"] = List(all) };
    /// A web link from what was typed, or nothing.
    public static Shortcut? Link(string text)
    {
        var t = text.Trim(); if (t.Length == 0 || !Uri.TryCreate(t.Contains("://") ? t : "https://" + t, UriKind.Absolute, out var u) || u.Scheme is not ("http" or "https") || !u.Host.Contains('.') && u.Host != "localhost") return null;
        return new("url", u.AbsoluteUri, u.Host.StartsWith("www.") ? u.Host[4..] : u.Host);
    }
}

/// Day keys look like 2026-1-5, without padding.
public static class Day
{
    public static string Key(DateTimeOffset now) => $"{now.Year}-{now.Month}-{now.Day}";
    public static DateOnly? Date(string key)
    {
        var p = key.Split('-'); if (p.Length != 3 || !int.TryParse(p[0], out int y) || !int.TryParse(p[1], out int m) || !int.TryParse(p[2], out int d)) return null;
        return y is >= 1 and <= 9999 && m is >= 1 and <= 12 && d >= 1 && d <= DateTime.DaysInMonth(y, m) ? new DateOnly(y, m, d) : null;
    }
    public static int Between(DateOnly a, DateOnly b) => b.DayNumber - a.DayNumber;
}

public static class Usage
{
    /// Adds what was counted to today, and drops days older than a week.
    public static Dictionary<string, Dictionary<string, double>> Add(Dictionary<string, Dictionary<string, double>> usage, string day, IReadOnlyDictionary<string, double> pending, int keep = 7)
    {
        if (Day.Date(day) is not { } today) return usage;
        var o = usage.Where(x => Day.Date(x.Key) is { } d && Day.Between(d, today) is var n && n >= 0 && n < keep).ToDictionary(x => x.Key, x => new Dictionary<string, double>(x.Value));
        if (!o.TryGetValue(day, out var t)) o[day] = t = [];
        foreach (var (k, v) in pending) t[k] = t.GetValueOrDefault(k) + v;
        return o;
    }
    public static List<(string Path, double Seconds)> Ranked(Dictionary<string, Dictionary<string, double>> usage) =>
        usage.Values.SelectMany(d => d).GroupBy(x => x.Key).Select(g => (g.Key, g.Sum(x => x.Value))).OrderByDescending(x => x.Item2).ThenBy(x => x.Key, StringComparer.Ordinal).ToList();
}
