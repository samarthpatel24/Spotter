import AppKit
import SpotterCore

/// One status item per spotter, plus Spotter's own. Items keep their place across launches (`autosaveName`) and stay
/// the same item while their file changes; only added and removed spotters add or remove items.
@MainActor final class Bar: NSObject, NSMenuDelegate {
    let engine: Engine
    /// Left click on a spotter's item.
    var onOpen: ((String, NSStatusBarButton) -> Void)?
    var onSwitcher: (() -> Void)?
    /// Opens the Spotter window, at a page or where it was.
    var onWindow: ((WindowModel.Page?) -> Void)?
    private var items: [String: NSStatusItem] = [:]
    private var logo: NSStatusItem?
    /// Spotters showing an alert's word, until when.
    private var peeks: [String: (say: String, tone: Tone, until: Date)] = [:]

    init(engine: Engine) {
        self.engine = engine
        super.init()
    }

    /// Spotters left to right as their items sit in the bar now (you may have ⌘-dragged them); any not placed yet
    /// follow in file order. ⌥1–⌥9 go by this.
    func inBarOrder(_ spotters: [Spotter]) -> [Spotter] {
        spotters.enumerated()
            .map { (x: items[$0.element.id]?.button?.window?.frame.minX ?? .infinity, i: $0.offset, s: $0.element) }
            .sorted { ($0.x, $0.i) < ($1.x, $1.i) }
            .map(\.s)
    }

    /// The button of a spotter's item, for anchoring its popover.
    func button(_ id: String) -> NSStatusBarButton? { items[id]?.button }
    /// Whether a click at this screen point is on one of Spotter's items. By place, not window: on macOS 26 a status
    /// item's window number isn't the one its clicks carry, and the click may even reach us as another app's.
    func isOwn(at p: NSPoint) -> Bool { (Array(items.values) + [logo].compactMap { $0 }).contains { $0.button?.window?.frame.contains(p) == true } }

    func render() {
        let ids = engine.store.spotters.map(\.id)
        for (id, it) in items where !ids.contains(id) { NSStatusBar.system.removeStatusItem(it); items[id] = nil }
        // a new item appears left of the others, so create new ones right to left to keep the file order
        for id in ids.reversed() where items[id] == nil {
            let it = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            it.autosaveName = "spotter." + id
            it.button?.target = self
            it.button?.action = #selector(clicked(_:))
            it.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            it.button?.identifier = NSUserInterfaceItemIdentifier(id)
            items[id] = it
        }
        // a spotter turned off hides its item rather than removing it, so it comes back where it was
        let on = Set(engine.store.on.map(\.id))
        for (id, it) in items where it.isVisible != on.contains(id) { it.isVisible = on.contains(id) }
        renderLogo(empty: on.isEmpty)
        for id in ids where on.contains(id) { draw(id) }
    }

    private func renderLogo(empty: Bool) {
        let want = engine.store.settings.showIcon || empty
        if want, logo == nil {
            let it = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            it.autosaveName = "spotter"
            it.button?.image = logoImage
            it.button?.setAccessibilityLabel("Spotter")
            let menu = NSMenu()
            menu.delegate = self
            it.menu = menu
            logo = it
        } else if !want, let it = logo {
            NSStatusBar.system.removeStatusItem(it)
            logo = nil
        }
    }

    // MARK: drawing

    private func draw(_ id: String) {
        guard let s = engine.shown[id], let button = items[id]?.button else { return }
        let b = s.bar
        button.image = b.icon.flatMap { NSImage(systemSymbolName: symbol($0), accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 13, weight: .medium)) }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let title = NSMutableAttributedString()
        func add(_ a: NSAttributedString) { title.append(gap(title.length == 0 ? 3 : 5)); title.append(a) }
        for p in b.parts {
            switch p {
            case let .number(n): add(NSAttributedString(string: n, attributes: [.font: font]))
            case let .sliver(f): add(inline(sliver(f), font))
            case let .label(l): add(NSAttributedString(string: l, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.secondaryLabelColor]))
            }
        }
        if b.badge > 0 { add(inline(badge(b.badge), font)) }
        if b.dot { add(inline(dot(b.state.tone == .bad ? .systemRed : .systemYellow), font)) }
        if let p = peeks[id], p.until > Date() {
            add(NSAttributedString(string: p.say, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: color(p.tone)]))
        }
        button.attributedTitle = title
        button.imagePosition = button.image == nil ? .noImage : title.length == 0 ? .imageOnly : .imageLeft
        // still loading, or a paused timer: the item sits back
        button.alphaValue = b.state.loading || b.state.tone == .idle ? 0.55 : 1
        let name = engine.store.spotter(id)?.name ?? id
        button.setAccessibilityLabel(b.state.text.isEmpty ? name : "\(name): \(b.state.text)")
        if let dir = shotsDir { DispatchQueue.main.async { shoot(button, to: dir, as: id) } }
    }

    /// An alert fired: the item hops and says its word for a moment. `quiet` (quiet hours, muted, or the rule's own) only redraws.
    func call(_ f: Firing) {
        guard let button = items[f.spotter]?.button else { return }
        guard f.show != .quiet else { return draw(f.spotter) }
        peeks[f.spotter] = (f.say, f.tone, Date().addingTimeInterval(2.2))
        draw(f.spotter)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            button.wantsLayer = true
            let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
            hop.values = [0, 3, 0, 1, 0]
            hop.keyTimes = [0, 0.24, 0.48, 0.66, 0.84]
            hop.duration = 0.62
            button.layer?.add(hop, forKey: "hop")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.25) { [weak self] in self?.draw(f.spotter) }
    }

    // MARK: clicks and menus

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard let id = sender.identifier?.rawValue else { return }
        if NSApp.currentEvent?.type == .rightMouseUp { return itemMenu(id, sender) }
        onOpen?(id, sender)
    }

    private func itemMenu(_ id: String, _ button: NSStatusBarButton) {
        let menu = NSMenu()
        func add(_ title: String, _ act: String, key: String = "") {
            let mi = menu.addItem(withTitle: title, action: #selector(itemAction(_:)), keyEquivalent: key)
            mi.target = self
            mi.representedObject = [act, id]
        }
        add("Open", "open")
        add("Refresh Now", "refresh")
        if engine.isMuted(id) { add("Unmute", "unmute") } else { add("Mute for 1 Hour", "mute") }
        add("Turn Off", "off")
        menu.addItem(.separator())
        add("Edit…", "edit")
        add("Show in Finder", "reveal")
        menu.addItem(.separator())
        add("Remove…", "remove")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func itemAction(_ mi: NSMenuItem) {
        guard let a = mi.representedObject as? [String], a.count == 2 else { return }
        let id = a[1], file = engine.store.dir.appending(path: id + ".json")
        switch a[0] {
        case "open": if let b = button(id) { onOpen?(id, b) }
        case "refresh": engine.runner.refresh(id)
        case "mute": engine.mute(id, for: 3600)
        case "unmute": engine.mute(id, for: nil)
        case "off": turn(id, on: false)
        case "edit": onWindow?(.spotter(id))
        case "reveal": NSWorkspace.shared.activateFileViewerSelecting([file])
        case "remove":
            NSApp.activate()
            let alert = NSAlert()
            alert.messageText = "Remove “\(engine.store.spotter(id)?.name ?? id)”?"
            alert.informativeText = "It leaves the menu bar. Its file moves to .trash in the spotters folder, so you can bring it back."
            alert.addButton(withTitle: "Remove")
            alert.addButton(withTitle: "Cancel")
            alert.buttons[0].hasDestructiveAction = true
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            do { try engine.store.remove(id) } catch { NSAlert(error: NSError(domain: "Spotter", code: 1, userInfo: [NSLocalizedDescriptionKey: error.message])).runModal() }
        default: break
        }
    }

    /// Spotter's own menu, built each time it opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let u = engine.update {
            let up = menu.addItem(withTitle: "Spotter \(u.version) Is Out…", action: #selector(openUpdate), keyEquivalent: "")
            up.target = self
            menu.addItem(.separator())
        }
        for (title, act, key) in [("Open Spotter", #selector(openWindow), ""), ("New Spotter…", #selector(newSpotter), "n"), ("Settings…", #selector(openSettings), ",")] {
            menu.addItem(withTitle: title, action: act, keyEquivalent: key).target = self
        }
        menu.addItem(.separator())
        // each spotter, ticked while it's in the bar: choosing one turns it off or back on
        if !engine.store.spotters.isEmpty {
            menu.addItem(.sectionHeader(title: "In the Menu Bar"))
            for s in engine.store.spotters {
                let mi = menu.addItem(withTitle: s.name, action: #selector(toggleSpotter(_:)), keyEquivalent: "")
                mi.target = self
                mi.representedObject = s.id
                mi.state = s.off ? .off : .on
            }
            menu.addItem(.separator())
        }
        let sw = menu.addItem(withTitle: "Quick Switcher", action: #selector(switcher), keyEquivalent: "")
        sw.target = self
        sw.toolTip = engine.store.settings.switcher.label
        let folder = menu.addItem(withTitle: "Open Spotters Folder", action: #selector(openFolder), keyEquivalent: "")
        folder.target = self
        menu.addItem(.separator())
        let login = menu.addItem(withTitle: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isOn ? .on : .off
        menu.addItem(withTitle: "Report a Problem…", action: #selector(reportProblem), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit Spotter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func toggleSpotter(_ mi: NSMenuItem) {
        guard let id = mi.representedObject as? String, let s = engine.store.spotter(id) else { return }
        turn(id, on: s.off)
    }

    private func turn(_ id: String, on: Bool) {
        do { try engine.store.turn(id, on: on) } catch { NSApp.activate(); NSAlert(error: NSError(domain: "Spotter", code: 1, userInfo: [NSLocalizedDescriptionKey: error.message])).runModal() }
    }

    @objc private func switcher() { onSwitcher?() }
    @objc private func openWindow() { onWindow?(nil) }
    @objc private func newSpotter() { onWindow?(.new) }
    @objc private func openSettings() { onWindow?(.settings(.general)) }
    @objc private func openUpdate() { if let u = engine.update { NSWorkspace.shared.open(u.page) } }
    @objc private func toggleLogin() { LoginItem.toggle() }
    @objc private func openFolder() { NSWorkspace.shared.open(engine.store.dir) }
    /// A new GitHub issue with the versions filled in; the person writes the rest and sends it themselves.
    @objc private func reportProblem() {
        var c = URLComponents(string: "https://github.com/samarthpatel24/Spotter/issues/new")!
        c.queryItems = [.init(name: "template", value: "bug.yml"), .init(name: "version", value: Engine.version),
                        .init(name: "macos", value: ProcessInfo.processInfo.operatingSystemVersionString)]
        if let u = c.url { NSWorkspace.shared.open(u) }
    }
}

// MARK: - bar pieces

/// SPOTTER_SHOTS=<dir>: each bar item is saved as <id>.png when drawn, and popovers as pop-<id>.png (checks without Screen Recording permission).
/// SPOTTER_SHOTS_SCALE=3 draws them sharper (default 2). SPOTTER_SHOTS_EVERY=<seconds> keeps a numbered series instead
/// (<id>-0001.png on every redraw, pop-<id>-0001.png every so many seconds), for the demo video.
let shotsDir = ProcessInfo.processInfo.environment["SPOTTER_SHOTS"]
let shotsScale = ProcessInfo.processInfo.environment["SPOTTER_SHOTS_SCALE"].flatMap(Double.init) ?? 2
let shotsEvery = ProcessInfo.processInfo.environment["SPOTTER_SHOTS_EVERY"].flatMap(Double.init)
let shotsLive = ProcessInfo.processInfo.environment["SPOTTER_SHOTS_LIVE"] != nil
@MainActor private var shotCounts: [String: Int] = [:]

/// The file name for the next shot: the same each time, or numbered while a series is kept.
@MainActor func shotName(_ name: String) -> String {
    guard shotsEvery != nil else { return name }
    shotCounts[name, default: 0] += 1
    return name + String(format: "-%04d", shotCounts[name]!)
}

@MainActor func shoot(_ v: NSView, to dir: String, as name: String) {
    let size = v.bounds.size
    guard size.width > 0, let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * shotsScale), pixelsHigh: Int(size.height * shotsScale),
                                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
    rep.size = size
    v.cacheDisplay(in: v.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appending(path: shotName(name) + ".png"))
}

func color(_ t: Tone?) -> NSColor {
    switch t {
    case .warn?: .systemOrange
    case .bad?: .systemRed
    case .good?, .live?: .systemGreen
    case .run?: .controlAccentColor
    case .best?: .systemPurple
    default: .labelColor
    }
}

/// An image inline in a status item title, centred on the cap height of `font`.
func inline(_ img: NSImage, _ font: NSFont) -> NSAttributedString {
    let a = NSTextAttachment()
    a.image = img
    a.bounds = NSRect(x: 0, y: ((font.capHeight - img.size.height) / 2).rounded(), width: img.size.width, height: img.size.height)
    return NSAttributedString(attachment: a)
}

func gap(_ w: CGFloat) -> NSAttributedString { inline(NSImage(size: NSSize(width: w, height: 1)), NSFont.systemFont(ofSize: 13)) }

/// Drawn at draw time, so the sliver follows the menu bar's own light or dark text colour.
func sliver(_ frac: Double) -> NSImage {
    let img = NSImage(size: NSSize(width: 20, height: 4), flipped: false) { r in
        let track = NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2)
        NSColor.labelColor.withAlphaComponent(0.22).setFill(); track.fill()
        track.addClip()
        NSColor.labelColor.setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: r.width * min(1, max(0, frac)), height: r.height), xRadius: 2, yRadius: 2).fill()
        return true
    }
    img.cacheMode = .never
    return img
}

func dot(_ c: NSColor) -> NSImage {
    NSImage(size: NSSize(width: 6, height: 6), flipped: false) { r in c.setFill(); NSBezierPath(ovalIn: r).fill(); return true }
}

/// The unread count: white on system red, 16 pt high.
func badge(_ n: Int) -> NSImage {
    let t = NSAttributedString(string: "\(n)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .bold), .foregroundColor: NSColor.white])
    let w = max(16, ceil(t.size().width) + 8)
    return NSImage(size: NSSize(width: w, height: 16), flipped: false) { r in
        NSColor.systemRed.setFill(); NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8).fill()
        let s = t.size(); t.draw(at: NSPoint(x: (r.width - s.width) / 2, y: (r.height - s.height) / 2 + 0.5)); return true
    }
}
