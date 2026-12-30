import Foundation

struct CalendarEvent: Equatable, Hashable { var title: String, start: Date, end: Date, allDay: Bool }

/// Reads iCalendar text and lists what is coming up, with repeating events expanded.
/// The text comes from the network, so every number in it is limited before it is used.
enum ICS {
    private static let longest: TimeInterval = 3660 * 86400, mostEvents = 20_000, longestRule = 1000
    /// Steps left for the repeating events of one calendar together. When they run out, the rest of them is left out.
    private static let work = 1_000_000
    private struct Line { var name: String, params: [String: String], value: String }
    private struct Raw {
        var uid = "", title = "Untitled", start: Date?, end: Date?, duration: TimeInterval?, allDay = false, zone = TimeZone.current
        var rule: String?, skip: Set<Date> = [], extra: [Date] = [], replaces: Date?, cancelled = false
        /// Calendar files come from the network, so lengths are capped before any arithmetic.
        var length: TimeInterval {
            if let e = end, let s = start { return min(ICS.longest, max(0, e.timeIntervalSince(s))) }
            return min(ICS.longest, duration ?? (allDay ? 86400 : 0))
        }
    }

    static func upcoming(_ text: String, from: Date = .now, days: Int = 14, limit: Int = 40) -> [CalendarEvent] {
        let to = from.addingTimeInterval(Double(days) * 86400), raws = parse(text)
        var moved: [String: Set<Date>] = [:]
        for r in raws { if let d = r.replaces { moved[r.uid, default: []].insert(d) } }
        var out: [CalendarEvent] = [], left = work
        for r in raws {
            guard !r.cancelled, let s = r.start else { continue }
            let len = r.length
            var starts = [s]
            if r.replaces == nil {
                if let rule = r.rule { starts = expand(rule, start: s, zone: r.zone, from: from.addingTimeInterval(-len), to: to, left: &left) ?? [s] }
                starts = Set(starts + r.extra).subtracting(r.skip).subtracting(moved[r.uid] ?? []).sorted()
            }
            for d in starts {
                // An all-day event keeps its length in days when the clocks change.
                var cal = Calendar(identifier: .gregorian); cal.timeZone = r.zone
                guard let e = r.allDay ? cal.date(byAdding: .day, value: max(1, Int((len / 86400).rounded())), to: d) : d.addingTimeInterval(len) else { continue }
                if (r.allDay ? e > from : e >= from) && d < to { out.append(CalendarEvent(title: r.title, start: d, end: e, allDay: r.allDay)) }
            }
        }
        return Array(out.sorted { ($0.start, $0.title) < ($1.start, $1.title) }.prefix(limit))
    }

    // MARK: Reading

    private static func parse(_ text: String) -> [Raw] {
        let unfolded = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n ", with: "").replacingOccurrences(of: "\n\t", with: "")
        var out: [Raw] = [], cur: Raw?, nested = 0, zones: [String: TimeZone?] = [:]
        // Looking for a zone that is not there is slow, so each name is looked up once.
        func date(_ v: String, _ params: [String: String]) -> (date: Date, allDay: Bool, zone: TimeZone)? { ICS.date(v, params) { id in if let z = zones[id] { return z }; let z = zone(named: id); zones[id] = .some(z); return z } }
        for l in unfolded.split(separator: "\n") {
            guard let p = line(String(l)) else { continue }
            if p.name == "BEGIN" { if cur != nil { nested += 1 } else if p.value.uppercased() == "VEVENT" { cur = Raw() }; continue }
            if p.name == "END" { if nested > 0 { nested -= 1 } else if let c = cur, p.value.uppercased() == "VEVENT" { out.append(c); cur = nil; if out.count == mostEvents { break } }; continue }
            guard nested == 0, cur != nil else { continue } // alarms inside an event have their own fields
            switch p.name {
            case "UID": cur!.uid = p.value
            case "SUMMARY": let t = unescape(p.value); if !t.isEmpty { cur!.title = t }
            case "STATUS": cur!.cancelled = p.value.uppercased() == "CANCELLED"
            case "RRULE": cur!.rule = p.value
            case "DURATION": cur!.duration = duration(p.value)
            case "DTSTART": if let d = date(p.value, p.params) { cur!.start = d.date; cur!.allDay = d.allDay; cur!.zone = d.zone }
            case "DTEND": cur!.end = date(p.value, p.params)?.date
            case "RECURRENCE-ID": cur!.replaces = date(p.value, p.params)?.date
            case "EXDATE": for v in p.value.split(separator: ",") { if let d = date(String(v), p.params) { cur!.skip.insert(d.date) } }
            case "RDATE": for v in p.value.split(separator: ",") { if let day = v.split(separator: "/").first, let d = date(String(day), p.params) { cur!.extra.append(d.date) } }
            default: break
            }
        }
        return out
    }
    private static func line(_ s: String) -> Line? {
        var quoted = false, parts: [String] = [""], value: String?
        for (i, c) in zip(s.indices, s) {
            if c == "\"" { quoted.toggle() }
            else if c == ":" && !quoted { value = String(s[s.index(after: i)...]); break }
            else if c == ";" && !quoted { parts.append("") }
            else { parts[parts.count - 1].append(c) }
        }
        guard let value else { return nil }
        var params: [String: String] = [:]
        for p in parts.dropFirst() { let kv = p.split(separator: "=", maxSplits: 1).map(String.init); if kv.count == 2 { params[kv[0].uppercased()] = kv[1] } }
        return Line(name: parts[0].uppercased(), params: params, value: value.trimmingCharacters(in: .whitespaces))
    }
    private static func unescape(_ s: String) -> String {
        var out = "", slash = false
        for c in s { if slash { out.append(c == "n" || c == "N" ? " " : c); slash = false } else if c == "\\" { slash = true } else { out.append(c) } }
        return out.trimmingCharacters(in: .whitespaces)
    }
    private static func duration(_ s: String) -> TimeInterval {
        var total = 0.0, n = ""
        for c in s { if c.isASCII, c.isNumber { if n.count < 9 { n.append(c) } } else { total += (Double(n) ?? 0) * (["W": 604800, "D": 86400, "H": 3600, "M": 60, "S": 1][String(c)] ?? 0); n = "" } }
        return total
    }
    private static func date(_ v: String, _ params: [String: String], _ find: (String) -> TimeZone? = zone(named:)) -> (date: Date, allDay: Bool, zone: TimeZone)? {
        let d = v.prefix(100).filter(\.isNumber).compactMap(\.wholeNumberValue); guard d.count >= 8 else { return nil }
        func n(_ r: Range<Int>) -> Int { d[r].reduce(0) { $0 * 10 + $1 } }
        let allDay = d.count < 14, zone = allDay ? .current : v.hasSuffix("Z") ? TimeZone(identifier: "UTC")! : params["TZID"].flatMap(find) ?? .current
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        var c = DateComponents(year: n(0..<4), month: n(4..<6), day: n(6..<8)); if !allDay { c.hour = n(8..<10); c.minute = n(10..<12); c.second = n(12..<14) }
        return cal.date(from: c).map { ($0, allDay, zone) }
    }
    private static func zone(named id: String) -> TimeZone? {
        if let z = TimeZone(identifier: id) { return z }
        // Outlook writes Windows names.
        let windows = ["W. Europe Standard Time": "Europe/Berlin", "Romance Standard Time": "Europe/Paris", "Central Europe Standard Time": "Europe/Budapest", "Central European Standard Time": "Europe/Warsaw", "GMT Standard Time": "Europe/London", "Greenwich Standard Time": "Atlantic/Reykjavik", "E. Europe Standard Time": "Europe/Chisinau", "FLE Standard Time": "Europe/Kiev", "GTB Standard Time": "Europe/Bucharest", "Russian Standard Time": "Europe/Moscow", "Turkey Standard Time": "Europe/Istanbul", "Eastern Standard Time": "America/New_York", "Central Standard Time": "America/Chicago", "Mountain Standard Time": "America/Denver", "Pacific Standard Time": "America/Los_Angeles", "E. South America Standard Time": "America/Sao_Paulo", "India Standard Time": "Asia/Kolkata", "China Standard Time": "Asia/Shanghai", "Tokyo Standard Time": "Asia/Tokyo", "Singapore Standard Time": "Asia/Singapore", "AUS Eastern Standard Time": "Australia/Sydney"]
        return windows[id].flatMap(TimeZone.init(identifier:)) ?? id.split(separator: "/").suffix(2).joined(separator: "/").nilIfEmpty.flatMap(TimeZone.init(identifier:))
    }

    // MARK: Repeating events

    /// Nil when the rule uses something we do not support; the caller then shows the first date only.
    private static func expand(_ rule: String, start: Date, zone: TimeZone, from: Date, to: Date, left: inout Int) -> [Date]? {
        guard rule.utf8.count <= longestRule else { return nil }
        var r: [String: String] = [:]
        for p in rule.uppercased().split(separator: ";") { let kv = p.split(separator: "=", maxSplits: 1).map(String.init); if kv.count == 2 { r[kv[0]] = kv[1] } }
        guard let freq = r["FREQ"], ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"].contains(freq) else { return nil }
        let names = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone; cal.firstWeekday = (names.firstIndex(of: r["WKST"] ?? "MO") ?? 1) + 1
        let step = min(1000, max(1, Int(r["INTERVAL"] ?? "") ?? 1)), count = r["COUNT"].flatMap { Int($0) }
        var until = to
        if let u = r["UNTIL"], let d = date(u, zone == .current ? [:] : ["TZID": zone.identifier]) { until = min(to, d.allDay ? cal.date(byAdding: .day, value: 1, to: d.date)!.addingTimeInterval(-1) : d.date) }
        func ints(_ k: String) -> [Int] { Array(Set((r[k] ?? "").split(separator: ",").compactMap { Int($0) }.filter { abs($0.clamped(to: -1000...1000)) <= 366 })).sorted() }
        let months = ints("BYMONTH").filter { (1...12).contains($0) }, monthDays = ints("BYMONTHDAY"), positions = ints("BYSETPOS")
        let weekdays: [(nth: Int, day: Int)] = Set((r["BYDAY"] ?? "").split(separator: ",")).compactMap { p in names.firstIndex(of: String(p.suffix(2))).map { ((Int(p.dropLast(2)) ?? 0).clamped(to: -60...60), $0 + 1) } }
        let time = cal.dateComponents([.hour, .minute, .second], from: start), first = cal.dateComponents([.year, .month, .day, .weekday], from: start)

        func matches(_ days: [Date], nthWithin: Bool) -> [Date] { // days: a whole month or year
            days.enumerated().filter { i, d in
                let day = cal.component(.day, from: d), len = cal.range(of: .day, in: .month, for: d)!.count
                if !monthDays.isEmpty && !monthDays.contains(where: { $0 == day || $0 < 0 && len + $0 + 1 == day }) { return false }
                guard !weekdays.isEmpty else { return true }
                let wd = cal.component(.weekday, from: d)
                return weekdays.contains { $0.day == wd && ($0.nth == 0 || $0.nth == i / 7 + 1 || $0.nth == -((days.count - 1 - i) / 7 + 1)) }
            }.map(\.element)
        }
        func monthOf(_ d: Date) -> [Date] {
            let a = cal.date(from: cal.dateComponents([.year, .month], from: d))!; return cal.range(of: .day, in: .month, for: a)!.map { cal.date(byAdding: .day, value: $0 - 1, to: a)! }
        }
        func period(_ n: Int) -> (base: Date, days: [Date]) {
            switch freq {
            case "DAILY":
                let d = cal.date(byAdding: .day, value: n * step, to: cal.startOfDay(for: start))!
                let c = cal.dateComponents([.month, .day, .weekday], from: d), len = cal.range(of: .day, in: .month, for: d)!.count
                let ok = (months.isEmpty || months.contains(c.month!)) && (weekdays.isEmpty || weekdays.contains { $0.day == c.weekday! }) && (monthDays.isEmpty || monthDays.contains { $0 == c.day! || $0 < 0 && len + $0 + 1 == c.day! })
                return (d, ok ? [d] : [])
            case "WEEKLY":
                let w = cal.date(byAdding: .day, value: n * step * 7, to: cal.dateInterval(of: .weekOfYear, for: start)!.start)!
                let want = weekdays.isEmpty ? [first.weekday!] : weekdays.map(\.day)
                let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: w)! }.filter { want.contains(cal.component(.weekday, from: $0)) && (months.isEmpty || months.contains(cal.component(.month, from: $0))) }
                return (w, days)
            case "MONTHLY":
                let m = cal.date(byAdding: .month, value: n * step, to: cal.date(from: DateComponents(year: first.year, month: first.month))!)!
                if !months.isEmpty && !months.contains(cal.component(.month, from: m)) { return (m, []) }
                let all = monthOf(m)
                return (m, weekdays.isEmpty && monthDays.isEmpty ? all.filter { cal.component(.day, from: $0) == first.day } : matches(all, nthWithin: true))
            default:
                let y = cal.date(from: DateComponents(year: first.year! + n * step))!
                func month(_ m: Int) -> [Date] { monthOf(cal.date(from: DateComponents(year: first.year! + n * step, month: m))!) }
                if weekdays.isEmpty && monthDays.isEmpty { return (y, (months.isEmpty ? [first.month!] : months.sorted()).flatMap { month($0).filter { cal.component(.day, from: $0) == first.day } }) }
                if months.isEmpty { return (y, matches((1...12).flatMap(month), nthWithin: true)) }
                return (y, months.sorted().flatMap { matches(month($0), nthWithin: true) })
            }
        }
        // Without a COUNT nothing before the wanted days matters, so it starts just before them.
        let units = Int(max(0, from.timeIntervalSince(start)) / 86400) / (["DAILY": 1, "WEEKLY": 7, "MONTHLY": 31][freq] ?? 366), skipped = count == nil ? max(0, units / step - 1) : 0
        // How many days one round looks at.
        let cost = ["DAILY": 1, "WEEKLY": 7, "MONTHLY": 31][freq] ?? (!months.isEmpty ? 31 * months.count : weekdays.isEmpty && monthDays.isEmpty ? 31 : 366)
        var out: [Date] = [], seen = 0
        for n in skipped..<skipped + 20000 {
            left -= cost; if left < 0 { break }
            var (base, days) = period(n); if base > until { break }
            if !positions.isEmpty { days = positions.compactMap { p in let i = p > 0 ? p - 1 : days.count + p; return days.indices.contains(i) ? days[i] : nil }.sorted() }
            for d in days {
                guard let t = cal.date(bySettingHour: time.hour!, minute: time.minute!, second: time.second!, of: d), t >= start else { continue }
                seen += 1
                if t > until || count.map({ seen > $0 }) == true { return out }
                if t >= from { out.append(t) }
            }
        }
        return out
    }
}
extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
extension Comparable { func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) } }
