// A colourful window for scripts/screenshots.sh, so that the glass has something to show and nothing private gets in.
//   backdrop x y width height   (points, from the top left of the main display)
import AppKit
import SwiftUI

struct Scene: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.10, green: 0.11, blue: 0.30), Color(red: 0.05, green: 0.30, blue: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
                blob(.orange, 0.42).position(x: w * 0.14, y: h * 0.12); blob(.pink, 0.40).position(x: w * 0.40, y: h * 0.42)
                blob(.teal, 0.46).position(x: w * 0.68, y: h * 0.06); blob(.indigo, 0.50).position(x: w * 0.92, y: h * 0.60); blob(.blue, 0.40).position(x: w * 0.10, y: h * 0.90)
            }.frame(width: w, height: h).clipped()
        }.ignoresSafeArea()
    }
    private func blob(_ c: Color, _ size: CGFloat) -> some View { Circle().fill(c.opacity(0.75)).frame(width: 900 * size, height: 900 * size).blur(radius: 90) }
}
let a = CommandLine.arguments.dropFirst().compactMap(Double.init), top = NSScreen.screens[0].frame.maxY
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let w = NSPanel(contentRect: CGRect(x: a[0], y: top - a[1] - a[3], width: a[2], height: a[3]), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
w.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1); w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; w.hidesOnDeactivate = false
w.contentView = NSHostingView(rootView: Scene()); w.orderFrontRegardless()
DispatchQueue.main.asyncAfter(deadline: .now() + 120) { exit(0) } // never left behind
app.run()
