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

    func applicationDidFinishLaunching(_ note: Notification) {
        Agents.holdAppLock()  // agent hooks wait for Allow or Deny only while this is held
        engine = Engine()
        bar = Bar(engine: engine)
        popover = Popover(engine: engine, bar: bar)
        switcher = Switcher(engine: engine)
        keys = Keys()
        bar.onOpen = { [weak self] id, _ in self?.popover.toggle(id) }
        bar.onSwitcher = { [weak self] in self?.switcher.toggle() }
        switcher.onOpen = { [weak self] id in self?.popover.open(id) }
        keys.onKey = { [weak self] t in
            guard let self else { return }
            if t == "switcher" { self.popover.close(); self.switcher.toggle() } else { self.switcher.close(); self.popover.toggle(t) }
        }
        engine.onUpdate = { [weak self] in
            guard let self else { return }
            self.bar.render()
            self.keys.update(settings: self.engine.store.settings, spotters: self.engine.store.spotters)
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
        keys.update(settings: engine.store.settings, spotters: engine.store.spotters)
        // SPOTTER_OPEN=<id> or "switcher": open it at launch (checks)
        if let id = ProcessInfo.processInfo.environment["SPOTTER_OPEN"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { id == "switcher" ? self.switcher.open() : self.popover.open(id) }
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
