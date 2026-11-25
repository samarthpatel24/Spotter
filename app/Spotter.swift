// Spotter.app: real menu bar items for every spotter file. The bundled web page (web/demo.html?app=1) is the engine and the
// popover; this file draws the status items, serves files and sources to the page, registers global keys and posts notifications.
// Build: app/build.sh
import AppKit
import Carbon.HIToolbox
import UserNotifications
import WebKit

// MARK: - Files: the same layout and rules as web/serve.py

let spotDir: URL = {
    if let d = ProcessInfo.processInfo.environment["SPOTTER_DIR"] { return URL(fileURLWithPath: (d as NSString).expandingTildeInPath) }
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/spotter/spotters")
}()
let settingsURL = spotDir.deletingLastPathComponent().appendingPathComponent("settings.json")
let maxBytes = 256 * 1024
let idPattern = try! NSRegularExpression(pattern: "^[a-z0-9][a-z0-9_-]{0,63}$")
func validID(_ s: String) -> Bool { idPattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
func isObject(_ d: Data) -> Bool { (try? JSONSerialization.jsonObject(with: d)) is [String: Any] }
func readText(_ u: URL) -> String { (try? Data(contentsOf: u)).map { String(decoding: $0.prefix(maxBytes), as: UTF8.self) } ?? "" }

/// Serves spotter://app/: the bundled page, and the same /api routes the dev server has.
final class Server: NSObject, WKURLSchemeHandler {
    let web: URL
    var stopped = Set<ObjectIdentifier>()
    init(web: URL) { self.web = web }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) { stopped.insert(ObjectIdentifier(task)) }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let method = task.request.httpMethod ?? "GET", path = url.path
        let reply = { [weak self] (code: Int, data: Data, type: String) in
            guard let self, !self.stopped.contains(ObjectIdentifier(task)) else { return }
            task.didReceive(HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type, "Cache-Control": "no-store"])!)
            task.didReceive(data)
            task.didFinish()
        }
        let json = { (code: Int, obj: Any) in reply(code, try! JSONSerialization.data(withJSONObject: obj), "application/json") }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let fm = FileManager.default

        if path == "/api/spotters" && method == "GET" {
            let fresh = !fm.fileExists(atPath: spotDir.path)
            try? fm.createDirectory(at: spotDir, withIntermediateDirectories: true)
            let names = ((try? fm.contentsOfDirectory(atPath: spotDir.path)) ?? []).sorted()
            let files: [[String: Any]] = names.compactMap { name in
                let id = (name as NSString).deletingPathExtension
                guard name.hasSuffix(".json"), validID(id) else { return nil }
                return ["id": id, "text": readText(spotDir.appendingPathComponent(name))]
            }
            let dir = spotDir.path.replacingOccurrences(of: fm.homeDirectoryForCurrentUser.path, with: "~")
            return json(200, ["dir": dir, "fresh": fresh, "files": files, "settings": readText(settingsURL)])
        }
        if path.hasPrefix("/api/spotters/") || path == "/api/settings" {
            let id = String(path.dropFirst("/api/spotters/".count))
            guard path == "/api/settings" || validID(id) else { return json(400, ["error": "a spotter id is lowercase letters, digits, - and _"]) }
            let file = path == "/api/settings" ? settingsURL : spotDir.appendingPathComponent(id + ".json")
            if method == "PUT" {
                let body = task.request.httpBody ?? task.request.httpBodyStream.map(readStream) ?? Data()
                guard body.count <= maxBytes else { return json(413, ["error": "a spotter file is at most 256 KB"]) }
                guard isObject(body) else { return json(400, ["error": "the file must hold one JSON object"]) }
                do {
                    try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try body.write(to: file, options: .atomic)  // a watcher never sees half a file
                    return json(200, ["path": file.lastPathComponent])
                } catch { return json(500, ["error": error.localizedDescription]) }
            }
            if method == "DELETE" && path != "/api/settings" {
                let trash = spotDir.appendingPathComponent(".trash")
                let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
                do {
                    try fm.createDirectory(at: trash, withIntermediateDirectories: true)
                    try fm.moveItem(at: file, to: trash.appendingPathComponent("\(id)-\(f.string(from: Date())).json"))
                    return json(200, ["id": id, "trashed": true])
                } catch { return json(404, ["error": "no such spotter"]) }
            }
            return json(405, ["error": "not allowed"])
        }
        if path == "/api/proxy" || path == "/api/frameable" {
            guard let s = query.first(where: { $0.name == "url" })?.value, let target = URL(string: s), ["http", "https"].contains(target.scheme ?? "") else {
                return json(400, ["error": "url must be http(s)"])
            }
            var req = URLRequest(url: target, timeoutInterval: 6)
            req.setValue("Mozilla/5.0 (Macintosh) Spotter/0.1", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: req) { data, resp, _ in
                DispatchQueue.main.async {
                    guard let http = resp as? HTTPURLResponse, let data else {
                        return path == "/api/proxy" ? reply(502, Data(#"{"error":"unreachable"}"#.utf8), "application/json") : json(200, ["frameable": false])
                    }
                    if path == "/api/proxy" { return reply(http.statusCode, data, http.value(forHTTPHeaderField: "Content-Type") ?? "application/octet-stream") }
                    let xfo = (http.value(forHTTPHeaderField: "X-Frame-Options") ?? "").lowercased().trimmingCharacters(in: .whitespaces)
                    let csp = (http.value(forHTTPHeaderField: "Content-Security-Policy") ?? "").lowercased()
                    var ok = xfo != "deny" && xfo != "sameorigin"
                    if let r = csp.range(of: "frame-ancestors") { ok = ok && csp[r.upperBound...].prefix(while: { $0 != ";" }).contains("*") }
                    json(200, ["frameable": ok])
                }
            }.resume()
            return
        }
        // the bundled page and its files; nothing outside the web folder
        let file = web.appendingPathComponent(path == "/" ? "demo.html" : String(path.dropFirst())).standardizedFileURL
        guard file.path.hasPrefix(web.standardizedFileURL.path + "/"), let data = try? Data(contentsOf: file) else {
            return reply(404, Data("not found".utf8), "text/plain")
        }
        let types = ["html": "text/html", "css": "text/css", "js": "text/javascript", "json": "application/json", "svg": "image/svg+xml"]
        reply(200, data, (types[file.pathExtension] ?? "application/octet-stream") + "; charset=utf-8")
    }
}

func readStream(_ s: InputStream) -> Data {
    var out = Data(), buf = [UInt8](repeating: 0, count: 16384)
    s.open(); defer { s.close() }
    while s.hasBytesAvailable { let n = s.read(&buf, maxLength: buf.count); if n <= 0 { break }; out.append(buf, count: n); if out.count > maxBytes { break } }
    return out
}

// MARK: - Keys: "option+shift+t" → Carbon key code and modifiers

let keyCodes: [String: Int] = {
    var m: [String: Int] = ["space": kVK_Space, "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
                            ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash, "`": kVK_ANSI_Grave]
    let letters = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M,
                   kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z]
    for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() { m[String(c)] = letters[i] }
    let digits = [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
    for (i, d) in digits.enumerated() { m[String(i)] = d }
    let fkeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
    for (i, f) in fkeys.enumerated() { m["f\(i + 1)"] = f }
    return m
}()

func parseKey(_ s: String) -> (code: UInt32, mods: UInt32)? {
    var parts = s.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
    guard let key = parts.popLast(), let code = keyCodes[key] else { return nil }
    var mods: UInt32 = 0
    for p in parts {
        switch p {
        case "cmd", "command": mods |= UInt32(cmdKey)
        case "option", "opt", "alt": mods |= UInt32(optionKey)
        case "ctrl", "control": mods |= UInt32(controlKey)
        case "shift": mods |= UInt32(shiftKey)
        default: return nil
        }
    }
    return mods & ~UInt32(shiftKey) == 0 ? nil : (UInt32(code), mods)
}

// MARK: - The popover window: borderless, transparent; the page draws the popover and its shadow

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
}

let symbols = ["chart": "chart.xyaxis.line", "agent": "terminal", "chat": "message", "branch": "arrow.triangle.branch", "timer": "timer",
               "check": "checklist", "globe": "globe", "link": "link", "crop": "crop", "blank": "square.dashed", "file": "doc.text",
               "counter": "plus.circle", "page": "macwindow", "value": "gauge.medium", "dot": "circle.fill"]

/// The Track S logo, as a template image for the menu bar.
let logoImage: NSImage = {
    let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24"><path d="M17.5 6.2C15.6 4 8 3.6 8 8.2c0 4.6 9 3.4 9 8 0 4.5-7.2 4.4-9.6 2.2" fill="none" stroke="black" stroke-width="2.1" stroke-linecap="round"/><circle cx="17.5" cy="6.2" r="2"/></svg>"#
    let img = NSImage(data: Data(svg.utf8)) ?? NSImage(systemSymbolName: "s.circle", accessibilityDescription: "Spotter")!
    img.isTemplate = true
    img.size = NSSize(width: 18, height: 18)
    return img
}()

final class App: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, UNUserNotificationCenterDelegate {
    static var shared: App!
    var panel: Panel!
    var web: WKWebView!
    var server: Server!
    var logo: NSStatusItem!
    var items: [String: NSStatusItem] = [:]
    var itemOrder: [String] = []
    var bars: [String: [String: Any]] = [:]
    var hotkeys: [EventHotKeyRef] = []
    var hotkeyTargets: [UInt32: String] = [:]
    var monitor: Any?
    var shown = false
    var activity: NSObjectProtocol?
    let pad: CGFloat = 16

    func applicationDidFinishLaunching(_ note: Notification) {
        App.shared = self
        // keep the page's timers running while no popover is open
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Spotters stay live")

        logo = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        logo.button?.image = logoImage
        logo.button?.toolTip = "Spotter"
        let menu = NSMenu()
        menu.addItem(withTitle: "New Spotter…", action: #selector(newSpotter), keyEquivalent: "n").target = self
        menu.addItem(withTitle: "Quick Switcher", action: #selector(switcher), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Spotters Folder", action: #selector(openFolder), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Reload", action: #selector(reload), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Quit Spotter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        logo.menu = menu

        let config = WKWebViewConfiguration()
        server = Server(web: Bundle.main.resourceURL!.appendingPathComponent("web"))
        config.setURLSchemeHandler(server, forURLScheme: "spotter")
        config.userContentController.add(self, name: "spotter")
        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 2, height: 2), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        web = WKWebView(frame: panel.contentView!.bounds, configuration: config)
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        if #available(macOS 13.3, *) { web.isInspectable = true }
        panel.contentView!.addSubview(web)
        hidePanel(animated: false)
        load()

        installHotkeyHandler()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func load() {
        let maxh = Int((NSScreen.main?.visibleFrame.height ?? 900) * 0.85)
        web.load(URLRequest(url: URL(string: "spotter://app/demo.html?app=1&maxh=\(maxh)")!))
    }

    func js(_ code: String) { web.evaluateJavaScript(code, completionHandler: nil) }
    func quoted(_ s: String) -> String { String(data: try! JSONSerialization.data(withJSONObject: [s]), encoding: .utf8)!.dropFirst().dropLast().description }

    // MARK: messages from the page

    func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let m = message.body as? [String: Any], let type = m["type"] as? String else { return }
        if ProcessInfo.processInfo.environment["SPOTTER_DEBUG"] != nil, let d = try? JSONSerialization.data(withJSONObject: m) { print(String(decoding: d, as: UTF8.self)); fflush(stdout) }
        switch type {
        case "bars": updateBars(m["items"] as? [[String: Any]] ?? [])
        case "keys": registerKeys(m)
        case "size": showPanel(what: m["what"] as? String ?? "pop", id: m["id"] as? String ?? "", w: m["w"] as? CGFloat ?? 440, h: m["h"] as? CGFloat ?? 300)
        case "closed": hidePanel()
        case "call": call(id: m["id"] as? String ?? "", tone: m["tone"] as? String ?? "run", peek: m["peek"] as? String ?? "")
        case "notify": notify(id: m["id"] as? String ?? "", title: m["title"] as? String ?? "Spotter", body: m["body"] as? String ?? "")
        case "url": if let s = m["url"] as? String, let u = URL(string: s), ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
        default: break
        }
    }

    // MARK: menu bar items, one per spotter, in the bar order of settings.json (left to right)

    func updateBars(_ list: [[String: Any]]) {
        let ids = list.compactMap { $0["id"] as? String }
        if ids != itemOrder {
            items.values.forEach { NSStatusBar.system.removeStatusItem($0) }
            items = [:]
            // a new status item appears left of the others, so create them right to left
            for id in ids.reversed() {
                let it = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                it.button?.target = self
                it.button?.action = #selector(clicked(_:))
                it.button?.identifier = NSUserInterfaceItemIdentifier(id)
                items[id] = it
            }
            itemOrder = ids
        }
        for b in list { if let id = b["id"] as? String { bars[id] = b; draw(id) } }
    }

    func draw(_ id: String, peek: String = "", tone: String = "") {
        guard let b = bars[id], let button = items[id]?.button else { return }
        let icon = b["icon"] as? String ?? "dot", text = b["text"] as? String ?? "", state = b["state"] as? String ?? ""
        let badge = b["badge"] as? Int ?? 0
        button.image = NSImage(systemSymbolName: symbols[icon] ?? "circle.fill", accessibilityDescription: b["name"] as? String)
        button.image?.isTemplate = true
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        let title = NSMutableAttributedString(string: text.isEmpty ? "" : " " + text, attributes: [.font: font])
        if badge > 0 { title.append(NSAttributedString(string: " \(badge)", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: NSColor.systemRed])) }
        if state == "warn" || state == "bad" { title.append(NSAttributedString(string: " ●", attributes: [.font: NSFont.systemFont(ofSize: 8), .foregroundColor: state == "bad" ? NSColor.systemRed : NSColor.systemYellow, .baselineOffset: 1.5])) }
        if !peek.isEmpty {
            let colors: [String: NSColor] = ["warn": .systemOrange, "bad": .systemRed, "good": .systemGreen, "run": .controlAccentColor]
            title.append(NSAttributedString(string: "  " + peek, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: colors[tone] ?? NSColor.labelColor]))
        }
        button.attributedTitle = title
        button.imagePosition = title.length == 0 ? .imageOnly : .imageLeft
        button.alphaValue = (b["loading"] as? Bool ?? false) ? 0.55 : 1
        button.setAccessibilityLabel("\(b["name"] as? String ?? id): \(b["word"] as? String ?? "")")
    }

    /// bar call: a small hop and the peek word for about two seconds, then still
    func call(id: String, tone: String, peek: String) {
        guard let button = items[id]?.button else { return }
        draw(id, peek: peek, tone: tone)
        if !peek.isEmpty && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            button.wantsLayer = true
            let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
            hop.values = [0, 3, 0, 1, 0]
            hop.keyTimes = [0, 0.24, 0.48, 0.66, 0.84]
            hop.duration = 0.62
            button.layer?.add(hop, forKey: "hop")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in self?.draw(id) }
    }

    @objc func clicked(_ sender: NSStatusBarButton) {
        guard let id = sender.identifier?.rawValue else { return }
        js("spotterNative.open(\(quoted(id)))")
    }
    @objc func newSpotter() { js("spotterNative.open('new')") }
    @objc func switcher() { NSApp.activate(ignoringOtherApps: true); js("spotterNative.key('switcher')") }
    @objc func openFolder() { try? FileManager.default.createDirectory(at: spotDir, withIntermediateDirectories: true); NSWorkspace.shared.open(spotDir) }
    @objc func reload() { hidePanel(animated: false); load() }

    // MARK: the popover window

    func showPanel(what: String, id: String, w: CGFloat, h: CGFloat) {
        guard w > 0, h > 0 else { return }
        let size = NSSize(width: w + pad * 2, height: h + pad * 2)
        let screen = (id.isEmpty ? nil : (items[id] ?? (id == "new" ? logo : nil))?.button?.window?.screen) ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        var origin: NSPoint
        if what == "switch" {
            origin = NSPoint(x: vf.midX - size.width / 2, y: vf.maxY - vf.height * 0.12 - size.height + pad)
        } else if let anchor = (items[id] ?? (id == "new" ? logo : nil))?.button?.window?.frame {
            origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.minY - 6 + pad - size.height)
        } else {
            origin = NSPoint(x: vf.maxX - size.width - 8, y: vf.maxY - 6 + pad - size.height)
        }
        origin.x = min(max(origin.x, vf.minX - pad + 8), vf.maxX - size.width + pad - 8)
        let target = NSRect(origin: origin, size: size)
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if shown {
            panel.setFrame(target, display: true)  // already open: only follow the content's size
        } else {
            // open: fade in and settle 6 pt down, like a menu bar popover; reduced motion: fade only
            shown = true
            panel.setFrame(reduce ? target : target.offsetBy(dx: 0, dy: 6), display: true)
            panel.alphaValue = 0
            NSAnimationContext.runAnimationGroup { c in
                c.duration = reduce ? 0.12 : 0.18
                c.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
                panel.animator().alphaValue = 1
                if !reduce { panel.animator().setFrame(target, display: true) }
            }
        }
        panel.ignoresMouseEvents = false
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(web)
        if monitor == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let self else { return }
                // a click on one of Spotter's own items is handled by that item (it toggles), not as a click outside
                let at = NSEvent.mouseLocation
                if ([self.logo] + Array(self.items.values)).contains(where: { $0?.button?.window?.frame.contains(at) == true }) { return }
                self.js("spotterNative.close()")
            }
        }
    }

    /// Hidden, the window stays on screen at 2×2 and fully transparent, so the page keeps running at full speed.
    func hidePanel(animated: Bool = true) {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        shown = false
        panel.ignoresMouseEvents = true
        let park = { [weak self] in
            guard let self, !self.shown else { return }  // reopened while fading: leave it
            self.panel.alphaValue = 0
            let f = NSScreen.main?.frame ?? .zero
            self.panel.setFrame(NSRect(x: f.minX, y: f.minY, width: 2, height: 2), display: false)
            self.panel.orderFrontRegardless()
        }
        guard animated, panel.alphaValue > 0 else { return park() }
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.14
            c.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: park)
    }

    // MARK: global keys: the switcher, ⌥1–9 by bar order, and each spotter's own hotkey

    func installHotkeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            if let target = App.shared.hotkeyTargets[hk.id] {
                NSApp.activate(ignoringOtherApps: true)
                App.shared.js("spotterNative.key(\(App.shared.quoted(target)))")
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func registerKeys(_ m: [String: Any]) {
        hotkeys.forEach { UnregisterEventHotKey($0) }
        hotkeys = []
        hotkeyTargets = [:]
        var wanted: [(String, String)] = [("switcher", m["switcher"] as? String ?? "option+space")]
        for it in m["items"] as? [[String: Any]] ?? [] {
            guard let id = it["id"] as? String else { continue }
            if let hk = it["hotkey"] as? String { wanted.append((id, hk)) }
            if let slot = it["slot"] as? Int { wanted.append((id, "option+\(slot)")) }
        }
        var taken = Set<String>()
        for (n, (target, key)) in wanted.enumerated() {
            guard let k = parseKey(key), taken.insert("\(k.code)-\(k.mods)").inserted else { continue }
            var ref: EventHotKeyRef?
            let hid = EventHotKeyID(signature: OSType(0x5350_4F54), id: UInt32(n + 1))  // 'SPOT'
            if RegisterEventHotKey(k.code, k.mods, hid, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                hotkeys.append(ref)
                hotkeyTargets[UInt32(n + 1)] = target
            }
        }
    }

    // MARK: banners, only for alert rules with show: "banner"

    func notify(id: String, title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.userInfo = ["id": id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        if let id = r.notification.request.content.userInfo["id"] as? String { DispatchQueue.main.async { self.js("spotterNative.open(\(self.quoted(id)))") } }
        done()
    }

    // MARK: the page stays on spotter://; web links open in the browser

    func webView(_ w: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.targetFrame?.isMainFrame != false, let u = action.request.url, u.scheme != "spotter" {
            if ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
            return decisionHandler(.cancel)
        }
        decisionHandler(.allow)
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
