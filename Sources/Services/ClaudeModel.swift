import AppKit
import Observation

/// The Claude Code sessions that are open on this Mac. Reads the files and never changes them.
@MainActor @Observable final class ClaudeModel {
    static let shared = ClaudeModel()
    private(set) var sessions: [ClaudeSession] = []
    /// False when nothing on this Mac records sessions.
    private(set) var recorded = false
    /// Moves on when the sessions change and twice a minute, for "5 min" in the card.
    private(set) var now = Date.now
    @ObservationIgnored private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Grafite/Claude", isDirectory: true)
    @ObservationIgnored private var timer: Timer?

    /// Starts with the first tile that asks, and then keeps looking.
    private init() {
        #if DEBUG
        if Shot.time != nil { return }
        #endif
        refresh()
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }; t.tolerance = 1; RunLoop.main.add(t, forMode: .common); timer = t
    }
    private func refresh() {
        let all = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        if (all != nil) != recorded { recorded = all != nil }
        // A file can outlive its session, for example after a crash: the process tells.
        let live = Claude.sorted((all ?? []).filter { $0.pathExtension == "json" }.prefix(64).compactMap { (try? Data(contentsOf: $0)).flatMap(ClaudeSession.parse) }.filter { kill($0.pid, 0) == 0 || errno == EPERM })
        if live != sessions { sessions = live; now = .now } else if !live.isEmpty, Date.now.timeIntervalSince(now) >= 30 { now = .now }
    }
    /// Brings forward the app the session runs in.
    func show(_ s: ClaudeSession) { if let id = s.app { NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.activate() } }
}
