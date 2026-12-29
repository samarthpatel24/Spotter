import AppKit
import SpotterCore

/// Spotter.app: a menu bar app with no Dock icon (LSUIElement). Build the bundle with tools/build-app.sh.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var engine: Engine!
    var bar: Bar!
    var popover: Popover!
    var switcher: Switcher!
    var keys: Keys!
    var notifier: Notifier!
    var window: MainWindow!

    func applicationDidFinishLaunching(_ note: Notification) {
        Agents.holdAppLock()  // agent hooks wait for Allow or Deny only while this is held
        Preferences.bring()  // after the bundle id changes: before anything reads approvals or mutes
        engine = Engine()
        engine.checkForUpdates()
        bar = Bar(engine: engine)
        popover = Popover(engine: engine, bar: bar)
        switcher = Switcher(engine: engine)
        keys = Keys()
        bar.onOpen = { [weak self] id, _ in self?.popover.toggle(id) }
        bar.onSwitcher = { [weak self] in self?.switcher.toggle() }
        window = MainWindow(engine: engine)
        bar.onWindow = { [weak self] page in self?.popover.close(); self?.window.show(page) }
        switcher.onOpen = { [weak self] id in self?.popover.open(id) }
        keys.onKey = { [weak self] t in
            guard let self else { return }
            if t == "switcher" { self.popover.close(); self.switcher.toggle() } else { self.switcher.close(); self.popover.toggle(t) }
        }
        engine.onUpdate = { [weak self] in
            guard let self else { return }
            self.bar.render()
            self.keys.update(settings: self.engine.store.settings, spotters: self.bar.inBarOrder(self.engine.store.on))
            if let id = self.popover.openID, self.engine.store.spotter(id) == nil { self.popover.close() }
        }
        notifier = Notifier()
        notifier.onOpen = { [weak self] id in self?.popover.open(id) }
        engine.onFire = { [weak self] f in
            guard let self else { return }
            self.bar.call(f)
            if f.show == .banner { self.notifier.post(spotter: f.spotter, title: self.engine.store.spotter(f.spotter)?.name ?? f.spotter, body: f.say) }
        }
        bar.render()
        keys.update(settings: engine.store.settings, spotters: bar.inBarOrder(engine.store.on))
        // SPOTTER_OPEN=<id>, "switcher", "window:new", "window:settings" or "window:<id>": open it at launch (checks)
        if let id = ProcessInfo.processInfo.environment["SPOTTER_OPEN"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if id == "switcher" { self.switcher.open() }
                else if id.hasPrefix("window:") {
                    let w = String(id.dropFirst(7))
                    self.window.show(w == "new" ? .new : w == "settings" ? .settings(.general) : .spotter(w))
                } else { self.popover.open(id) }
            }
        } else if engine.store.spotters.isEmpty, !UserDefaults.standard.bool(forKey: "welcomed") {
            // first run: New spotter, once
            UserDefaults.standard.set(true, forKey: "welcomed")
            window.show(.new)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) { urls.forEach(add) }

    /// spotter://add?json=…, the templates page's "Add to Spotter": shows what the file reads and saves it only if you say so.
    /// Commands and files outside Spotter's folder still ask before they run.
    func add(_ url: URL) {
        guard url.scheme == "spotter", url.host() == "add",
              let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "json" })?.value else { return }
        NSApp.activate()
        let alert = NSAlert()
        let j = try? JSON.parse(text), problem = j.map(Spotter.check) ?? "it isn't valid JSON"
        guard let j, problem == nil else {
            alert.messageText = "This link doesn't hold a spotter Spotter can add"
            alert.informativeText = problem ?? ""
            alert.runModal()
            return
        }
        let draft = Spotter(id: "new", raw: j)
        let reads = draft.sources.map { s in s.command.map { "run " + $0.joined(separator: " ") } ?? s.url ?? "" }
        alert.messageText = "Add “\(draft.name)” to the menu bar?"
        alert.informativeText = reads.isEmpty ? "It keeps its data on this Mac." : "It reads:\n" + reads.joined(separator: "\n")
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let store = engine.store, id = store.freeID(for: draft.name)
        do { try store.save(Spotter(id: id, raw: j)) } catch {
            let e = NSAlert(); e.messageText = "Couldn't add it"; e.informativeText = "\(error)"; e.runModal(); return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.popover.open(id) }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
