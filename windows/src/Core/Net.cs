using System.Globalization;
using System.Text;
using System.Text.Json;

namespace Mensola.Core;

/// The network calls behind the public widgets. Each one runs only while its widget is on the bar.
public static class Net
{
    public static HttpClient Client(HttpMessageHandler? h = null) =>
        new(h ?? new SocketsHttpHandler { UseCookies = false, PooledConnectionLifetime = TimeSpan.FromMinutes(5) }) { Timeout = TimeSpan.FromSeconds(12), MaxResponseContentBufferSize = 20_000_000, DefaultRequestHeaders = { { "User-Agent", "Mensola" } } };
    public static HttpClient Http = Client();

    public static async Task<string> Text(string address)
    {
        if (!Uri.TryCreate(address, UriKind.Absolute, out var u) || u.Scheme is not ("http" or "https") || u.Host == "") throw new Problem("Only web addresses work here");
        using var r = await Http.GetAsync(u); int code = (int)r.StatusCode;
        if (!r.IsSuccessStatusCode) throw new Problem(code == 404 ? "Not found" : code is 403 or 429 ? "Limit reached, try later" : $"The site answered {code}");
        return Encoding.UTF8.GetString(await r.Content.ReadAsByteArrayAsync());
    }
    static async Task<JsonElement> Json(string address) => JsonSerializer.Deserialize<JsonElement>(await Text(address));
    static JsonElement At(this JsonElement e, string key) => e.ValueKind == JsonValueKind.Object && e.TryGetProperty(key, out var v) ? v : throw new JsonException(key);

    public sealed record City(string Name, string Area, double Lat, double Lon);
    public static async Task<List<City>> Cities(string q)
    {
        var j = await Json("https://geocoding-api.open-meteo.com/v1/search?count=5&name=" + Uri.EscapeDataString(q)); if (!j.TryGetProperty("results", out var all)) return [];
        string? S(JsonElement e, string k) => e.TryGetProperty(k, out var v) ? v.GetString() : null;
        return all.EnumerateArray().Select(c => new City(c.At("name").GetString()!, string.Join(", ", new[] { S(c, "admin1"), S(c, "country") }.Where(x => !string.IsNullOrEmpty(x))), c.At("latitude").GetDouble(), c.At("longitude").GetDouble())).ToList();
    }

    public sealed record ForecastDay(string Date, int Code, double Hi, double Lo, int Rain);
    public sealed record Forecast(double Temp, int Code, double Wind, bool IsDay, List<ForecastDay> Days);
    public static async Task<Forecast> Weather(double lat, double lon)
    {
        string N(double v) => v.ToString(CultureInfo.InvariantCulture);
        var j = await Json($"https://api.open-meteo.com/v1/forecast?latitude={N(lat)}&longitude={N(lon)}&current=temperature_2m,weather_code,wind_speed_10m,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=5");
        var c = j.At("current"); var d = j.At("daily"); var l = new[] { "time", "weather_code", "temperature_2m_max", "temperature_2m_min", "precipitation_probability_max" }.Select(k => d.At(k)).ToArray();
        // A day with a missing value is left out.
        var days = Enumerable.Range(0, l.Min(x => x.GetArrayLength())).Select(i => new ForecastDay(l[0][i].GetString()!, l[1][i].GetInt32(), l[2][i].GetDouble(), l[3][i].GetDouble(), l[4][i].ValueKind == JsonValueKind.Number ? (int)l[4][i].GetDouble() : 0)).ToList();
        return new(c.At("temperature_2m").GetDouble(), c.At("weather_code").GetInt32(), c.At("wind_speed_10m").GetDouble(), c.At("is_day").GetInt32() == 1, days);
    }

    /// What one euro is worth in each currency.
    public static async Task<Dictionary<string, double>> Rates()
    {
        var r = (await Json("https://api.frankfurter.dev/v1/latest?base=EUR")).At("rates").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetDouble()); r["EUR"] = 1; return r;
    }
    public static async Task<double> Number(string url, string path) => Pick(await Json(url), path);
    /// The number at a dotted path such as "data[0].visitors". Text that looks like a number counts.
    public static double Pick(JsonElement v, string path)
    {
        var none = new Problem("No number found at that path");
        foreach (var k in path.Split(['.', '[', ']'], StringSplitOptions.RemoveEmptyEntries))
        {
            if (v.ValueKind == JsonValueKind.Array) v = int.TryParse(k, out int i) && i >= 0 && i < v.GetArrayLength() ? v[i] : throw none;
            else v = v.ValueKind == JsonValueKind.Object && v.TryGetProperty(k, out var x) ? x : throw none;
        }
        if (v.ValueKind == JsonValueKind.Number) return v.GetDouble();
        return v.ValueKind == JsonValueKind.String && double.TryParse(v.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var n) && double.IsFinite(n) ? n : throw none;
    }
    public static async Task<List<CalendarEvent>> Events(string url, DateTimeOffset now)
    {
        var t = await Text(url.StartsWith("webcal:", StringComparison.OrdinalIgnoreCase) ? "https:" + url[7..] : url);
        return t.Contains("BEGIN:VCALENDAR") ? await Task.Run(() => Ics.Upcoming(t, now)) : throw new Problem("That address is not a calendar");
    }
}
