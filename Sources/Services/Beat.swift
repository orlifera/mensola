import AppKit
import Observation

/// Counts up on every whole minute or second, for as long as a view holds on to it. A timer of our own: SwiftUI's
/// TimelineView can stop for good in a window that is always there, after a switch to another desktop.
@MainActor @Observable final class Beat {
    private(set) var count = 0
    @ObservationIgnored private let seconds: TimeInterval
    @ObservationIgnored private var timer: Timer?
    private struct Held { weak var beat: Beat? }
    private static var all: [TimeInterval: Held] = [:]
    private static var watching = false

    /// One beat per interval, shared by every view that needs it.
    static func every(_ s: TimeInterval) -> Beat {
        if let b = all[s]?.beat { return b }
        watch(); let b = Beat(s); all[s] = Held(beat: b); return b
    }
    private init(_ s: TimeInterval) { seconds = s; wait() }

    private func tick() { count += 1; wait() }
    private func wait() {
        timer?.invalidate()
        // Weak, so the timer ends together with the last view.
        let t = Timer(fire: Date.now.next(every: seconds), interval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    /// Moments when the time on show can be wrong.
    private static func watch() {
        guard !watching else { return }; watching = true
        func on(_ c: NotificationCenter, _ names: [Notification.Name]) { for n in names { c.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { all.values.forEach { $0.beat?.tick() } } } } }
        on(.default, [.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged])
        on(NSWorkspace.shared.notificationCenter, [NSWorkspace.didWakeNotification, NSWorkspace.activeSpaceDidChangeNotification])
    }
}
