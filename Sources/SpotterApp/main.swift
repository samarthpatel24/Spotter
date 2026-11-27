import AppKit
import SpotterCore

/// Spotter.app: a menu bar app with no Dock icon (LSUIElement). Build the bundle with tools/build-app.sh.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var engine: Engine!
    var bar: Bar!

    func applicationDidFinishLaunching(_ note: Notification) {
        engine = Engine()
        bar = Bar(engine: engine)
        engine.onUpdate = { [weak self] in self?.bar.render() }
        engine.onFire = { [weak self] f in self?.bar.call(f) }
        bar.render()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
