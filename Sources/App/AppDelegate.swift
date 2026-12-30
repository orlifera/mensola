import AppKit
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var hotKey: HotKey?
    private var stop: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ n: Notification) {
        if customData == nil, let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
            other.activate(); NSApp.terminate(nil); return
        }
        #if DEBUG
        if let p = ProcessInfo.processInfo.environment["MENSOLA_SNAPSHOT"], customData != nil { Snapshot.take(to: p); return }
        #endif
        NSApp.mainMenu = Self.mainMenu()
        // The update script stops the app with a signal. Quit properly, so everything is saved.
        signal(SIGTERM, SIG_IGN); stop = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        stop?.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }; stop?.resume()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(named: "trayTemplate"); image?.isTemplate = true; image?.accessibilityDescription = "Mensola"
        item.button?.image = image; item.button?.toolTip = "Mensola"
        let menu = NSMenu(); menu.delegate = self; item.menu = menu
        Shelf.shared.start(); Background.shared.start(); SupaModel.shared.start(); GitHubModel.shared.refresh(); RectangleGap.shared.start()
        hotKey = HotKey { Shelf.shared.toggle() }
        #if DEBUG
        DebugDriver.start()
        #endif
    }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { SettingsWindow.show(); return false }
    func applicationWillTerminate(_ n: Notification) { Background.shared.saveUsage(); store.flush() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let toggle = menu.addItem(withTitle: Shelf.shared.hiddenByUser ? "Show bar" : "Hide bar", action: #selector(toggleBar), keyEquivalent: "m")
        toggle.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(.separator())
        for p in store.state.profiles {
            let i = menu.addItem(withTitle: p.name, action: #selector(pickProfile), keyEquivalent: ""); i.representedObject = p.id; i.state = p.id == store.state.active ? .on : .off
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Quit Mensola", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        for i in menu.items where i.action != #selector(NSApplication.terminate) { i.target = self }
    }
    @objc private func toggleBar() { Shelf.shared.toggle() }
    @objc private func pickProfile(_ i: NSMenuItem) { if let id = i.representedObject as? String { store.update { $0.active = id } } }
    @objc private func openSettings() { SettingsWindow.show() }

    /// Never on screen for a menu bar app, but it is what makes ⌘C, ⌘V and ⌘Z work in text fields.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let m = NSMenu(title: title); for (t, a, k) in items { m.addItem(withTitle: t, action: a, keyEquivalent: k) }
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""); i.submenu = m; main.addItem(i)
        }
        add("Mensola", [("Quit Mensola", #selector(NSApplication.terminate), "q")])
        add("Edit", [("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"), ("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy), "c"), ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a")])
        add("Window", [("Close", #selector(NSWindow.performClose), "w"), ("Minimise", #selector(NSWindow.performMiniaturize), "m")])
        return main
    }
}
