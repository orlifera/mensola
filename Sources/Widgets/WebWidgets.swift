import SwiftUI

// Weather, Calendar, GitHub, Live number, Supabase and private widgets.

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
            OneField("City", prompt: "Lisbon", button: "Find") { q in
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

@MainActor enum GitHubWidget { static let info = WidgetInfo(type: "github", name: "GitHub repo", about: "Stars, forks and open issues of one repo", tone: 4, symbol: "star", face: { w, _ in AnyView(GitHubFace(item: w)) }, card: { w, _ in AnyView(GitHubCard(item: w)) }) }
private struct GitHubFace: View {
    let item: WidgetItem
    var body: some View {
        let repo = item.cfg["repo"].string ?? "", feed = Feeds.of(item, Net.Repo.self)
        Group {
            if let v = feed.value { HStack(spacing: 6) { TileIcon("star.fill"); Big(Fmt.short(Double(v.stargazers_count))) }; Sub(v.full_name.split(separator: "/").last.map(String.init) ?? "") }
            else { TileIcon("star"); Sub(repo.isEmpty ? "Choose a repo" : feed.error ?? "Loading…") }
        }.loads(feed, repo.isEmpty ? "" : repo + "|" + GitHubModel.shared.status.login, every: 600) { try await GitHubModel.shared.repo(repo) }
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
            OneField("Repository", prompt: "owner/repository", value: repo) { v in store.set(item.id, ["repo": .string(v.replacingOccurrences(of: "^https?://github\\.com/|\\.git$|/$", with: "", options: .regularExpression))]) }
        }
    }
}

@MainActor enum InboxWidget { static let info = WidgetInfo(type: "ghinbox", name: "GitHub inbox", about: "Reviews, pull requests, issues and notifications", tone: 4, symbol: "arrow.triangle.pull", face: { w, _ in AnyView(InboxFace(item: w)) }, card: { w, _ in AnyView(InboxCard(item: w)) }) }
private struct InboxFace: View {
    let item: WidgetItem
    var body: some View {
        let on = GitHubModel.shared.status, feed = Feeds.of(item, GitHubClient.Inbox.self)
        Group {
            if on.signedIn, let v = feed.value { HStack(spacing: 6) { TileIcon("arrow.triangle.pull"); Big(Fmt.short(Double(v.review.count))) }; Sub(v.failing > 0 ? "to review, \(v.failing) failing" : "to review") }
            else { TileIcon("arrow.triangle.pull"); Sub(on.signedIn ? feed.error ?? "Loading…" : "Connect GitHub") }
        }.loads(feed, on.signedIn ? "in:" + on.login : "", every: 180) { try await GitHubModel.shared.inbox() }
    }
}
private struct InboxCard: View {
    let item: WidgetItem
    @Environment(\.closeCard) private var close
    var body: some View {
        let feed = Feeds.of(item, GitHubClient.Inbox.self)
        Card {
            if !GitHubModel.shared.status.signedIn { Hint("Connect your GitHub account first."); Button("Open settings") { close(); SettingsWindow.show("GitHub") }.buttonStyle(.borderedProminent) }
            else if let v = feed.value {
                part("Waiting for your review", v.review, 5, "https://github.com/pulls/review-requested")
                part("Your pull requests", v.mine, 5, "https://github.com/pulls")
                part("Assigned to you", v.assigned, 3, "https://github.com/issues/assigned")
                if let n = v.unread { head("Unread notifications", n >= 50 ? "50+" : "\(n)", "https://github.com/notifications") }
                Hint(feed.error ?? "Refreshes every three minutes.")
            } else { Hint(feed.error ?? "Loading…") }
        }
    }
    private func head(_ title: String, _ n: String, _ url: String) -> some View {
        Button { openTarget(url); close() } label: { HStack { Text(title).fontWeight(.semibold); Spacer(); Text(n).fontWeight(.semibold).monospacedDigit(); Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold)).opacity(0.6).accessibilityHidden(true) }.contentShape(Rectangle()) }.buttonStyle(.plain)
    }
    private func part(_ title: String, _ l: GitHubClient.List, _ most: Int, _ url: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            head(title, Fmt.number(Double(l.count)), url)
            ForEach(l.items.prefix(most), id: \.url) { x in
                Button { openTarget(x.url); close() } label: {
                    HStack(spacing: 7) {
                        let c = checks(x); Image(systemName: c.0).foregroundStyle(c.1).font(.system(size: 11)).frame(width: 13).accessibilityLabel(c.2)
                        VStack(alignment: .leading, spacing: 0) { Text(x.title).lineLimit(1); Text(verbatim: "\(x.repo) #\(x.number)").font(.system(size: 11)).foregroundStyle(.primary.opacity(0.75)).lineLimit(1) }; Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).help(x.title)
            }
        }
    }
    private func checks(_ x: GitHubClient.Item) -> (String, Color, String) {
        switch x.checks {
        case "SUCCESS": ("checkmark.circle.fill", .green, "Checks passed"); case "FAILURE", "ERROR": ("xmark.circle.fill", .red, "Checks failed"); case "PENDING", "EXPECTED": ("clock.fill", .orange, "Checks running")
        default: ("circle", .secondary, x.draft ? "Draft" : "No checks")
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
private func midnight() -> String { "gte." + PrivateWidget.iso(Calendar.current.startOfDay(for: .now)) }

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

// MARK: Private widgets

@MainActor enum PrivateTile {
    static func info(_ d: PrivateWidget) -> WidgetInfo {
        WidgetInfo(type: d.type, name: d.name, about: d.about ?? "Private widget", tone: d.tone ?? 0, symbol: d.symbol ?? "lock", face: { w, _ in AnyView(PrivateFace(item: w, def: d)) }, card: { w, _ in AnyView(PrivateCard(item: w, def: d)) })
    }
    static func headline(_ w: WidgetItem, _ d: PrivateWidget) -> PrivateWidget.Headline { d.headlines.first { $0.key == w.cfg["headline"].string } ?? d.headlines[0] }
}
private struct PrivateFace: View {
    let item: WidgetItem, def: PrivateWidget
    var body: some View {
        let on = SupaModel.shared.status, feed = Feeds.of(item, [Count].self), h = PrivateTile.headline(item, def), icon = h.symbol ?? def.symbol ?? "lock"
        Group {
            if on.signedIn, let v = feed.value, v.count == def.rows.count {
                let main = v[h.row], alert = h.alertRow.flatMap { v[$0].n } ?? 0
                HStack(spacing: 6) { TileIcon(icon); Big(main.n.map { Fmt.short(Double($0)) } ?? "–") }; Sub(main.error ?? h.caption + (alert > 0 ? ", \(alert) \(h.alertCaption ?? "")" : ""))
            } else { TileIcon(icon); Sub(on.signedIn ? feed.error ?? "Loading…" : "Sign in") }
        }.loads(feed, on.signedIn ? on.email + on.url + "\(def)" : "", every: 300) { await SupaModel.shared.client.counts(def.queries()) }
    }
}
private struct PrivateCard: View {
    let item: WidgetItem, def: PrivateWidget
    var body: some View {
        let feed = Feeds.of(item, [Count].self)
        if !SupaModel.shared.status.signedIn { NeedLogin() } else {
            Card {
                if let v = feed.value, v.count == def.rows.count {
                    ForEach(Array(def.groups.enumerated()), id: \.offset) { g, group in
                        let start = def.groups.prefix(g).map(\.rows.count).reduce(0, +)
                        VStack(alignment: .leading, spacing: 1) { Text(group.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary.opacity(0.75)); ForEach(Array(group.rows.enumerated()), id: \.offset) { i, r in Row(r.label, v[start + i].n.map { Fmt.number(Double($0)) } ?? "–") } }
                    }
                    Hint(v.lazy.compactMap(\.error).first ?? "Refreshes every five minutes.")
                } else { Hint(feed.error ?? "Loading…") }
                if def.headlines.count > 1 { Picker("On the tile", selection: Binding(get: { PrivateTile.headline(item, def).key }, set: { store.set(item.id, ["headline": .string($0)]) })) { ForEach(def.headlines, id: \.key) { Text($0.label).tag($0.key) } }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("On the tile").frame(maxWidth: CardController.width - 28) /* long names would make the whole card wider than its window */ }
            }
        }
    }
}
