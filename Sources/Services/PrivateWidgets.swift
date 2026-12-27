import SwiftUI

/// The widget codes added on this Mac. Without a code there is no trace of the widget anywhere in the app.
@MainActor @Observable final class PrivateWidgets {
    static let shared = PrivateWidgets()
    private(set) var list: [PrivateWidget] = []
    @ObservationIgnored private var codes: [String] = []
    @ObservationIgnored private let file = dataFolder.appendingPathComponent("widgets.json")

    init() {
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
        for c in saved { if let w = try? PrivateWidget.read(c), free(w.type) { list.append(w); codes.append(c) } }
    }
    private func free(_ type: String) -> Bool { !Widgets.builtIn.contains { $0.type == type } && !list.contains { $0.type == type } }

    /// Adds the widget a code describes, or replaces an earlier version of it.
    @discardableResult func add(_ code: String) throws -> PrivateWidget {
        let w = try PrivateWidget.read(code)
        if let i = list.firstIndex(where: { $0.type == w.type }) { list[i] = w; codes[i] = code }
        else { guard free(w.type), list.count < 12 else { throw Problem("That widget code cannot be added") }; list.append(w); codes.append(code) }
        save(); return w
    }
    /// Its tiles go too, but come back in place when the code is added again.
    func remove(_ type: String) { Shelf.shared.bars.values.forEach { $0.closeCard() }; if let i = list.firstIndex(where: { $0.type == type }) { list.remove(at: i); codes.remove(at: i); save() } }
    private func save() {
        try? FileManager.default.createDirectory(at: dataFolder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(codes).write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
