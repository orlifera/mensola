import AppKit

// The window server's private interface: macOS has no public one for Spaces. If these ever go missing, the
// bar still works, and only slides along when you change desktop.
@_silgen_name("_CGSDefaultConnection") private func _CGSDefaultConnection() -> Int32
@_silgen_name("CGSSpaceCreate") private func CGSSpaceCreate(_ c: Int32, _ options: Int32, _ attributes: CFDictionary?) -> UInt64
@_silgen_name("CGSSpaceSetAbsoluteLevel") private func CGSSpaceSetAbsoluteLevel(_ c: Int32, _ space: UInt64, _ level: Int32)
@_silgen_name("CGSShowSpaces") private func CGSShowSpaces(_ c: Int32, _ spaces: CFArray)
@_silgen_name("CGSAddWindowsToSpaces") private func CGSAddWindowsToSpaces(_ c: Int32, _ windows: CFArray, _ spaces: CFArray)
@_silgen_name("CGSCopyManagedDisplaySpaces") private func CGSCopyManagedDisplaySpaces(_ c: Int32) -> Unmanaged<CFArray>?

/// A Space of our own, always shown. A window in it stands still while macOS slides from one desktop to the next,
/// instead of riding along with the desktop it was on.
@MainActor enum FixedSpace {
    private static let space: UInt64 = {
        let c = _CGSDefaultConnection(), s = CGSSpaceCreate(c, 1, nil); guard s != 0 else { return 0 }
        CGSSpaceSetAbsoluteLevel(c, s, 0); CGSShowSpaces(c, [NSNumber(value: s)] as CFArray); return s
    }()
    static func pin(_ w: NSWindow) { if space != 0 { CGSAddWindowsToSpaces(_CGSDefaultConnection(), [NSNumber(value: w.windowNumber)] as CFArray, [NSNumber(value: space)] as CFArray) } }
    /// Whether the main display shows a full screen app. A window in the fixed Space is no longer kept off it by macOS.
    static var fullScreen: Bool {
        guard let raw = CGSCopyManagedDisplaySpaces(_CGSDefaultConnection())?.takeRetainedValue() as? [[String: Any]] else { return false }
        let id = (NSScreen.screens.first?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).flatMap { CGDisplayCreateUUIDFromDisplayID($0.uint32Value) }.flatMap { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String? }
        let mine = raw.first { $0["Display Identifier"] as? String == id } ?? raw.first
        return ((mine?["Current Space"] as? [String: Any])?["type"] as? NSNumber)?.intValue == 4
    }
}
