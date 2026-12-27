import AppKit

/// The window manager Rectangle has a gap setting for each screen edge, read when it opens. Changed only when asked:
/// once with a number, or, while `follows` is on, whenever the bar's size or edge changes.
@MainActor @Observable final class RectangleGap {
    static let shared = RectangleGap()
    static let range = 0...600
    private static let app = "com.knollsoft.Rectangle"
    /// Runs on test data leave the real Rectangle alone.
    private static let test = customData != nil
    private static let before = "rectangleBefore" + (test ? "Test" : ""), followKey = "rectangleFollows" + (test ? "Test" : "")

    /// Keep the gap matched to the bar.
    private(set) var follows = UserDefaults.standard.bool(forKey: followKey)
    /// What the last change did, for the settings page.
    private(set) var note = ""
    /// The gap Rectangle has now on the bar's edge; 0 without one.
    private(set) var current = 0
    @ObservationIgnored private var wait: Timer?
    @ObservationIgnored private var seen = ""

    var installed: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.app) != nil }
    /// The bar's thickness on this edge (see `BarView`) with its margin on both sides.
    var fitting: Int { Int(((store.state.edge.isSide ? 112 : 78) * store.state.size + Placement.margin * 2).rounded(.up)) }

    func start() {
        seen = signature(); refresh()
        store.onChange.append { [weak self] in
            guard let self else { return }
            let s = self.signature(); guard s != self.seen else { return }; self.seen = s
            self.note = ""; self.refresh(); guard self.follows else { return }
            // Someone trying out sizes should not restart Rectangle at every step.
            self.wait?.invalidate()
            let t = Timer(timeInterval: 0.8, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.match() } }
            RunLoop.main.add(t, forMode: .common); self.wait = t
        }
        match()
    }
    func follow(_ on: Bool) { follows = on; UserDefaults.standard.set(on, forKey: Self.followKey); wait?.invalidate(); if on { match() } else { note = "" } }
    func refresh() { current = gaps?.integer(forKey: key(store.state.edge)) ?? 0 }

    /// Changes only the edge the bar is on, and remembers what was there.
    func leave(_ wanted: Int) {
        putBack()
        let e = store.state.edge, n = min(Self.range.upperBound, max(Self.range.lowerBound, wanted))
        UserDefaults.standard.set([e.rawValue: gaps?.integer(forKey: key(e)) ?? 0], forKey: Self.before); gaps?.set(n, forKey: key(e))
        refresh(); restart(); note = "Set to \(n) points. Arrange a window again to see it."
    }
    func undo() {
        follow(false)
        guard putBack() else { note = "Mensola has not changed anything in Rectangle."; return }
        refresh(); restart(); note = "Rectangle has its earlier gap back."
    }

    private func signature() -> String { "\(store.state.edge) \(store.state.size)" }
    private func match() { refresh(); if follows, installed, current != fitting { leave(fitting) } }
    private var gaps: UserDefaults? { UserDefaults(suiteName: Self.test ? "app.mensola.rectangle-test" : Self.app) }
    private func key(_ e: Edge) -> String { "screenEdgeGap" + e.rawValue.capitalized }
    @discardableResult private func putBack() -> Bool {
        guard let old = UserDefaults.standard.dictionary(forKey: Self.before) as? [String: Int] else { return false }
        for (k, v) in old { if let e = Edge(rawValue: k) { gaps?.set(v, forKey: key(e)) } }
        UserDefaults.standard.removeObject(forKey: Self.before); return true
    }
    private func restart() {
        guard !Self.test, let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.app).first, let url = running.bundleURL else { return }
        running.terminate()
        Task { @MainActor in
            for _ in 0..<50 where !running.isTerminated { try? await Task.sleep(for: .milliseconds(100)) }
            guard running.isTerminated else { return }
            let c = NSWorkspace.OpenConfiguration(); c.activates = false; _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: c)
        }
    }
}
