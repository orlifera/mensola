import SwiftUI

// Failing checks, Waiting for you: what needs you at work.

private struct Line: View {
    let symbol: String, tint: Color, title: String, note: String?, side: String, help: String, action: () -> Void
    init(_ symbol: String, _ tint: Color, _ title: String, note: String? = nil, side: String = "", help: String, action: @escaping () -> Void) { self.symbol = symbol; self.tint = tint; self.title = title; self.note = note; self.side = side; self.help = help; self.action = action }
    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: symbol).foregroundStyle(tint).font(.system(size: 11)).frame(width: 13).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) { Text(title).lineLimit(1).truncationMode(.middle); if let note, !note.isEmpty { Text(note).font(.system(size: 11)).foregroundStyle(.primary.opacity(0.75)).lineLimit(1) } }
                Spacer(minLength: 4); if !side.isEmpty { Text(side).font(.system(size: 11)).foregroundStyle(.primary.opacity(0.75)).monospacedDigit() }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .combine).help(help)
    }
}
private struct Part: View { let text: String; init(_ t: String) { text = t }; var body: some View { Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary.opacity(0.75)).accessibilityAddTraits(.isHeader) } }
private struct NeedGitHub: View {
    @Environment(\.closeCard) private var close
    var body: some View { Hint("Connect your GitHub account first."); Button("Open settings") { close(); SettingsWindow.show("GitHub") }.buttonStyle(.borderedProminent) }
}

@MainActor enum ChecksWidget { static let info = WidgetInfo(type: "checks", name: "Failing checks", about: "Your repositories whose main branch fails", tone: 5, symbol: "checkmark.seal", face: { w, _ in AnyView(ChecksFace(item: w)) }, card: { w, _ in AnyView(ChecksCard(item: w)) }) }
private struct ChecksFace: View {
    let item: WidgetItem
    var body: some View {
        let on = GitHubModel.shared.status, feed = Feeds.of(item, [GitHubClient.Failing].self)
        Group {
            if on.signedIn, let v = feed.value {
                if v.isEmpty { TileIcon("checkmark.seal.fill"); Sub("Checks pass") }
                else { HStack(spacing: 6) { TileIcon("xmark.seal.fill"); Big("\(v.count)") }; Sub(v.count == 1 ? (v[0].name.split(separator: "/").last.map(String.init) ?? "") + " fails" : "repos fail") }
            } else { TileIcon("checkmark.seal"); Sub(on.signedIn ? feed.error ?? "Loading…" : "Connect GitHub") }
        }.loads(feed, on.signedIn ? "checks:" + on.login : "", every: 300) { try await GitHubModel.shared.failing() }
    }
}
private struct ChecksCard: View {
    let item: WidgetItem
    @Environment(\.closeCard) private var close
    var body: some View {
        let feed = Feeds.of(item, [GitHubClient.Failing].self)
        Card {
            if !GitHubModel.shared.status.signedIn { NeedGitHub() }
            else if let v = feed.value {
                Text(v.isEmpty ? "Every check passes" : v.count == 1 ? "1 repository fails" : "\(v.count) repositories fail").font(.headline)
                ForEach(v, id: \.name) { r in Line("xmark.circle.fill", .red, r.name, help: "Open its checks on GitHub") { openTarget(r.url + "/actions"); close() } }
                Hint(feed.error ?? "The main branch of your own repositories, the 50 pushed to most recently. Refreshes every five minutes.")
            } else { Hint(feed.error ?? "Loading…") }
        }
    }
}

@MainActor enum WaitingWidget { static let info = WidgetInfo(type: "waiting", name: "Waiting for you", about: "Reviews, failing pull requests, sessions that ask, the next event", tone: 0, symbol: "tray.full", tick: { _ in 60 }, face: { AnyView(WaitingFace(item: $0, now: $1)) }, card: { AnyView(WaitingCard(item: $0, now: $1)) }) }
/// Everything that needs the person, gathered from the other widgets' sources.
@MainActor private struct Waiting {
    var asking: [ClaudeSession], box: GitHubClient.Inbox?, next: CalendarEvent?
    init(_ item: WidgetItem, _ now: Date) {
        asking = ClaudeModel.shared.sessions.filter { $0.state == .asking }
        box = GitHubModel.shared.status.signedIn ? Feeds.of(item, GitHubClient.Inbox.self).value : nil
        // The calendar on the bar already keeps its events fresh.
        let cal = store.profile.widgets.first { $0.type == "calendar" && $0.cfg["url"].string?.isEmpty == false }
        next = cal.flatMap { Feeds.of($0, [CalendarEvent].self).value }?.first { !$0.allDay && $0.start > now && Day.between(now, $0.start) == 0 }
    }
    var failing: [GitHubClient.Item] { box?.mine.items.filter { $0.checks == "FAILURE" || $0.checks == "ERROR" } ?? [] }
    var count: Int { asking.count + (box?.review.count ?? 0) + failing.count + (box?.assigned.count ?? 0) }
    var first: String {
        if let s = asking.first { return "\(s.name) asks you" }
        if let b = box, b.review.count > 0 { return b.review.count == 1 ? "review to do" : "reviews to do" }
        if !failing.isEmpty { return "failing pull request" }
        return "assigned to you"
    }
}
private struct WaitingFace: View {
    let item: WidgetItem, now: Date
    var body: some View {
        let on = GitHubModel.shared.status, feed = Feeds.of(item, GitHubClient.Inbox.self), w = Waiting(item, now)
        Group {
            if w.count > 0 { HStack(spacing: 6) { TileIcon("tray.full.fill"); Big("\(w.count)") }; Sub(w.first) }
            else if let e = w.next { TileIcon("tray"); Sub("\(Fmt.time(e.start)) \(e.title)") }
            else { TileIcon("tray"); Sub(on.signedIn ? (feed.value == nil ? feed.error ?? "Loading…" : "Nothing waits") : "Nothing waits") }
        }.loads(feed, on.signedIn ? "waiting:" + on.login : "", every: 180) { try await GitHubModel.shared.inbox() }
    }
}
private struct WaitingCard: View {
    let item: WidgetItem, now: Date
    @Environment(\.closeCard) private var close
    var body: some View {
        let w = Waiting(item, now), on = GitHubModel.shared.status.signedIn, feed = Feeds.of(item, GitHubClient.Inbox.self)
        Card {
            Text(w.count == 0 ? "Nothing waits for you" : w.count == 1 ? "1 thing waits for you" : "\(w.count) things wait for you").font(.headline)
            if !w.asking.isEmpty { Part("Claude Code asks"); ForEach(w.asking) { s in Line("hand.raised.fill", .red, s.name, note: s.first, side: Claude.ago(s.since, now: ClaudeModel.shared.now), help: "Bring its window forward") { ClaudeModel.shared.show(s); close() } } }
            if let b = w.box {
                list("Waiting for your review", b.review.items, b.review.count, "arrow.triangle.pull", .blue)
                list("Your failing pull requests", w.failing, w.failing.count, "xmark.circle.fill", .red)
                list("Assigned to you", b.assigned.items, b.assigned.count, "circle", .secondary)
            }
            if let e = w.next { Part("Next today"); HStack { Text(Fmt.time(e.start)).fontWeight(.semibold).monospacedDigit().frame(width: 52, alignment: .leading); Text(e.title).lineLimit(1) }.accessibilityElement(children: .combine) }
            if !on { Hint("Connect GitHub in Settings to count reviews and pull requests too.") } else if let e = feed.error { Hint(e) }
        }
    }
    @ViewBuilder private func list(_ title: String, _ items: [GitHubClient.Item], _ count: Int, _ symbol: String, _ tint: Color) -> some View {
        if count > 0 {
            Part(count > items.prefix(5).count ? "\(title) (\(count))" : title)
            ForEach(items.prefix(5), id: \.url) { x in Line(symbol, tint, x.title, note: "\(x.repo) #\(x.number)", help: x.title) { openTarget(x.url); close() } }
        }
    }
}
