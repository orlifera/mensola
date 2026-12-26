import SwiftUI

// Weather, Calendar, GitHub repo, Live number, Supabase, Parkito.

@MainActor enum WeatherWidget {
    static let info = WidgetInfo(type: "weather", name: "Weather", about: "Now and the next five days", tone: 1, symbol: "cloud.sun", face: { w, _ in AnyView(WeatherFace(item: w)) }, card: { w, _ in AnyView(WeatherCard(item: w)) })
    static func sky(_ c: Int, day: Bool = true) -> (String, String) {
        switch c {
        case 0: ("Clear", day ? "sun.max.fill" : "moon.stars.fill"); case 1...2: ("Some cloud", day ? "cloud.sun.fill" : "cloud.moon.fill"); case 3: ("Overcast", "cloud.fill"); case 4...48: ("Fog", "cloud.fog.fill")
        case 49...67: ("Rain", "cloud.rain.fill"); case 68...77: ("Snow", "cloud.snow.fill"); case 78...82: ("Showers", "cloud.heavyrain.fill"); case 83...86: ("Snow showers", "cloud.snow.fill"); default: ("Thunderstorm", "cloud.bolt.rain.fill")
        }
    }
    static func place(_ w: WidgetItem) -> (lat: Double, lon: Double, city: String)? { guard let a = w.cfg["lat"].number, let o = w.cfg["lon"].number else { return nil }; return (a, o, w.cfg["city"].string ?? "") }
}
private struct WeatherFace: View {
    let item: WidgetItem; @Environment(\.look) private var look
    var body: some View {
        let feed = Feeds.of(item, Net.Forecast.self), p = WeatherWidget.place(item)
        Group {
            if let p, let v = feed.value { let s = WeatherWidget.sky(v.code, day: v.isDay); HStack(spacing: 6 * look.scale) { Big("\(Int(v.temp.rounded()))°"); TileIcon(s.1) }.accessibilityElement().accessibilityLabel("\(Int(v.temp.rounded())) degrees, \(s.0)"); Sub(p.city) }
            else { TileIcon("cloud.sun"); Sub(p == nil ? "Set your city" : feed.error ?? p!.city) }
        }.loads(feed, p.map { "\($0.lat),\($0.lon)" } ?? "", every: 900) { try await Net.weather(lat: p!.lat, lon: p!.lon) }
    }
}
private struct WeatherCard: View {
    let item: WidgetItem
    @State private var hits: [Net.City] = []
    @State private var note = ""
    var body: some View {
        let feed = Feeds.of(item, Net.Forecast.self)
        Card {
            if let p = WeatherWidget.place(item) {
                Text(p.city).font(.headline)
                if let v = feed.value {
                    Hint("\(WeatherWidget.sky(v.code).0), wind \(Int(v.wind.rounded())) km/h")
                    ForEach(v.days, id: \.date) { d in let s = WeatherWidget.sky(d.code)
                        HStack { Image(systemName: s.1).symbolRenderingMode(.multicolor).frame(width: 24).accessibilityLabel(s.0); Text(Day.date(d.date).map { Fmt.day($0) } ?? d.date); Spacer(); if d.rain > 0 { Text("\(d.rain)% rain").font(.system(size: 11)).foregroundStyle(.primary.opacity(0.75)) }; Text("\(Int(d.hi.rounded()))° / \(Int(d.lo.rounded()))°").fontWeight(.semibold).monospacedDigit() }.accessibilityElement(children: .combine) }
                } else { Hint(feed.error ?? "Loading…") }
            }
            OneField("City", prompt: "Follonica", button: "Find") { q in
                guard !q.isEmpty else { return }; note = "Searching…"; hits = []
                Task { do { hits = try await Net.cities(q); note = hits.isEmpty ? "No city by that name." : "" } catch { note = Problem.say(error) } }
            }
            if !note.isEmpty { Hint(note) }
            ForEach(hits, id: \.self) { c in Button { store.set(item.id, ["city": .string(c.name), "lat": .number(c.lat), "lon": .number(c.lon)]); hits = [] } label: { VStack(alignment: .leading) { Text(c.name); Text(c.area).font(.system(size: 11)).foregroundStyle(.primary.opacity(0.75)) }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain) }
        }
    }
}

@MainActor enum CalendarWidget { static let info = WidgetInfo(type: "calendar", name: "Calendar", about: "Month view and events from a calendar link", tone: 2, symbol: "calendar", tick: { _ in 60 }, face: { AnyView(CalendarFace(item: $0, now: $1)) }, card: { AnyView(CalendarCard(item: $0, now: $1)) }) }
private struct CalendarFace: View {
    let item: WidgetItem, now: Date
    var body: some View {
        let feed = Feeds.of(item, [CalendarEvent].self), url = item.cfg["url"].string ?? ""
        Group {
            if let e = feed.value?.first(where: { !$0.allDay && $0.start > now }) { let m = Int((e.start.timeIntervalSince(now) / 60).rounded()); Big(m < 60 ? "\(m) min" : Fmt.time(e.start)); Sub(Day.between(now, e.start) > 0 ? "\(Fmt.date(e.start, "EEE")) · \(e.title)" : e.title) }
            else { Big(Fmt.date(now, "d")); Sub(Fmt.date(now, "MMMM")) }
        }.loads(feed, url, every: 300) { try await Net.events(url) }
    }
}
private struct CalendarCard: View {
    let item: WidgetItem, now: Date
    @State private var linking = false
    var body: some View {
        var cal = Calendar(identifier: .gregorian); let _ = cal.firstWeekday = 2
        let first = cal.date(from: cal.dateComponents([.year, .month], from: now))!, blank = (cal.component(.weekday, from: first) + 5) % 7, days = cal.range(of: .day, in: .month, for: now)!.count, today = cal.component(.day, from: now)
        let feed = Feeds.of(item, [CalendarEvent].self), url = item.cfg["url"].string ?? ""
        Card {
            Text(Fmt.date(now, "MMMM yyyy")).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(0..<7, id: \.self) { Text(["M", "T", "W", "T", "F", "S", "S"][$0]).font(.system(size: 11)).foregroundStyle(.primary.opacity(0.75)) }
                ForEach(0..<(blank + days), id: \.self) { i in let d = i - blank + 1
                    if d < 1 { Color.clear } else { Text("\(d)").monospacedDigit().fontWeight(d == today ? .bold : .regular).foregroundStyle(d == today ? Color.white : .primary).frame(width: 24, height: 24).background { if d == today { Circle().fill(.red) } } }
                }
            }.accessibilityElement().accessibilityLabel("Today is \(Fmt.date(now, "EEEE d MMMM"))")
            if !url.isEmpty {
                if let v = feed.value {
                    if v.isEmpty { Hint("Nothing in the next two weeks.") }
                    let groups = Dictionary(grouping: v) { cal.startOfDay(for: max($0.start, now)) }
                    ForEach(groups.keys.sorted(), id: \.self) { d in
                        Text(Fmt.day(d, now: now)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary.opacity(0.75))
                        ForEach(Array(groups[d]!.enumerated()), id: \.offset) { _, e in HStack { Text(e.allDay ? "All day" : Fmt.time(e.start)).fontWeight(.semibold).monospacedDigit().frame(width: 52, alignment: .leading); Text(e.title).lineLimit(1) }.accessibilityElement(children: .combine) }
                    }
                } else { Hint(feed.error ?? "Loading…") }
            }
            DisclosureGroup("Calendar link", isExpanded: $linking) {
                VStack(alignment: .leading, spacing: 8) { OneField("Secret iCal address", prompt: "https://calendar.google.com/…/basic.ics", value: url) { store.set(item.id, ["url": .string($0)]) }; Hint("In Google Calendar: Settings, your calendar, Integrate calendar. It stays on this Mac.") }.padding(.top, 6)
            }.onAppear { linking = url.isEmpty }
        }
    }
}

@MainActor enum GitHubWidget { static let info = WidgetInfo(type: "github", name: "GitHub repo", about: "Stars and open issues of a public repo", tone: 4, symbol: "star", face: { w, _ in AnyView(GitHubFace(item: w)) }, card: { w, _ in AnyView(GitHubCard(item: w)) }) }
private struct GitHubFace: View {
    let item: WidgetItem
    var body: some View {
        let repo = item.cfg["repo"].string ?? "", feed = Feeds.of(item, Net.Repo.self)
        Group {
            if let v = feed.value { HStack(spacing: 6) { TileIcon("star.fill"); Big(Fmt.short(Double(v.stargazers_count))) }; Sub(v.full_name.split(separator: "/").last.map(String.init) ?? "") }
            else { TileIcon("star"); Sub(repo.isEmpty ? "Choose a repo" : feed.error ?? "Loading…") }
        }.loads(feed, repo, every: 600) { try await Net.github(repo) }
    }
}
private struct GitHubCard: View {
    let item: WidgetItem
    var body: some View {
        let repo = item.cfg["repo"].string ?? "", feed = Feeds.of(item, Net.Repo.self)
        Card {
            if let v = feed.value {
                Text(v.full_name).font(.headline); Row("Stars", Fmt.number(Double(v.stargazers_count))); Row("Forks", Fmt.number(Double(v.forks_count))); Row("Open issues and pull requests", Fmt.number(Double(v.open_issues_count)))
                if let d = ISO8601DateFormatter().date(from: v.pushed_at) { Row("Last push", Fmt.date(d, "d MMM yyyy")) }
                Button("Open on GitHub") { openTarget(v.html_url) }
            } else if !repo.isEmpty { Hint(feed.error ?? "Loading…") }
            OneField("Public repository", prompt: "owner/repository", value: repo) { v in store.set(item.id, ["repo": .string(v.replacingOccurrences(of: "^https?://github\\.com/|\\.git$|/$", with: "", options: .regularExpression))]) }
        }
    }
}

@MainActor enum NumberWidget { static let info = WidgetInfo(type: "number", name: "Live number", about: "Any number from a JSON address", tone: 0, symbol: "number", face: { w, _ in AnyView(NumberFace(item: w)) }, card: { w, _ in AnyView(NumberCard(item: w)) }) }
private struct NumberFace: View {
    let item: WidgetItem
    var body: some View {
        let url = item.cfg["url"].string ?? "", path = item.cfg["path"].string ?? "", feed = Feeds.of(item, Double.self)
        Group {
            if url.isEmpty { Big("123"); Sub("Set a source") } else { Big(feed.value.map(Fmt.short) ?? "–"); Sub(feed.error ?? item.cfg["label"].string?.nilIfEmpty ?? "Live number") }
        }.loads(feed, url.isEmpty ? "" : url + "|" + path, every: 300) { try await Net.number(url, path: path) }
    }
}
private struct NumberCard: View {
    let item: WidgetItem
    @State private var label = ""
    @State private var url = ""
    @State private var path = ""
    var body: some View {
        let feed = Feeds.of(item, Double.self)
        Card {
            if item.cfg["url"].string?.isEmpty == false { Hint(feed.error ?? feed.value.map { "Now \(Fmt.number($0))" } ?? "Loading…") }
            field("Label", "Visitors today", $label); field("JSON address", "https://example.com/stats.json", $url); field("Path to the number", "data.visitors", $path)
            Button("Save", action: save).buttonStyle(.borderedProminent)
            Hint("Checked every five minutes. Point it at an endpoint of your own for sales, users or signups.")
        }.onAppear { label = item.cfg["label"].string ?? ""; url = item.cfg["url"].string ?? ""; path = item.cfg["path"].string ?? "" }
    }
    private func field(_ l: String, _ p: String, _ t: Binding<String>) -> some View { VStack(alignment: .leading, spacing: 4) { Text(l); TextField(l, text: t, prompt: Text(p)).textFieldStyle(.roundedBorder).labelsHidden().onSubmit(save) } }
    private func save() { let c = { (s: String) in JSON.string(s.trimmingCharacters(in: .whitespacesAndNewlines)) }; store.set(item.id, ["label": c(label), "url": c(url), "path": c(path)]) }
}

// MARK: Supabase

private struct NeedLogin: View {
    @Environment(\.closeCard) private var close
    var body: some View { Card { Hint("Sign in to your Supabase project first."); Button("Open settings") { close(); SettingsWindow.show("Supabase") }.buttonStyle(.borderedProminent) } }
}
private func midnight() -> String { "gte." + Parkito.iso(Calendar.current.startOfDay(for: .now)) }

@MainActor enum SupabaseWidget {
    static let info = WidgetInfo(type: "supabase", name: "Supabase", about: "Row counts for the tables you choose", tone: 3, symbol: "cylinder.split.1x2", face: { w, _ in AnyView(SupabaseFace(item: w)) }, card: { w, _ in AnyView(SupabaseCard(item: w)) })
    struct Table: Equatable { var table: String, time: String }
    struct Result { var total: Count; var today: Count? = nil }
    static func tables(_ w: WidgetItem) -> [Table] { w.cfg["tables"].array?.compactMap { j in j["table"].string.map { Table(table: $0, time: j["time"].string ?? "") } } ?? [] }
    static func save(_ id: String, _ t: [Table]) { store.set(id, ["tables": .array(t.map { .object(["table": .string($0.table), "time": .string($0.time)]) })]) }
    static func load(_ t: [Table]) async -> [Result] {
        let c = await SupaModel.shared.client.counts(t.flatMap { x in [CountQuery(table: x.table)] + (x.time.isEmpty ? [] : [CountQuery(table: x.table, filters: [.init(column: x.time, test: midnight())])]) })
        var i = 0; return t.map { x in let total = c[i]; i += 1; if x.time.isEmpty { return Result(total: total) }; i += 1; return Result(total: total, today: c[i - 1]) }
    }
}
private struct SupabaseFace: View {
    let item: WidgetItem
    var body: some View {
        let on = SupaModel.shared.status, t = SupabaseWidget.tables(item), feed = Feeds.of(item, [SupabaseWidget.Result].self), r = feed.value?.first
        Group {
            if !on.signedIn || t.isEmpty { TileIcon("cylinder.split.1x2"); Sub(on.signedIn ? "Add a table" : "Sign in") }
            else { HStack(spacing: 6) { TileIcon("cylinder.split.1x2"); Big(r?.total.n.map { Fmt.short(Double($0)) } ?? "–") }; Sub(r?.total.error ?? (r?.today?.n).flatMap { $0 > 0 ? "\(t[0].table), +\($0) today" : nil } ?? t[0].table) }
        }.loads(feed, on.signedIn && !t.isEmpty ? on.email + on.url + t.map { $0.table + ":" + $0.time }.joined(separator: ",") : "", every: 300) { await SupabaseWidget.load(t) }
    }
}
private struct SupabaseCard: View {
    let item: WidgetItem
    @State private var table = ""
    @State private var time = ""
    var body: some View {
        let t = SupabaseWidget.tables(item), feed = Feeds.of(item, [SupabaseWidget.Result].self)
        if !SupaModel.shared.status.signedIn { NeedLogin() } else {
            Card {
                if t.isEmpty { Hint("Add a table to watch its row count. Counts refresh every five minutes.") }
                ForEach(Array(t.enumerated()), id: \.element.table) { i, x in
                    let r = feed.value.flatMap { $0.indices.contains(i) ? $0[i] : nil }
                    HStack { Row(x.table, r == nil ? "…" : r!.total.n.map { Fmt.number(Double($0)) } ?? "–", note: r?.total.error ?? r?.today?.error ?? (r?.today?.n).map { "+\(Fmt.number(Double($0))) today" }); IconButton("xmark", "Remove \(x.table)") { SupabaseWidget.save(item.id, t.filter { $0 != x }) } }
                }
                if t.count < 8 {
                    Text("Table"); TextField("Table", text: $table, prompt: Text("orders")).textFieldStyle(.roundedBorder).labelsHidden().onSubmit { add(t) }
                    Text("Date column, to count new rows today (optional)").fixedSize(horizontal: false, vertical: true); TextField("Date column", text: $time, prompt: Text("created_at")).textFieldStyle(.roundedBorder).labelsHidden().onSubmit { add(t) }
                    Button("Add table") { add(t) }.buttonStyle(.borderedProminent)
                }
            }
        }
    }
    private func add(_ t: [SupabaseWidget.Table]) {
        let n = table.trimmingCharacters(in: .whitespacesAndNewlines), c = time.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !t.contains(where: { $0.table == n }), t.count < 8 else { return }; SupabaseWidget.save(item.id, t + [.init(table: n, time: c)]); table = ""; time = ""
    }
}

@MainActor enum ParkitoWidget { static let info = WidgetInfo(type: "crm", name: "Parkito", about: "Support tickets and reservations at a glance", tone: 0, symbol: "person.2", face: { w, _ in AnyView(ParkitoFace(item: w)) }, card: { w, _ in AnyView(ParkitoCard(item: w)) }) }
private struct ParkitoFace: View {
    let item: WidgetItem
    var body: some View {
        let on = SupaModel.shared.status, feed = Feeds.of(item, [Count].self), book = item.cfg["headline"].string == "bookings"
        Group {
            if on.signedIn, let v = feed.value {
                let first = Parkito.groups()[0].rows.count, main = book ? v[first] : v[0], urgent = v[1].n ?? 0
                HStack(spacing: 6) { TileIcon(book ? "parkingsign" : "person.2"); Big(main.n.map { Fmt.short(Double($0)) } ?? "–") }; Sub(main.error ?? (book ? "bookings today" : urgent > 0 ? "tickets open, \(urgent) urgent" : "tickets open"))
            } else { TileIcon("person.2"); Sub(on.signedIn ? feed.error ?? "Loading…" : "Sign in") }
        }.loads(feed, on.signedIn ? on.email + on.url : "", every: 300) { await SupaModel.shared.client.counts(Parkito.groups().flatMap(\.rows).map(\.query)) }
    }
}
private struct ParkitoCard: View {
    let item: WidgetItem
    var body: some View {
        let feed = Feeds.of(item, [Count].self), groups = Parkito.groups()
        if !SupaModel.shared.status.signedIn { NeedLogin() } else {
            Card {
                if let v = feed.value {
                    ForEach(Array(groups.enumerated()), id: \.offset) { g, group in
                        let start = groups.prefix(g).map(\.rows.count).reduce(0, +)
                        VStack(alignment: .leading, spacing: 1) { Text(group.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary.opacity(0.75)); ForEach(Array(group.rows.enumerated()), id: \.offset) { i, r in Row(r.label, v[start + i].n.map { Fmt.number(Double($0)) } ?? "–") } }
                    }
                    Hint(v.lazy.compactMap(\.error).first ?? "Refreshes every five minutes.")
                } else { Hint(feed.error ?? "Loading…") }
                Picker("On the tile", selection: Binding(get: { item.cfg["headline"].string ?? "tickets" }, set: { store.set(item.id, ["headline": .string($0)]) })) { Text("Open tickets").tag("tickets"); Text("Bookings today").tag("bookings") }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("On the tile")
            }
        }
    }
}
