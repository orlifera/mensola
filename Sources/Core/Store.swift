import Foundation
import Observation

/// Everything the app remembers: one JSON file in its own data folder.
/// `mensola.json` belongs to the first version of the app. It is read once and never written.
@Observable final class Store {
    private(set) var state: AppState
    @ObservationIgnored let folder: URL
    @ObservationIgnored var onChange: [() -> Void] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private(set) var lastSaveError: String?
    private var file: URL { folder.appendingPathComponent("state.json") }

    init(folder: URL) {
        self.folder = folder
        let own = folder.appendingPathComponent("state.json"), old = folder.appendingPathComponent("mensola.json")
        let saved = Store.read(own)
        state = saved ?? Store.read(old) ?? AppState()
        if saved == nil { flush() } // an import counts from the first start, not from the first change
    }
    private static func read(_ url: URL) -> AppState? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        if let s = try? JSONDecoder().decode(AppState.self, from: d) { return s }
        let copy = url.appendingPathExtension("damaged")
        try? FileManager.default.removeItem(at: copy); try? FileManager.default.copyItem(at: url, to: copy)
        return nil
    }

    func update(_ change: (inout AppState) -> Void) {
        var s = state; change(&s); guard s != state else { return }
        state = s; onChange.forEach { $0() }
        timer?.invalidate()
        let t = Timer(timeInterval: 0.4, repeats: false) { [weak self] _ in self?.flush() }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    func flush() {
        timer?.invalidate(); timer = nil
        do {
            let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let fm = FileManager.default; try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try e.encode(state).write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path); lastSaveError = nil
        } catch { lastSaveError = error.localizedDescription; NSLog("Mensola could not save: %@", error.localizedDescription) }
    }

    var profile: Profile { state.profile }
    func widget(_ id: String) -> WidgetItem? { state.profiles.lazy.flatMap(\.widgets).first { $0.id == id } }
    func uses(_ type: String) -> Bool { profile.widgets.contains { $0.type == type } }
    func edit(_ id: String, _ change: (inout WidgetItem) -> Void) {
        update { s in for p in s.profiles.indices { if let i = s.profiles[p].widgets.firstIndex(where: { $0.id == id }) { change(&s.profiles[p].widgets[i]); return } } }
    }
    func set(_ id: String, _ values: [String: JSON]) { edit(id) { w in for (k, v) in values { w.cfg[k] = v } } }
    func add(_ type: String) { update { $0.profiles[$0.profileIndex].widgets.append(WidgetItem(type)) } }
    func remove(_ id: String) { update { $0.profiles[$0.profileIndex].widgets.removeAll { $0.id == id } } }
    /// Puts a tile next to another one. Works by id, so tiles we cannot draw never shift the result.
    func arrange(_ id: String, beside other: String, after: Bool) {
        guard id != other else { return }
        update { s in
            let p = s.profileIndex; guard let i = s.profiles[p].widgets.firstIndex(where: { $0.id == id }) else { return }
            var list = s.profiles[p].widgets; let x = list.remove(at: i)
            guard let j = list.firstIndex(where: { $0.id == other }) else { return }
            list.insert(x, at: after ? j + 1 : j); s.profiles[p].widgets = list
        }
    }
    func deleteProfile(_ id: String) {
        update { s in guard s.profiles.count > 1 else { return }; s.profiles.removeAll { $0.id == id }; if s.active == id { s.active = s.profiles[0].id } }
    }
}
