import AppKit
import SwiftUI

/// Set MENSOLA_DATA to run against another folder, for example while developing.
let customData = ProcessInfo.processInfo.environment["MENSOLA_DATA"]
let dataFolder = customData.map { URL(fileURLWithPath: $0, isDirectory: true) }
    ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Mensola", isDirectory: true)
let store = Store(folder: dataFolder)
let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"

/// The time, except in the pictures for the tests, where it stands still.
var rightNow: Date {
    #if DEBUG
    if let t = Shot.time { return t }
    #endif
    return .now
}

enum Fmt {
    static let locale = Locale(identifier: "en_GB")
    private static var made: [String: DateFormatter] = [:]
    /// Main thread only.
    static func date(_ d: Date, _ pattern: String, _ zone: TimeZone = .current) -> String {
        let k = pattern + zone.identifier
        let f = made[k] ?? { let f = DateFormatter(); f.locale = locale; f.dateFormat = pattern; f.timeZone = zone; made[k] = f; return f }()
        return f.string(from: d)
    }
    static func time(_ d: Date, _ zone: TimeZone = .current) -> String { date(d, "HH:mm", zone) }
    static func day(_ d: Date, now: Date = rightNow) -> String { let n = Day.between(now, d); return n == 0 ? "Today" : n == 1 ? "Tomorrow" : date(d, "EEEE d MMM") }
    static func clock(_ s: Int) -> String { String(format: "%02d:%02d", s / 60, s % 60) }
    static func number(_ n: Double, digits: Int = 2) -> String { n.formatted(.number.locale(locale).precision(.fractionLength(0...digits))) }
    static func short(_ n: Double) -> String { abs(n) >= 1e6 ? String(format: "%.1fM", n / 1e6) : abs(n) >= 1e4 ? String(format: "%.1fk", n / 1e3) : number(n) }
    static func bytes(_ n: Double) -> String { n >= 1e12 ? String(format: "%.1f TB", n / 1e12) : "\(Int((n / 1e9).rounded())) GB" }
    static func spent(_ s: Double) -> String { s >= 3600 ? "\(Int(s / 3600))h \(Int((s.truncatingRemainder(dividingBy: 3600) / 60).rounded()))m" : "\(max(1, Int((s / 60).rounded())))m" }
}

@MainActor func copyText(_ s: String) { let p = NSPasteboard.general; p.clearContents(); p.setString(s, forType: .string) }

@MainActor func openTarget(_ t: String) {
    if t.hasPrefix("/") { NSWorkspace.shared.open(URL(fileURLWithPath: t)) }
    else if let u = URL(string: t), ["http", "https", "mailto"].contains(u.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(u) }
}

/// Runs one of the Mac's own command-line tools and returns what it said.
@discardableResult func run(_ tool: String, _ args: [String]) async -> (ok: Bool, out: String, err: String) {
    await withCheckedContinuation { done in
        DispatchQueue.global(qos: .utility).async {
            let p = Process(), out = Pipe(), err = Pipe()
            p.executableURL = URL(fileURLWithPath: tool); p.arguments = args; p.standardOutput = out; p.standardError = err
            do { try p.run() } catch { done.resume(returning: (false, "", error.localizedDescription)); return }
            let o = out.fileHandleForReading.readDataToEndOfFile(), e = err.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
            done.resume(returning: (p.terminationStatus == 0, String(decoding: o, as: UTF8.self).trimmingCharacters(in: .newlines), String(decoding: e, as: UTF8.self)))
        }
    }
}
