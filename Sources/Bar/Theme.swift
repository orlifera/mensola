import AppKit
import SwiftUI

struct Tone { var fill: Color, text: Color, accent: Color }

/// Colours. Each widget has one accent from the system palette: blue, orange, red, green, indigo, grey.
enum Theme {
    static let all = [("system", "System"), ("light", "Light"), ("dark", "Dark"), ("vivid", "Vivid")]
    static let barRadius: CGFloat = 21
    /// Glass draws its own bright edge, so the hairline is only for the classic blur or when more contrast is asked for.
    static var hairline: Double {
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast { return 0.6 }
        if #available(macOS 26, *) { return 0 }
        return 0.14
    }
    static var appearance: NSAppearance? {
        switch store.state.theme { case "light": NSAppearance(named: .aqua); case "dark", "vivid": NSAppearance(named: .darkAqua); default: nil }
    }
    private static let accents: [Color] = [.blue, .orange, .red, .green, .indigo, .gray]
    private static let vivid: [Tone] = [
        Tone(fill: hex(0x0A6CFF), text: .white, accent: .white), Tone(fill: hex(0xFFB020), text: hex(0x2B1A00), accent: hex(0x2B1A00)), Tone(fill: hex(0xFF5A4F), text: hex(0x2A0300), accent: hex(0x2A0300)),
        Tone(fill: hex(0x30C760), text: hex(0x04260F), accent: hex(0x04260F)), Tone(fill: hex(0x5E5CE6), text: .white, accent: .white), Tone(fill: hex(0x3A3A3C), text: .white, accent: .white)]
    static func tone(_ i: Int, _ scheme: ColorScheme, theme: String = store.state.theme) -> Tone {
        if theme == "vivid" { return vivid[i] }
        let solid = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        return scheme == .dark ? Tone(fill: solid ? hex(0x2C2C2E) : .white.opacity(0.1), text: .white, accent: accents[i]) : Tone(fill: .white.opacity(solid ? 1 : 0.72), text: .black.opacity(0.88), accent: accents[i])
    }
    static func hex(_ v: UInt32) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    static func hex(_ s: String) -> Color { hex(UInt32(s.dropFirst(), radix: 16) ?? 0) }
}
