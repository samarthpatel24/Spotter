import AppKit
import SpotterCore

/// Spotter.app: a menu bar app with no Dock icon (LSUIElement). Build the bundle with tools/build-app.sh.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var engine: Engine!
    var bar: Bar!
    var popover: Popover!

    func applicationDidFinishLaunching(_ note: Notification) {
        engine = Engine()
        bar = Bar(engine: engine)
        popover = Popover(engine: engine, bar: bar)
        bar.onOpen = { [weak self] id, _ in self?.popover.toggle(id) }
        engine.onUpdate = { [weak self] in
            guard let self else { return }
            self.bar.render()
            if let id = self.popover.openID, self.engine.store.spotter(id) == nil { self.popover.close() }
        }
        engine.onFire = { [weak self] f in self?.bar.call(f) }
        bar.render()
        // SPOTTER_OPEN=<id>: open that popover at launch (checks)
        if let id = ProcessInfo.processInfo.environment["SPOTTER_OPEN"] { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.popover.open(id) } }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
