import AppKit
import SwiftUI

// Now playing, File tray, System, Quick controls, Clipboard, Colour picker, Calculator.

@MainActor enum MediaWidget {
    static let info = WidgetInfo(type: "media", name: "Now playing", about: "Controls for Spotify and Music", tone: 4, symbol: "music.note", hasControls: true, face: { _, _ in AnyView(MediaFace()) }, card: { _, _ in AnyView(MediaCard()) })
}
private struct Cover: View { let url: URL; var body: some View { AsyncImage(url: url) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: { Color.primary.opacity(0.1) }.accessibilityHidden(true) } }
private struct MediaFace: View {
    @Environment(\.look) private var look
    var body: some View {
        let k = look.scale
        if let t = NowPlaying.shared.track {
            let buttons = HStack(spacing: 2 * k) { button("backward.fill", "Previous track", "previous track"); button(t.playing ? "pause.fill" : "play.fill", t.playing ? "Pause" : "Play", "playpause"); button("forward.fill", "Next track", "next track") }
            let words = VStack(alignment: .leading, spacing: 1) { Text(t.title).font(.system(size: 13 * k, weight: .semibold)); Text(t.artist).font(.system(size: 11.5 * k)).opacity(0.82) }
            Group {
                if look.compact { buttons }
                else if look.side { VStack(alignment: .leading) { words; buttons } }
                else { HStack(spacing: 8 * k) { if let c = t.cover { Cover(url: c).frame(width: 44 * k, height: 44 * k).clipShape(RoundedRectangle(cornerRadius: 8 * k, style: .continuous)) }; words; Spacer(minLength: 0); buttons } }
            }.frame(maxHeight: look.side ? nil : .infinity)
        } else { TileIcon("play.fill"); Sub("Nothing playing") }
    }
    private func button(_ symbol: String, _ label: String, _ verb: String) -> some View {
        Button { NowPlaying.shared.tell(verb) } label: { Image(systemName: symbol).font(.system(size: 13 * look.scale)).frame(width: 24 * look.scale, height: 24 * look.scale).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(label)
    }
}
private struct MediaCard: View {
    var body: some View {
        let p = NowPlaying.shared
        Card {
            if let t = p.track {
                if let c = t.cover { Cover(url: c).frame(width: 284, height: 284).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                Text(t.title).font(.headline); Hint("\(t.artist), in \(t.app)")
            } else if p.denied { Hint("macOS is not letting Mensola talk to the player. Allow it in System Settings > Privacy & Security > Automation."); Button("Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!) } }
            else { Hint("Start something in Spotify or Music and it shows up here. macOS asks once if Mensola may control the player.") }
        }
    }
}

@MainActor enum FilesWidget {
    static let info = WidgetInfo(type: "files", name: "File tray", about: "Drop files here, drag them out later", tone: 3, symbol: "tray", drop: { _, urls in
        store.update { s in s.data.files = Array((s.data.files + urls.map(\.path).filter { !s.data.files.contains($0) }).suffix(50)) }
    }, face: { _, _ in let n = store.state.data.files.count; return AnyView(Group { HStack(spacing: 6) { TileIcon("tray"); Big("\(n)") }; Sub(n > 0 ? "in the tray" : "Drop files") }) }, card: { _, _ in AnyView(FilesCard()) })
}
private struct FilesCard: View {
    var body: some View {
        let files = store.state.data.files
        Card {
            if files.isEmpty { Hint("Drop files on the tile to park them. The originals stay where they are.") }
            ForEach(files, id: \.self) { f in
                let there = FileManager.default.fileExists(atPath: f), name = (f as NSString).lastPathComponent
                HStack {
                    HStack { Image(nsImage: AppIcons.of(f)).resizable().frame(width: 24, height: 24); VStack(alignment: .leading) { Text(name).lineLimit(1).truncationMode(.middle); if !there { Text("Moved or deleted").font(.system(size: 11)).foregroundStyle(.secondary) } }; Spacer() }
                        .contentShape(Rectangle()).onTapGesture { openTarget(f) }.onDrag { NSItemProvider(contentsOf: URL(fileURLWithPath: f)) ?? NSItemProvider() }
                        .help("Drag out, or click to open").accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { openTarget(f) }
                    IconButton("xmark", "Take \(name) out of the tray") { store.update { $0.data.files.removeAll { $0 == f } } }
                }
            }
            if !files.isEmpty { Button("Empty tray") { store.update { $0.data.files = [] } } }
        }
    }
}

@MainActor enum SystemWidget { static let info = WidgetInfo(type: "system", name: "System", about: "Processor, memory, disk and battery", tone: 4, symbol: "cpu", face: { _, _ in AnyView(SystemFace()) }, card: { _, _ in AnyView(SystemCard()) }) }
private struct SystemFace: View {
    @Environment(\.look) private var look
    var body: some View {
        if let s = SystemStats.shared.now { VStack(alignment: .leading, spacing: 4 * look.scale) { meter("CPU", s.cpu); meter("Mem", s.memory); if let b = s.battery { meter("Bat", b.percent) } }.frame(maxHeight: look.side ? nil : .infinity) } else { Sub("Reading…") }
    }
    private func meter(_ name: String, _ v: Int) -> some View {
        let k = look.scale, w = (look.size == "wide" ? 110 : look.compact ? 30 : look.side ? 48 : 46) * k
        return HStack(spacing: 5 * k) {
            Text(name).frame(width: 26 * k, alignment: .leading)
            Capsule().fill(look.tone.text.opacity(0.16)).frame(width: w, height: 6 * k).overlay(alignment: .leading) { Capsule().fill(look.tone.accent).frame(width: max(2, w * CGFloat(v) / 100)) }
            if !look.compact && !look.side { Text("\(v)%").monospacedDigit().frame(width: 34 * k, alignment: .trailing) }
        }.font(.system(size: 11 * k)).accessibilityElement().accessibilityLabel("\(name) \(v)%")
    }
}
private struct SystemCard: View {
    var body: some View {
        if let s = SystemStats.shared.now {
            Card {
                Row("Processor", "\(s.cpu)%"); Row("Memory in use", String(format: "%.1f of %.0f GB", s.used / 1_073_741_824, s.total / 1_073_741_824))
                if let d = s.disk { Row("Disk free", "\(Fmt.bytes(d.free)) of \(Fmt.bytes(d.total))") }
                if let b = s.battery { Row("Battery", "\(b.percent)%\(b.plugged ? ", plugged in" : "")") }
                Row("On for", "\(Int(s.uptime) / 86400)d \(Int(s.uptime) % 86400 / 3600)h")
            }
        }
    }
}

@MainActor enum ControlsWidget {
    static let info = WidgetInfo(type: "controls", name: "Quick controls", about: "Volume, dark mode, stay awake, screenshot", tone: 2, symbol: "switch.2",
        face: { _, _ in let on = Controls.shared.awake; return AnyView(Group { HStack { TileIcon("switch.2"); if on { TileIcon("cup.and.saucer") } }; Sub(on ? "Staying awake" : "Controls") }) }, card: { _, _ in AnyView(ControlsCard()) })
}
private struct ControlsCard: View {
    @Environment(\.closeCard) private var close
    @State private var volume: Double?
    @State private var note = ""
    var body: some View {
        let c = Controls.shared
        Card {
            HStack { Image(systemName: "speaker.wave.2").accessibilityHidden(true); Slider(value: Binding(get: { volume ?? 0 }, set: { volume = $0; Volume.set($0) }), in: 0...1) { Text("Volume") }.labelsHidden().disabled(volume == nil) }
            if volume == nil { Hint("This output has no volume control of its own.") }
            Toggle(isOn: Binding(get: { c.awake }, set: { c.setAwake($0) })) { Label("Keep the Mac awake", systemImage: "cup.and.saucer").frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(.switch)
            HStack {
                Button { Task { if let e = await c.toggleDark() { note = e } } } label: { Label("Light or dark", systemImage: "moon") }
                Button { close(); c.screenshot() } label: { Label("Screenshot", systemImage: "camera.viewfinder") }
            }
            Button { c.displayOff() } label: { Label("Screen off", systemImage: "power") }
            Hint(note.isEmpty ? "Screenshots go to the clipboard. macOS asks for permission the first time." : note)
        }.onAppear { volume = Volume.get() }
    }
}

@MainActor enum ClipboardWidget {
    static let info = WidgetInfo(type: "clipboard", name: "Clipboard", about: "The last 30 things you copied", tone: 5, symbol: "doc.on.clipboard",
        face: { _, _ in let c = Clipboard.shared.items; return AnyView(Group { HStack(spacing: 6) { TileIcon("doc.on.clipboard"); Big("\(c.count)") }; Sub(c.first.map(line) ?? "Copy something") }) }, card: { _, _ in AnyView(ClipboardCard()) })
    static func line(_ s: String) -> String { String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)).replacingOccurrences(of: "\n", with: " ") }
}
private struct ClipboardCard: View {
    @Environment(\.closeCard) private var close
    var body: some View {
        let items = Clipboard.shared.items
        Card {
            if items.isEmpty { Hint("Copied text collects here. Click an entry to copy it again.") }
            ForEach(items, id: \.self) { t in Button { copyText(t); close() } label: { Text(ClipboardWidget.line(t)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3).contentShape(Rectangle()) }.buttonStyle(.plain) }
            if !items.isEmpty { Button("Clear") { Clipboard.shared.items = [] } }
            Hint("Forgotten when you quit. Text that password managers mark as secret is skipped.")
        }
    }
}

@MainActor enum ColorWidget {
    static let info = WidgetInfo(type: "color", name: "Colour picker", about: "Pick any colour on screen and copy it", tone: 5, symbol: "eyedropper", face: { _, _ in
        let c = store.state.data.colors
        return AnyView(Group { HStack(spacing: 4) { ForEach(c.isEmpty ? ["#007AFF", "#FF9F0A", "#FF453A"] : Array(c.prefix(3)), id: \.self) { Swatch(hex: $0) } }.accessibilityHidden(true); Sub(c.first ?? "Pick a colour") })
    }, card: { _, _ in AnyView(ColorCard()) })
}
private struct Swatch: View { let hex: String; @Environment(\.look) private var look; var body: some View { Circle().fill(Theme.hex(hex)).overlay(Circle().strokeBorder(.primary.opacity(0.15))).frame(width: 19 * look.scale, height: 19 * look.scale) } }
private struct ColorCard: View {
    @State private var note = "Click a swatch to copy its hex code."
    var body: some View {
        Card {
            Button("Pick from screen") {
                Shelf.shared.hold += 1; let card = NSApp.keyWindow
                NSColorSampler().show { c in Task { @MainActor in Shelf.shared.hold -= 1; card?.makeKeyAndOrderFront(nil)
                    if let c = c?.usingColorSpace(.sRGB) { add(String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))) } } }
            }.buttonStyle(.borderedProminent)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                ForEach(store.state.data.colors, id: \.self) { h in Button { add(h) } label: { RoundedRectangle(cornerRadius: 7).fill(Theme.hex(h)).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.15))).aspectRatio(1, contentMode: .fit) }.buttonStyle(.plain).help(h).accessibilityLabel("Copy \(h)") }
            }
            Hint(note)
        }
    }
    private func add(_ h: String) { copyText(h); note = h + " copied"; store.update { s in s.data.colors = Array(([h] + s.data.colors.filter { $0 != h }).prefix(24)) } }
}

@MainActor @Observable final class CalculatorAnswer { static let shared = CalculatorAnswer(); var text: String? }
@MainActor enum CalculatorWidget { static let info = WidgetInfo(type: "calc", name: "Calculator", about: "Sums, units and currencies", tone: 1, symbol: "plus.forwardslash.minus", face: { _, _ in AnyView(Group { Big(CalculatorAnswer.shared.text ?? "="); Sub("Calculator") }) }, card: { _, _ in AnyView(CalculatorCard()) }) }
private struct CalculatorCard: View {
    @State private var sum = ""
    @State private var copied = false
    @State private var kind = "Length"
    @State private var amount = "1"
    @State private var from = "m"
    @State private var to = "km"
    @State private var rates: [String: Double] = [:]
    @State private var problem = ""
    @FocusState private var typing: Bool
    private static var kept: (at: Date, rates: [String: Double])?
    var body: some View {
        let answer = try? Calculator.run(sum), names = kind == "Currency" ? rates.keys.sorted { ($0 == "EUR" ? "" : $0) < ($1 == "EUR" ? "" : $1) } : Units.names(kind)
        Card {
            HugeText(sum.trimmingCharacters(in: .whitespaces).isEmpty ? "0" : (answer.map { Fmt.number($0, digits: 8) } ?? "…") + (copied ? " copied" : ""))
            TextField("Sum", text: $sum, prompt: Text("(120 + 35) * 1.22")).textFieldStyle(.roundedBorder).focused($typing).onAppear { typing = true }
                .onChange(of: sum) { copied = false; if let v = try? Calculator.run(sum) { CalculatorAnswer.shared.text = Fmt.short(v) } }
                .onSubmit { if let answer { copyText(answer == answer.rounded() && abs(answer) < 1e15 ? String(Int(answer)) : String(answer)); copied = true }; typing = true }
            Hint("Return copies the result."); Divider()
            HStack { Picker("Kind", selection: $kind) { ForEach(Units.groups.map(\.name) + ["Currency"], id: \.self) { Text($0) } }.labelsHidden(); TextField("Amount", text: $amount).textFieldStyle(.roundedBorder) }
            HStack { Picker("From", selection: $from) { ForEach(names, id: \.self) { Text($0) } }.labelsHidden(); Image(systemName: "arrow.right").accessibilityLabel("to"); Picker("To", selection: $to) { ForEach(names, id: \.self) { Text($0) } }.labelsHidden() }
            Text(problem.isEmpty ? result : problem).fontWeight(.semibold).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }.task(id: kind) { await prepare() }
    }
    private var result: String {
        guard let v = Double(amount.replacingOccurrences(of: ",", with: ".")) else { return "Enter an amount" }
        let r = kind == "Currency" ? rates[from].flatMap { a in rates[to].map { v * $0 / a } } : Units.convert(kind, v, from, to)
        return r.map { "\(Fmt.number(v, digits: 6)) \(from) = \($0.formatted(.number.locale(Fmt.locale).precision(.significantDigits(1...6)))) \(to)" } ?? ""
    }
    private func prepare() async {
        problem = ""
        if kind == "Currency" {
            if let k = Self.kept, Date.now.timeIntervalSince(k.at) < 6 * 3600 { rates = k.rates } else { do { rates = try await Net.rates(); Self.kept = (.now, rates) } catch { if !Task.isCancelled { problem = Problem.say(error) }; return } }
            if rates[from] == nil || rates[to] == nil { from = "EUR"; to = "USD" }
        } else { let n = Units.names(kind); if !n.contains(from) || !n.contains(to) { from = n[0]; to = n[1] } }
    }
}
