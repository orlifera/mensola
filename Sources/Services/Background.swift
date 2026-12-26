import AppKit
import UserNotifications

/// Things that go on while no card is open: timers, reminders, app usage, clipboard, system readings.
@MainActor final class Background {
    static let shared = Background()
    private var timers: [String: Timer] = [:], pending: [String: Double] = [:], focusEnd = 0.0

    func start() {
        Notify.start()
        if store.state.data.focus.running || store.uses("water") && store.state.data.water.every > 0 { Notify.ask() } // carried over from an earlier version
        store.onChange.append { [weak self] in self?.adjust() }; adjust(); tick()
        every("tick", 15) { [weak self] in self?.tick() }
        NowPlaying.shared.start()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Background.shared.tick() } }
    }
    private func every(_ name: String, _ s: TimeInterval, _ go: @escaping @MainActor () -> Void) {
        guard timers[name] == nil else { return }
        let t = Timer(timeInterval: s, repeats: true) { _ in MainActor.assumeIsolated { go() } }; t.tolerance = s * 0.2; RunLoop.main.add(t, forMode: .common); timers[name] = t
    }
    private func stop(_ name: String) { timers.removeValue(forKey: name)?.invalidate() }
    /// Only what the widgets in use need is running.
    private func adjust() {
        if store.uses("system") { SystemStats.shared.read(); every("system", 3) { if !Shelf.shared.hidden { SystemStats.shared.read(force: true) } } } else { stop("system") }
        if store.uses("clipboard") { every("clipboard", 0.8) { Clipboard.shared.poll() } } else { stop("clipboard"); Clipboard.shared.pause() }
        if tracksUsage { every("usage", 5) { [weak self] in self?.sample() }; every("saveUsage", 60) { [weak self] in self?.saveUsage() } } else { stop("usage"); stop("saveUsage") }
        let f = store.state.data.focus
        if !f.running { focusEnd = 0; stop("focus") } else if f.endsAt != focusEnd {
            focusEnd = f.endsAt; stop("focus")
            let t = Timer(timeInterval: max(0.05, (f.endsAt - Date.now.ms) / 1000), repeats: false) { _ in MainActor.assumeIsolated { Background.shared.tick() } }; RunLoop.main.add(t, forMode: .common); timers["focus"] = t
        }
        NowPlaying.shared.adjust()
    }
    private func tick() {
        let now = Date.now, today = Day.key(now), d = store.state.data
        if d.focus.day != today || d.water.day != today { store.update { s in if s.data.focus.day != today { s.data.focus.day = today; s.data.focus.done = 0 }; if s.data.water.day != today { s.data.water.day = today; s.data.water.glasses = 0 } } }
        if d.focus.running && now.ms >= d.focus.endsAt {
            store.update { $0.data.focus.running = false; $0.data.focus.left = $0.data.focus.minutes * 60; $0.data.focus.done += 1 }
            Notify.send("Focus session finished", "\(d.focus.minutes) minutes done. Time for a break.")
        }
        let w = store.state.data.water
        if store.uses("water") && w.reminderDue(now) { if w.last > 0 { Notify.send("Time for some water", "\(w.glasses) of \(w.goal) glasses today.") }; store.update { $0.data.water.last = now.ms } }
    }

    // MARK: Most used

    private var tracksUsage: Bool { store.state.profiles.contains { $0.widgets.contains { $0.type == "topapps" } } }
    private func sample() {
        guard let any = CGEventType(rawValue: ~0), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any) < 120,
              let a = NSWorkspace.shared.frontmostApplication, a != .current, let p = a.bundleURL?.path, p.hasSuffix(".app"), !["loginwindow.app", "ScreenSaverEngine.app"].contains((p as NSString).lastPathComponent) else { return }
        pending[p, default: 0] += 5
    }
    func saveUsage() { guard !pending.isEmpty else { return }; let p = pending; pending = [:]; store.update { $0.data.usage = Usage.add($0.data.usage, day: Day.key(), p) } }
    func clearUsage() { pending = [:]; store.update { $0.data.usage = [:] } }
}

@MainActor enum Notify {
    private final class Delegate: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([.banner, .sound]) }
    }
    private static let delegate = Delegate()
    static func start() { UNUserNotificationCenter.current().delegate = delegate }
    static func ask() { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, e in if let e { NSLog("Mensola notifications: %@", e.localizedDescription) } } }
    static func send(_ title: String, _ body: String) {
        let c = UNMutableNotificationContent(); c.title = title; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}

/// The last 30 texts copied. Kept in memory only.
@MainActor @Observable final class Clipboard {
    static let shared = Clipboard()
    var items: [String] = []
    @ObservationIgnored private var seen = -1
    func pause() { seen = -1 }
    func poll() {
        let p = NSPasteboard.general, n = p.changeCount; guard n != seen else { return }
        let first = seen == -1; seen = n; guard !first, !Secret.isMarked(p.types?.map(\.rawValue)) else { return }
        guard let t = p.string(forType: .string), !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, t.count <= 20000 else { return }
        items = Array(([t] + items.filter { $0 != t }).prefix(30))
    }
}
