import AppKit
import ServiceManagement
import SwiftUI

@MainActor @Observable final class SettingsWindow {
    static let shared = SettingsWindow()
    var page: String? = "Widgets"
    /// The launcher whose apps are being edited.
    var launcher: String?
    @ObservationIgnored private var window: NSWindow?
    static func editLauncher(_ id: String) { show("Widgets"); shared.launcher = id }
    static func show(_ page: String? = nil) {
        if let page { shared.page = page }
        let w = shared.window ?? {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 780, height: 600), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Mensola settings"; w.isReleasedWhenClosed = false; w.contentMinSize = CGSize(width: 660, height: 440); w.contentViewController = NSHostingController(rootView: SettingsView()); w.setContentSize(CGSize(width: 780, height: 600)); w.center(); shared.window = w; return w
        }()
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
}

private func setting<T>(_ key: WritableKeyPath<AppState, T>) -> Binding<T> { Binding(get: { store.state[keyPath: key] }, set: { v in store.update { $0[keyPath: key] = v } }) }

struct SettingsView: View {
    private let pages = [("Widgets", "square.grid.2x2"), ("Look", "paintpalette"), ("Position", "dock.rectangle"), ("GitHub", "arrow.triangle.pull"), ("Supabase", "cylinder.split.1x2"), ("About", "info.circle")]
    var body: some View {
        @Bindable var model = SettingsWindow.shared
        NavigationSplitView {
            List(pages, id: \.0, selection: $model.page) { p in Label(p.0, systemImage: p.1) }.navigationSplitViewColumnWidth(180)
        } detail: {
            SettingsPage(name: model.page ?? "Widgets").navigationTitle(model.page ?? "Widgets")
        }
        .sheet(isPresented: Binding(get: { model.launcher.flatMap(store.widget) != nil }, set: { if !$0 { model.launcher = nil } })) {
            if let id = model.launcher { LauncherEditor(id: id) { model.launcher = nil } }
        }
        .environment(\.locale, Fmt.locale)
    }
}

struct SettingsPage: View {
    let name: String
    var body: some View {
        Group { switch name { case "Look": LookPage(); case "Position": PositionPage(); case "GitHub": GitHubPage(); case "Supabase": SupabasePage(); case "About": AboutPage(); default: WidgetsPage() } }.formStyle(.grouped)
    }
}

private struct WidgetsPage: View {
    @State private var deleting = false
    @State private var code = ""
    @State private var codeNote = ""
    var body: some View {
        let p = store.profile, items = p.widgets.filter { Widgets.info($0.type) != nil }
        Form {
            Section {
                Picker("Profile", selection: setting(\.active)) { ForEach(store.state.profiles) { Text($0.name).tag($0.id) } }
                TextField("Name", text: Binding(get: { p.name }, set: { v in store.update { $0.profiles[$0.profileIndex].name = v } }))
                HStack {
                    Button("New profile") { let n = Profile(name: "New profile", widgets: []); store.update { $0.profiles.append(n); $0.active = n.id } }
                    if store.state.profiles.count > 1 { Button("Delete profile…", role: .destructive) { deleting = true }.confirmationDialog("Delete the profile \(p.name)?", isPresented: $deleting) { Button("Delete", role: .destructive) { store.deleteProfile(p.id) } } message: { Text("Its widgets and their settings go with it.") } }
                }
            } footer: { Text("Each profile is its own bar. Drag the rows below to rearrange it, or right-click the bar and choose Edit bar to drag the tiles themselves. Right-click a tile for its size.") }
            Section("On the bar") {
                if items.isEmpty { Text("This bar is empty. Add something below.").foregroundStyle(.secondary) }
                List {
                    ForEach(items) { w in if let info = Widgets.info(w.type) {
                        HStack { Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).accessibilityHidden(true); Label(info.name, systemImage: info.symbol); Spacer()
                            if let edit = info.edit { Button("Edit apps…") { edit(w.id) } }
                            if !info.noSize { SizePicker(item: w).labelsHidden().frame(width: 110).accessibilityLabel("Size of \(info.name)") }
                            IconButton("xmark", "Remove \(info.name)") { store.remove(w.id) } }
                            .accessibilityAction(named: "Move earlier") { store.step(w.id, -1) }.accessibilityAction(named: "Move later") { store.step(w.id, 1) } }
                    }.onMove { from, to in
                        guard let i = from.first, to != i, to != i + 1 else { return }
                        if to < items.count { store.arrange(items[i].id, beside: items[to].id, after: false) } else { store.arrange(items[i].id, beside: items[items.count - 1].id, after: true) }
                    }
                }
            }
            Section("Add a widget") {
                ForEach(Widgets.all, id: \.type) { info in
                    HStack { Label { VStack(alignment: .leading) { Text(info.name); Text(info.about).font(.caption).foregroundStyle(.secondary) } } icon: { Image(systemName: info.symbol) }; Spacer(); Button("Add") { store.add(info.type) }.accessibilityLabel("Add \(info.name)") }
                }
            }
            Section {
                HStack { SecureField("Widget code", text: $code, prompt: Text(verbatim: "mensola1.…")).onSubmit(addCode); Button("Add", action: addCode).disabled(code.isEmpty).accessibilityLabel("Add widget code") }
                if !codeNote.isEmpty { Text(codeNote).foregroundStyle(.secondary) }
                ForEach(PrivateWidgets.shared.list, id: \.type) { w in HStack { Label(w.name, systemImage: w.symbol ?? "lock"); Spacer(); Button("Remove") { PrivateWidgets.shared.remove(w.type); codeNote = "" }.accessibilityLabel("Remove \(w.name)") } }
            } header: { Text("Private widgets") } footer: { Text("Someone who made a widget for you can share it as a code. It counts rows in your own Supabase project and can do nothing else.") }
        }
    }
    private func addCode() {
        do { let w = try PrivateWidgets.shared.add(code); code = ""; codeNote = "\(w.name) is in the list above." } catch { codeNote = Problem.say(error) }
    }
}

private struct LookPage: View {
    var body: some View {
        Form {
            Section {
                Picker("Theme", selection: setting(\.theme)) { ForEach(Theme.all, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.segmented)
                Picker("Size", selection: setting(\.size)) { Text("Small").tag(0.85); Text("Medium").tag(1.0); Text("Large").tag(1.2); Text("Extra large").tag(1.4) }.pickerStyle(.segmented)
            } footer: { Text("System follows the light or dark setting of your Mac. Vivid gives every tile its own colour.") }
        }
    }
}

private struct PositionPage: View {
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var note = ""
    @State private var gap = 0
    private let room = RectangleGap.shared
    var body: some View {
        Form {
            Section {
                Picker("Screen edge", selection: setting(\.edge)) { ForEach(Edge.allCases, id: \.self) { Text($0.rawValue.capitalized) } }.pickerStyle(.segmented)
                Picker("Along the edge", selection: setting(\.align)) { Text("Start").tag(Align.start); Text("Centre").tag(Align.center); Text("End").tag(Align.end) }.pickerStyle(.segmented)
                Picker("Display", selection: setting(\.display)) {
                    Text("Main display").tag("primary"); Text("Every display").tag("all"); ForEach(NSScreen.screens, id: \.id) { Text($0.localizedName).tag(String($0.id)) }
                    let d = store.state.display; if d != "primary", d != "all", !NSScreen.screens.contains(where: { String($0.id) == d }) { Text("Disconnected display").tag(d) }
                }
            } footer: { Text("The bar always leaves room for the Dock and the menu bar.") }
            Section {
                Toggle("Slide away until the pointer touches the edge", isOn: setting(\.autohide))
                Toggle("Hide while an app is in full screen", isOn: setting(\.fullscreenHide))
                Toggle("Open at login", isOn: Binding(get: { login }, set: { on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; note = "" } catch { note = error.localizedDescription }
                    login = SMAppService.mainApp.status == .enabled; if SMAppService.mainApp.status == .requiresApproval { note = "Allow Mensola in System Settings > General > Login Items." }
                }))
                if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
            }
            Section {
                if room.installed {
                    Toggle("Match the bar's size", isOn: Binding(get: { room.follows }, set: { room.follow($0); gap = room.current }))
                    LabeledContent(store.state.edge.isSide ? "Width to leave" : "Height to leave") {
                        if room.follows { Text("\(room.fitting) points") } else {
                            HStack(spacing: 6) {
                                TextField("Points", value: $gap, format: .number.grouping(.never)).labelsHidden().multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).frame(width: 60).onSubmit { apply() }
                                Stepper("Points", value: $gap, in: RectangleGap.range).labelsHidden(); Text("points").foregroundStyle(.secondary)
                            }
                        }
                    }
                    HStack {
                        if !room.follows { Button("Set and restart Rectangle") { apply() } }
                        Button("Undo") { room.undo(); gap = room.current }
                    }
                    if !room.note.isEmpty { Text(room.note).foregroundStyle(.secondary) }
                }
                else { Text("macOS does not let an app reserve screen space, so maximised windows can sit under the bar. If you use Rectangle to arrange windows, Mensola can set a matching gap here.").foregroundStyle(.secondary) }
            } header: { Text("Room for the bar") } footer: { if room.installed { Text("Rectangle keeps the windows it arranges this far from the bar's screen edge. It restarts each time the number changes.") } }
        }
        .onAppear { room.refresh(); gap = room.current > 0 ? room.current : room.fitting }
        .onChange(of: store.state.edge) { gap = room.current > 0 ? room.current : room.fitting }
    }
    private func apply() { room.leave(gap); gap = room.current }
}

private struct GitHubPage: View {
    @State private var token = ""
    @State private var note = ""
    @State private var busy = false
    var body: some View {
        let s = GitHubModel.shared.status
        Form {
            if s.signedIn {
                Section { LabeledContent("Connected as", value: s.login); Button("Disconnect") { Task { await GitHubModel.shared.signOut() } } }
                    footer: { Text(s.kept ? "The token is kept in your keychain. To end its access completely, delete it on GitHub too." : "The keychain refused the token, so it lasts until you quit.") }
            } else {
                Section {
                    SecureField("Token", text: $token, prompt: Text(verbatim: "github_pat_…")).onSubmit(go)
                    HStack { Button("Connect", action: go).buttonStyle(.borderedProminent).disabled(busy || token.isEmpty); if busy { ProgressView().controlSize(.small) }; Text(note).foregroundStyle(.red) }
                } footer: { Text("The GitHub inbox needs a token. The GitHub repo widget works without one for public repos, and with one for your private repos too. Mensola only reads, and sends the token to api.github.com only.") }
                Section("Get a token") {
                    HStack { VStack(alignment: .leading) { Text("Read-only token"); Text("Give it read access to pull requests, issues, commit statuses and checks. Covers one account or organisation, without notifications.").font(.caption).foregroundStyle(.secondary) }; Spacer(); Button("Create…") { openTarget("https://github.com/settings/personal-access-tokens/new") }.accessibilityLabel("Create a read-only token") }
                    HStack { VStack(alignment: .leading) { Text("Classic token"); Text("Covers everything you can see, with notifications. GitHub also lets this kind write to your repos, so keep it safe.").font(.caption).foregroundStyle(.secondary) }; Spacer(); Button("Create…") { openTarget("https://github.com/settings/tokens/new?description=Mensola&scopes=repo,notifications") }.accessibilityLabel("Create a classic token") }
                }
            }
        }.autocorrectionDisabled()
    }
    private func go() {
        guard !busy else { return }; busy = true; note = ""
        Task { do { try await GitHubModel.shared.signIn(token); token = "" } catch { note = Problem.say(error) }; busy = false }
    }
}

private struct SupabasePage: View {
    @State private var url = ""
    @State private var key = ""
    @State private var email = ""
    @State private var password = ""
    @State private var note = ""
    @State private var busy = false
    var body: some View {
        let s = SupaModel.shared.status
        Form {
            if s.signedIn {
                Section {
                    LabeledContent("Signed in as", value: s.email); LabeledContent("Project", value: s.url.replacingOccurrences(of: "https://", with: ""))
                    Button("Sign out") { Task { await SupaModel.shared.signOut() } }
                } footer: { Text(s.kept ? "The session is kept in your keychain. Your password is not stored." : "The keychain refused the session, so it lasts until you quit. Your password is not stored.") }
            } else {
                Section {
                    TextField("Project address", text: $url, prompt: Text(verbatim: "https://your-project.supabase.co")); TextField("Publishable key", text: $key, prompt: Text("sb_publishable_…")); TextField("Email", text: $email, prompt: Text(verbatim: "you@company.com")).textContentType(.username); SecureField("Password", text: $password).onSubmit(go)
                    HStack { Button("Sign in", action: go).buttonStyle(.borderedProminent).disabled(busy); if busy { ProgressView().controlSize(.small) }; Text(note).foregroundStyle(.red) }
                } footer: { Text("The Supabase widget reads your project with your own login, so it only shows what your account may see. The address and key are in the Supabase dashboard under Project Settings, API.") }
            }
        }.autocorrectionDisabled().onAppear { url = s.url; key = s.key; email = s.email }.onChange(of: s) { _, n in if url.isEmpty { url = n.url; key = n.key; email = n.email } }
    }
    private func go() {
        guard !busy else { return }; busy = true; note = ""
        Task { do { try await SupaModel.shared.signIn(url: url, key: key, email: email, password: password); password = "" } catch { note = Problem.say(error) }; busy = false }
    }
}

private struct AboutPage: View {
    @State private var copied = false
    var body: some View {
        Form {
            Section { LabeledContent("Mensola", value: appVersion); Text("Mensola is Italian for shelf. Press Control + Option + M anywhere to show or hide it, and right-click a tile to move or remove it.") }
            Section("Your data") { Text("Everything is kept in one file on this Mac. There is no account and no tracking. Weather comes from Open-Meteo and exchange rates from Frankfurter. GitHub, Supabase, calendars and live numbers use the accounts and addresses you add. Each is only contacted while you use that widget."); Button("Show in Finder") { store.flush(); NSWorkspace.shared.activateFileViewerSelecting([dataFolder.appendingPathComponent("state.json")]) } }
            Section { Button(copied ? "Copied" : "Copy diagnostics") { copyText(Diagnostics.text()); copied = true } } header: { Text("If something misbehaves") } footer: { Text("Copies a short technical report about the bar, your displays and full screen detection. It has none of your content.") }
        }
    }
}
@MainActor enum Diagnostics {
    static func text() -> String {
        let s = store.state, o = NSApp.currentSystemPresentationOptions.rawValue
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return (["Mensola \(appVersion) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(arch)", "settings: edge \(s.edge.rawValue), align \(s.align.rawValue), size \(s.size), display \(s.display), slide away \(s.autohide), hide in full screen \(s.fullscreenHide)",
            "hidden by me: \(Shelf.shared.hiddenByUser) · full screen now: \(Shelf.shared.fullScreen) · presentation options: \(o)", "last save: \(store.lastSaveError ?? "fine")"]
            + NSScreen.screens.map { "display \($0.id): \($0.frame) usable \($0.visibleFrame) scale \($0.backingScaleFactor)" }
            + Shelf.shared.bars.values.map { "bar on \($0.display): \($0.panel.frame) visible \($0.panel.isVisible) on this space \($0.panel.isOnActiveSpace) level \($0.panel.level.rawValue) behaviour \($0.panel.collectionBehavior.rawValue) away \($0.away)" }).joined(separator: "\n")
    }
}
