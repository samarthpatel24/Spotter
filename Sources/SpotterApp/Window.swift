import AppKit
import SwiftUI
import SpotterCore

/// The Spotter window: New spotter, your spotters and Settings down the left; a spotter's form or file beside its live
/// popover on the right. Opened from Spotter's menu, a spotter's right-click menu, or on first run.
@MainActor @Observable final class WindowModel {
    enum Pane: String, CaseIterable, Hashable {
        case general = "General", shortcuts = "Shortcuts", notifications = "Notifications", advanced = "Advanced"
        var symbol: String { ["General": "gearshape", "Shortcuts": "command", "Notifications": "bell.badge", "Advanced": "wrench.and.screwdriver"][rawValue]! }
    }
    enum Page: Hashable { case new, spotter(String), settings(Pane) }

    var page: Page? = .new
    let engine: Engine
    let newSpotter: NewSpotterModel
    let settings: SettingsModel
    @ObservationIgnored private var editors: [String: EditorModel] = [:]

    init(engine: Engine) {
        self.engine = engine
        newSpotter = NewSpotterModel(engine: engine)
        settings = SettingsModel(engine: engine)
    }

    func editor(_ id: String) -> EditorModel {
        if let e = editors[id] { return e }
        let e = EditorModel(id: id, engine: engine)
        editors[id] = e
        return e
    }
}

@MainActor final class MainWindow: NSObject, NSWindowDelegate {
    let model: WindowModel
    private var window: NSWindow?

    init(engine: Engine) { model = WindowModel(engine: engine) }

    func show(_ page: WindowModel.Page? = nil) {
        if let page { model.page = page }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 680), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Spotter"
            w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 860, height: 540)
            w.contentView = NSHostingView(rootView: WindowView(model: model))
            if !w.setFrameUsingName("SpotterWindow") { w.center() }
            w.setFrameAutosaveName("SpotterWindow")
            w.delegate = self
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        if let dir = shotsDir { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in if let v = self?.window?.contentView { shoot(v, to: dir, as: "window") } } }
    }

    /// Closing lets the window go: kept, its views (most of Spotter's memory) would follow every reading while hidden.
    /// The model stays, so a half-made New spotter is still there next time.
    func windowWillClose(_ note: Notification) {
        guard let w = window else { return }
        window = nil
        DispatchQueue.main.async { w.contentView = nil }
    }
}

struct WindowView: View {
    @Bindable var model: WindowModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.page) {
                Label("New Spotter", systemImage: "plus.circle.fill").tag(WindowModel.Page.new)
                SwiftUI.Section("Spotters") {
                    ForEach(model.engine.store.spotters) { s in SidebarRow(spotter: s, engine: model.engine).tag(WindowModel.Page.spotter(s.id)) }
                }
                SwiftUI.Section("Settings") {
                    ForEach(WindowModel.Pane.allCases, id: \.self) { p in Label(p.rawValue, systemImage: p.symbol).tag(WindowModel.Page.settings(p)) }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            switch model.page {
            case .new?: NewSpotterView(model: model.newSpotter) { model.page = .spotter($0) }
            case let .spotter(id)?:
                if model.engine.store.spotter(id) != nil { EditorView(model: model.editor(id)) { model.page = .new } }
                else { ContentUnavailableView("No spotter “\(id)”", systemImage: "questionmark.square.dashed", description: Text("Its file was removed.")) }
            case let .settings(p)?: SettingsView(pane: p, model: model.settings)
            case nil: ContentUnavailableView("Pick something on the left", systemImage: "sidebar.left")
            }
        }
    }
}

struct SidebarRow: View {
    let spotter: Spotter, engine: Engine
    var body: some View {
        let look = Look.of(spotter), state = engine.shown[spotter.id]?.state
        HStack(spacing: 8) {
            Image(systemName: symbol(spotter.icon ?? "dot"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(look.accentFg)
                .frame(width: 20, height: 20)
                .background(look.accent, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            Text(spotter.name).lineLimit(1)
            Spacer(minLength: 4)
            if spotter.off { Text("Off").font(.caption).foregroundStyle(.secondary) }
            else if engine.store.errors[spotter.id] != nil { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption) }
            else if let t = state?.tone { Circle().fill(Look.named("system").tone(t)).frame(width: 7, height: 7).help(state?.text ?? "") }
        }
    }
}

// MARK: - Settings

@MainActor @Observable final class SettingsModel {
    let engine: Engine
    var switcher = ""
    var quiet = ""
    var problem: String?

    init(engine: Engine) {
        self.engine = engine
        load()
    }

    func load() {
        switcher = engine.store.settings.raw["switcher"]?.string ?? "option+space"
        quiet = engine.store.settings.quietHours
    }

    func set(_ key: String, _ v: JSON?) {
        var raw = engine.store.settings.raw
        raw.set(key, v)
        do { try engine.store.saveSettings(Settings(raw: raw)); problem = nil } catch { problem = error.message }
    }

    /// Saved only once it reads right, so a half-typed shortcut never reaches the file.
    func commitSwitcher() { if Hotkey(switcher) != nil { set("switcher", .string(switcher)) } }
    func commitQuiet() {
        if quiet.isEmpty || quiet.range(of: #"^\d{1,2}:\d{2}-\d{1,2}:\d{2}$"#, options: .regularExpression) != nil { set("quiet_hours", quiet.isEmpty ? nil : .string(quiet)) }
    }
}

struct SettingsView: View {
    let pane: WindowModel.Pane
    @Bindable var model: SettingsModel
    static let everies = ["2s", "5s", "10s", "30s", "1m", "5m"]

    var body: some View {
        let s = model.engine.store.settings
        Form {
            switch pane {
            case .general:
                Toggle("Open at login", isOn: Binding(get: { LoginItem.isOn }, set: { _ in LoginItem.toggle() }))
                Toggle("Spotter icon in the menu bar", isOn: Binding(get: { s.showIcon }, set: { model.set("show_icon", $0 ? nil : .bool(false)) }))
                Picker("Check sources every", selection: Binding(get: { s.raw["every"]?.string ?? "5s" }, set: { model.set("every", .string($0)) })) {
                    ForEach(Self.everies, id: \.self) { Text($0).tag($0) }
                }
                Text("A source with its own `every` keeps it.").font(.caption).foregroundStyle(.secondary)
                Toggle("Check for updates once a day", isOn: Binding(get: { s.checkUpdates }, set: { model.set("check_updates", $0 ? nil : .bool(false)) }))
                if let u = model.engine.update {
                    LabeledContent("Spotter \(u.version) is out") { Button("See What's New") { NSWorkspace.shared.open(u.page) } }
                } else {
                    Text("Version \(Engine.version). Asks GitHub for the latest version; nothing about you is sent.").font(.caption).foregroundStyle(.secondary)
                }
            case .shortcuts:
                TextField("Quick switcher", text: $model.switcher).onSubmit(model.commitSwitcher)
                if Hotkey(model.switcher) == nil { Text("Write it like option+space: option, or cmd with control, and one key.").font(.caption).foregroundStyle(.orange) }
                Toggle("⌥1 to ⌥9 open spotters by their place in the bar", isOn: Binding(get: { s.slots }, set: { model.set("slots", $0 ? .bool(true) : nil) }))
                Text("Each spotter can have its own shortcut too: set it in its form.").font(.caption).foregroundStyle(.secondary)
            case .notifications:
                TextField("Quiet hours", text: $model.quiet, prompt: Text("22:00-07:00")).onSubmit(model.commitQuiet)
                Text("During quiet hours alerts only tint their item: no hop and no banner. Leave it empty for none.").font(.caption).foregroundStyle(.secondary)
            case .advanced:
                LabeledContent("Spotters folder") {
                    Button(model.engine.store.dir.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")) { NSWorkspace.shared.open(model.engine.store.dir) }.buttonStyle(.link)
                }
                LabeledContent("Allowed commands, files and secrets") {
                    HStack {
                        Text("\(model.engine.runner.approvals.count)")
                        Button("Forget All") { model.engine.runner.approvals.revokeAll(); model.engine.runner.sync() }
                            .disabled(model.engine.runner.approvals.count == 0)
                    }
                }
                Text("Forgetting them makes Spotter ask again before it runs a command, reads a file outside its folder, or sends a secret.").font(.caption).foregroundStyle(.secondary)
                LabeledContent("Secrets") {
                    Button("Show secrets.json in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Local.secretsFile(model.engine.store.dir)]) }
                        .disabled(!FileManager.default.fileExists(atPath: Local.secretsFile(model.engine.store.dir).path))
                }
            }
            if let p = model.problem { Text(p).foregroundStyle(.red) }
        }
        .formStyle(.grouped)
        .navigationTitle(pane.rawValue)
        .onAppear(perform: model.load)
    }
}
