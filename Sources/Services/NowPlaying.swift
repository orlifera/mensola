import AppKit

/// Reads Spotify and Music. Only talks to a player that is already running, so it never launches one.
@MainActor @Observable final class NowPlaying {
    static let shared = NowPlaying()
    struct Track: Equatable { var app: String, title: String, artist: String, playing: Bool, cover: URL? }
    private(set) var track: Track?
    private(set) var denied = false
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var on = false
    private static let players = [("com.spotify.client", "Spotify"), ("com.apple.Music", "Music")]
    private var player: String? { Self.players.first { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.0).isEmpty }?.1 }

    func start() {
        // Both players announce every change, so there is nothing to poll.
        for n in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            DistributedNotificationCenter.default().addObserver(forName: Notification.Name(n), object: nil, queue: .main) { _ in MainActor.assumeIsolated { NowPlaying.shared.refresh() } }
        }
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { note in
                let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
                MainActor.assumeIsolated { if Self.players.contains(where: { $0.0 == id }) { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NowPlaying.shared.refresh() } } }
            }
        }
    }
    func adjust() { let use = store.uses("media"); if use != on { on = use; if use { refresh() } } }
    func refresh() {
        guard on else { return }; if reading { again = true; return }; reading = true
        Task { await read(); reading = false; if again { again = false; refresh() } }
    }
    private func read() async {
        guard let app = player else { track = nil; return }
        let art = app == "Spotify" ? "artwork url of current track" : "\"\""
        let r = await run("/usr/bin/osascript", ["-e", "if application \"\(app)\" is not running then return \"\"", "-e", "tell application \"\(app)\"", "-e", "if player state is stopped then return \"\"",
            "-e", "return (player state as text) & linefeed & (name of current track) & linefeed & (artist of current track) & linefeed & \(art)", "-e", "end tell"])
        denied = !r.ok && r.err.contains("-1743")
        let p = r.out.components(separatedBy: "\n"); guard r.ok, p.count >= 3, !p[1].isEmpty else { track = nil; return }
        let cover = p.count > 3 && p[3].hasPrefix("https:") ? URL(string: p[3]) : nil
        track = Track(app: app, title: p[1], artist: p[2], playing: p[0] == "playing", cover: cover)
    }
    #if DEBUG
    func sample() { track = Track(app: "Music", title: "Low Tide", artist: "The Harbour Lights", playing: true, cover: nil) }
    #endif
    func tell(_ verb: String) {
        guard let app = player else { refresh(); return }
        Task { await run("/usr/bin/osascript", ["-e", "tell application \"\(app)\" to \(verb)"]); refresh() }
    }
}
