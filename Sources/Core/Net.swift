import Foundation

/// The network calls behind the public widgets. Each one runs only while its widget is on the bar.
enum Net {
    static var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 12; c.httpAdditionalHeaders = ["User-Agent": "Mensola"]; return URLSession(configuration: c)
    }()
    static func data(_ address: String) async throws -> Data {
        guard let u = URL(string: address), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host != nil else { throw Problem("Only web addresses work here") }
        let (d, r) = try await session.data(from: u), code = (r as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw Problem(code == 404 ? "Not found" : code == 403 || code == 429 ? "Limit reached, try later" : "The site answered \(code)") }
        return d
    }
    private static func json<T: Decodable>(_ address: String, _: T.Type = T.self) async throws -> T { try JSONDecoder().decode(T.self, from: try await data(address)) }

    struct City: Hashable { var name: String, area: String, lat: Double, lon: Double }
    static func cities(_ q: String) async throws -> [City] {
        struct R: Decodable { struct C: Decodable { var name: String, admin1: String?, country: String?, latitude: Double, longitude: Double }; var results: [C]? }
        let r: R = try await json("https://geocoding-api.open-meteo.com/v1/search?count=5&name=" + q.escaped)
        return (r.results ?? []).map { City(name: $0.name, area: [$0.admin1, $0.country].compactMap { $0 }.joined(separator: ", "), lat: $0.latitude, lon: $0.longitude) }
    }

    struct Forecast { struct Day: Hashable { var date: String, code: Int, hi: Double, lo: Double, rain: Int }; var temp: Double, code: Int, wind: Double, isDay: Bool, days: [Day] }
    static func weather(lat: Double, lon: Double) async throws -> Forecast {
        struct R: Decodable {
            struct C: Decodable { var temperature_2m: Double, weather_code: Int, wind_speed_10m: Double, is_day: Int }
            struct D: Decodable { var time: [String], weather_code: [Int], temperature_2m_max: [Double], temperature_2m_min: [Double], precipitation_probability_max: [Int?] }
            var current: C, daily: D
        }
        let r: R = try await json("https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,wind_speed_10m,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=5")
        let d = r.daily, n = [d.time.count, d.weather_code.count, d.temperature_2m_max.count, d.temperature_2m_min.count, d.precipitation_probability_max.count].min()!
        return Forecast(temp: r.current.temperature_2m, code: r.current.weather_code, wind: r.current.wind_speed_10m, isDay: r.current.is_day == 1,
                        days: (0..<n).map { .init(date: d.time[$0], code: d.weather_code[$0], hi: d.temperature_2m_max[$0], lo: d.temperature_2m_min[$0], rain: d.precipitation_probability_max[$0] ?? 0) })
    }

    static func rates() async throws -> [String: Double] {
        struct R: Decodable { var rates: [String: Double] }
        let r: R = try await json("https://api.frankfurter.dev/v1/latest?base=EUR"); return r.rates.merging(["EUR": 1]) { $1 }
    }

    struct Repo: Decodable { var full_name: String, stargazers_count: Int, forks_count: Int, open_issues_count: Int, pushed_at: String, html_url: String }
    static func github(_ repo: String) async throws -> Repo {
        guard repo.range(of: #"^[\w.-]+/[\w.-]+$"#, options: .regularExpression) != nil else { throw Problem("Write it as owner/repository") }
        return try await json("https://api.github.com/repos/\(repo)")
    }
    static func number(_ url: String, path: String) async throws -> Double { try (try await json(url, JSON.self)).pick(path) }
    static func events(_ url: String) async throws -> [CalendarEvent] {
        let d = try await data(url.replacingOccurrences(of: "^webcal:", with: "https:", options: .regularExpression))
        let text = String(decoding: d, as: UTF8.self)
        guard text.contains("BEGIN:VCALENDAR") else { throw Problem("That address is not a calendar") }
        return ICS.upcoming(text)
    }
}
extension String {
    /// Strict percent-encoding, safe inside a query value.
    var escaped: String { addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? "" }
}
