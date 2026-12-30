#if DEBUG
import AppKit
import SwiftUI

/// Draws the bar, a card or a page of the settings with invented data, without showing anything, for the tests of the
/// screens. MENSOLA_SCREEN is "bar", "card <widget>" or "settings <page>". The glass itself is drawn by macOS on the
/// screen, so a plain colour stands in for it. Not part of release builds.
@MainActor enum Snapshot {
    static func take(to path: String) {
        sample()
        let words = (ProcessInfo.processInfo.environment["MENSOLA_SCREEN"] ?? "bar").split(separator: " ").map(String.init), bar = BarController(display: 0) // no such display, so it stays out of sight
        switch words[0] {
        case "settings": // the page alone: off screen, macOS leaves the sidebar next to it empty
            let w = window(CGSize(width: 600, height: words[1] == "Widgets" ? 1100 : 560)); w.contentView = NSHostingView(rootView: SettingsPage(name: words[1]).environment(\.locale, Fmt.locale).background(Color(nsColor: .windowBackgroundColor))); Shot.save(w, to: path)
        case "card":
            guard let item = store.profile.widgets.first(where: { $0.type == words[1] }), let info = Widgets.info(item.type) else { print("no widget \(words[1])"); exit(1) }
            let w = window(CGSize(width: CardController.width, height: 300)); w.contentView = NSHostingView(rootView: CardView(id: item.id, info: info, close: {}, resized: { h in afterLayout { w.setContentSize(CGSize(width: CardController.width, height: h)) } }).background(Color(nsColor: .windowBackgroundColor)))
            Shot.save(w, to: path)
        default:
            let w = window(CGSize(width: 1400, height: 100)); let v = NSHostingView(rootView: BarView(bar: bar).background(Color(nsColor: .windowBackgroundColor))); v.sizingOptions = []; w.contentView = v
            Shot.save(w, to: path) {
                let s = CGSize(width: bar.size.width.rounded(.up), height: bar.size.height.rounded(.up)); guard s.width > 0 else { return false }
                if w.contentView!.frame.size != s { w.setContentSize(s); return false }; return true
            }
        }
    }
    private static func window(_ s: CGSize) -> NSWindow { let w = NSWindow(contentRect: CGRect(origin: .zero, size: s), styleMask: .borderless, backing: .buffered, defer: false); w.appearance = Theme.appearance; return w }
    private static func sample() {
        SystemStats.shared.sample(); NowPlaying.shared.sample(); GitHubModel.shared.showSample()
        for i in store.state.profiles.flatMap(\.widgets) {
            if i.type == "weather", let p = WeatherWidget.place(i) {
                let days = [("2026-05-13", 2, 21.0, 13.0, 0), ("2026-05-14", 0, 24, 14, 0), ("2026-05-15", 61, 18, 12, 80), ("2026-05-16", 3, 19, 11, 20), ("2026-05-17", 95, 17, 10, 65)].map { Net.Forecast.Day(date: $0.0, code: $0.1, hi: $0.2, lo: $0.3, rain: $0.4) }
                Feeds.of(i, Net.Forecast.self).show(.init(temp: 19, code: 2, wind: 11, isDay: true, days: days), for: "\(p.lat),\(p.lon)")
            }
            if i.type == "calendar", let u = i.cfg["url"].string {
                func event(_ t: String, _ hours: Double, allDay: Bool = false) -> CalendarEvent { let s = Calendar.current.startOfDay(for: rightNow).addingTimeInterval(hours * 3600); return .init(title: t, start: s, end: s.addingTimeInterval(allDay ? 86400 : 3600), allDay: allDay) }
                Feeds.of(i, [CalendarEvent].self).show([event("Bakery site review", 10.75), event("Lunch with Sam", 13), event("Tide clock demo", 34.5), event("Harbour festival", 72, allDay: true)], for: u)
            }
        }
    }
}
#endif
