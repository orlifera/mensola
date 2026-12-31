import AppKit
import SwiftUI

/// While this is on, tiles can be dragged to a new place and do nothing else. Not saved.
@MainActor @Observable final class EditMode {
    static let shared = EditMode()
    private(set) var on = false
    func set(_ v: Bool) { guard v != on else { return }; on = v; Shelf.shared.bars.values.forEach { $0.closeCard() }; Shelf.shared.pointerMoved() }
}

/// All the bars, one per chosen display, and the reasons they may be out of sight.
@MainActor final class Shelf {
    static let shared = Shelf()
    private(set) var bars: [CGDirectDisplayID: BarController] = [:]
    private(set) var hiddenByUser = false, fullScreen = false
    /// Above zero while a system panel (file chooser, colour loupe) is open on the card's behalf.
    var hold = 0
    private var watch: NSKeyValueObservation?, monitors: [Any] = [], layout = ""

    var hidden: Bool { hiddenByUser || (fullScreen && store.state.fullscreenHide) }

    func start() {
        layout = Self.signature(); rebuild(); trackMouse()
        store.onChange.append { [weak self] in
            guard let self else { return }
            let s = Self.signature(); if s != self.layout { self.layout = s; self.rebuild(); self.trackMouse() }
            self.refresh()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Shelf.shared.rebuild() } }
        watch = NSApp.observe(\.currentSystemPresentationOptions) { _, _ in DispatchQueue.main.async { Shelf.shared.checkFullScreen() } }
        for n in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated {
                Shelf.shared.checkFullScreen()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { Shelf.shared.checkFullScreen() } // the options can settle after the animation
            } }
        }
        checkFullScreen()
    }
    private static func signature() -> String { let s = store.state; return "\(s.edge) \(s.align) \(s.display) \(s.size) \(s.autohide) \(s.theme)" }

    func checkFullScreen() {
        // A bar in the fixed Space is no longer kept off a full screen Space by macOS, so the Space itself is asked too.
        let on = FullScreen.isOn(NSApp.currentSystemPresentationOptions.rawValue) || FixedSpace.fullScreen
        if on != fullScreen { fullScreen = on; refresh() }
    }
    func toggle() { hiddenByUser.toggle(); if !hiddenByUser { bars.values.forEach { $0.away = false } }; refresh() }
    func refresh() { if hidden { EditMode.shared.set(false) }; bars.values.forEach { $0.apply() } }

    func rebuild() {
        let all = NSScreen.screens, want = store.state.display
        // The screen that holds the menu bar comes first; `NSScreen.main` is the one with keyboard focus.
        let targets = want == "all" ? all : [all.first { String($0.id) == want } ?? all.first].compactMap { $0 }
        for (id, b) in bars where !targets.contains(where: { $0.id == id }) { b.destroy(); bars[id] = nil }
        for s in targets { if let b = bars[s.id] { b.place() } else { bars[s.id] = BarController(display: s.id) } }
        refresh()
    }

    // MARK: Slide away

    private func trackMouse() {
        monitors.forEach(NSEvent.removeMonitor); monitors = []
        guard store.state.autohide else { bars.values.forEach { $0.away = false }; return }
        let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: { _ in MainActor.assumeIsolated { Shelf.shared.pointerMoved() } }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: kinds, handler: { e in MainActor.assumeIsolated { Shelf.shared.pointerMoved() }; return e }) { monitors.append(m) }
        pointerMoved()
    }
    func pointerMoved() { guard store.state.autohide, !hidden else { return }; let p = NSEvent.mouseLocation; bars.values.forEach { $0.pointer(at: p) } }
}
extension NSScreen { var id: CGDirectDisplayID { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 } }
