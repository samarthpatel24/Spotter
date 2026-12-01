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
let debug = ProcessInfo.processInfo.environment["SPOTTER_DEBUG"] != nil
let idPattern = try! NSRegularExpression(pattern: "^[a-z0-9][a-z0-9_-]{0,63}$")
func validID(_ s: String) -> Bool { idPattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
func isObject(_ d: Data) -> Bool { (try? JSONSerialization.jsonObject(with: d)) is [String: Any] }
/// A file's revision: FNV-1a of its bytes (as the page computes it), or "none" for a missing or empty file.
func revision(_ u: URL) -> String {
    guard let d = try? Data(contentsOf: u), !d.isEmpty else { return "none" }
    return String(d.reduce(UInt32(0x811c9dc5)) { ($0 ^ UInt32($1)) &* 0x01000193 }, radix: 16)
}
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
            if debug && path.hasPrefix("/api/") && !(method == "GET" && code == 200) { print("\(method) \(path) -> \(code) \(String(decoding: data.prefix(200), as: UTF8.self))"); fflush(stdout) }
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
                // the page names the revision it edited; a file changed since (by hand or by an agent) is never overwritten
                if let expect = task.request.value(forHTTPHeaderField: "X-Spotter-Expect"), expect != revision(file) {
                    return json(409, ["error": "the file changed on disk"])
                }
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
        // WhatsApp Web starts only after the user opens it once (it asks for the WebCrypto keychain item when it loads)
        if path == "/api/webapp/whatsapp" { return json(200, App.shared.whatsappOn ? App.shared.whatsapp.snapshot : ["state": "off", "unread": 0, "chats": []]) }
        if path == "/api/webapp/claude" { return json(200, Claude.snapshot()) }
        if path == "/api/claude/answer" && method == "PUT" {
            let body = task.request.httpBody ?? task.request.httpBodyStream.map(readStream) ?? Data()
            guard let o = try? JSONSerialization.jsonObject(with: body) as? [String: Any], let rid = o["rid"] as? String, let d = o["decision"] as? String,
                  rid.range(of: #"^[0-9]{1,12}-[0-9]{1,10}$"#, options: .regularExpression) != nil, ["allow", "deny"].contains(d) else {
                return json(400, ["error": "send {rid, decision: allow | deny}"])
            }
            // a spotter file's = expressions run in this page too and could call this route, so Allow is confirmed here, outside it
            if d == "allow" && !Claude.confirmAllow(rid: rid) { return json(409, ["error": "Not allowed. Answer in the terminal."]) }
            // success only once the hook has taken the answer; a hook that stopped waiting gets nothing
            guard Claude.answer(rid: rid, decision: d) else { return json(500, ["error": "could not write the answer"]) }
            Claude.confirm(rid: rid) { taken in
                taken ? json(200, ["ok": true]) : json(409, ["error": "Claude stopped waiting; answer in the terminal"])
            }
            return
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
        // an online page for a clip, with its scripts switched off: it shares this origin, so it must never run code (same as serve.py /page)
        if path == "/page" {
            guard let s = query.first(where: { $0.name == "url" })?.value, let target = URL(string: s), ["http", "https"].contains(target.scheme ?? ""),
                  let host = target.host, !["127.0.0.1", "localhost", "::1"].contains(host) else { return json(400, ["error": "url must be an online http(s) page"]) }
            var req = URLRequest(url: target, timeoutInterval: 8)
            req.setValue("Mozilla/5.0 (Macintosh) Spotter/0.1", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: req) { data, resp, _ in
                DispatchQueue.main.async {
                    guard !self.stopped.contains(ObjectIdentifier(task)) else { return }
                    guard let http = resp as? HTTPURLResponse, let data, (http.value(forHTTPHeaderField: "Content-Type") ?? "").contains("html") else {
                        return reply(502, Data("could not load that page".utf8), "text/plain")
                    }
                    let final = (http.url ?? target).absoluteString.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "<", with: "&lt;")
                    var doc = String(decoding: data.prefix(5 * 1024 * 1024), as: UTF8.self), base = "<base href=\"\(final)\">"
                    if let r = doc.range(of: #"<head\b[^>]*>"#, options: [.regularExpression, .caseInsensitive]) { doc.insert(contentsOf: base, at: r.upperBound) } else { doc = base + doc }
                    task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                        "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store",
                        "Content-Security-Policy": "sandbox allow-same-origin; script-src 'none'; object-src 'none'"])!)
                    task.didReceive(Data(doc.utf8))
                    task.didFinish()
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

/// A spotter's Tabler glyph (SVG from the page, stroke in currentColor) as a 15 pt template image. Cached by its markup.
var glyphs: [String: NSImage] = [:]
func glyph(_ svg: String) -> NSImage? {
    if let g = glyphs[svg] { return g }
    let s = svg.replacingOccurrences(of: "<svg ", with: #"<svg xmlns="http://www.w3.org/2000/svg" width="15" height="15" "#).replacingOccurrences(of: "currentColor", with: "black")
    guard let img = NSImage(data: Data(s.utf8)) else { return nil }
    img.isTemplate = true
    img.size = NSSize(width: 15, height: 15)
    glyphs[svg] = img
    return img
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

/// The Track S logo, as a template image for the menu bar.
let logoImage: NSImage = {
    let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24"><path d="M17.5 6.2C15.6 4 8 3.6 8 8.2c0 4.6 9 3.4 9 8 0 4.5-7.2 4.4-9.6 2.2" fill="none" stroke="black" stroke-width="2.1" stroke-linecap="round"/><circle cx="17.5" cy="6.2" r="2"/></svg>"#
    let img = NSImage(data: Data(svg.utf8)) ?? NSImage(systemSymbolName: "s.circle", accessibilityDescription: "Spotter")!
    img.isTemplate = true
    img.size = NSSize(width: 18, height: 18)
    return img
}()

/// SPOTTER_SHOTS=<dir>: save each bar item as <id>.png when it is drawn (checks without Screen Recording permission)
func shoot(_ v: NSView, to dir: String, as id: String) {
    guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
    v.cacheDisplay(in: v.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(id + ".png"))
}

/// SPOTTER_SHOTS: the home window and the popover too (as <name>.png), a moment after they change
func snap(_ v: WKWebView?, as name: String, after: Double = 0.8) {
    guard let dir = ProcessInfo.processInfo.environment["SPOTTER_SHOTS"], let v else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + after) {
        v.takeSnapshot(with: nil) { img, _ in
            guard let img, let t = img.tiffRepresentation, let rep = NSBitmapImageRep(data: t) else { return }
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }
}

final class App: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, UNUserNotificationCenterDelegate {
    static var shared: App!
    var panel: Panel!
    var web: WKWebView!
    var server: Server!
    var logo: NSStatusItem!
    var items: [String: NSStatusItem] = [:]
    var names: [String: String] = [:]
    var pendingGo: String?
    var itemOrder: [String] = []
    var bars: [String: [String: Any]] = [:]
    var hotkeys: [EventHotKeyRef] = []
    var hotkeyTargets: [UInt32: String] = [:]
    var lastKeys: [String: Any] = [:]
    var recording = false
    var monitor: Any?
    var localMonitor: Any?
    var shown = false
    var arriving: Set<String> = []
    var emptyItem: NSMenuItem!
    // the home window (web/home.html): the engine page sends its state here, the home page sends its buttons back
    var home: NSWindow?
    var homeWeb: WKWebView?
    var homeState = ""
    var homeReady = false
    lazy var whatsapp = WhatsApp()
    var whatsappOn: Bool { UserDefaults.standard.bool(forKey: "whatsapp") }
    var activity: NSObjectProtocol?
    let pad: CGFloat = 16

    func applicationDidFinishLaunching(_ note: Notification) {
        App.shared = self
        // the Claude Code hook waits for Allow or Deny only while this process is alive
        try? FileManager.default.createDirectory(at: Claude.dir, withIntermediateDirectories: true)
        try? String(getpid()).write(to: Claude.dir.appendingPathComponent("app.pid"), atomically: true, encoding: .utf8)
        // keep the page's timers running while no popover is open
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Spotters stay live")

        logo = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        logo.button?.image = logoImage
        logo.button?.toolTip = "Spotter"
        let menu = NSMenu()
        emptyItem = menu.addItem(withTitle: "No spotters yet", action: nil, keyEquivalent: "")
        emptyItem.isEnabled = false
        emptyItem.isHidden = true
        menu.addItem(withTitle: "Open Spotter", action: #selector(showHome), keyEquivalent: "o").target = self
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
        mainMenu()
        showHome()  // every launch: the bar items arrive, then the home window opens

        installHotkeyHandler()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Not shown (Spotter has no menu bar of its own), but it gives the home window and the popover's editor
    /// the usual keys: ⌘W, ⌘Q, copy, paste, undo, select all.
    func mainMenu() {
        let main = NSMenu(), app = NSMenu(), edit = NSMenu(title: "Edit"), win = NSMenu(title: "Window")
        app.addItem(withTitle: "Quit Spotter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for (t, a, k) in [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: t, action: Selector(a), keyEquivalent: k)
        }
        win.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        for m in [app, edit, win] { let i = NSMenuItem(); i.submenu = m; main.addItem(i) }
        NSApp.mainMenu = main
    }

    /// opening the app again (Finder, Spotlight) shows the window, so a hidden Spotter icon is never a dead end
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showHome(); return true }

    /// The home window: a live list of every spotter, and the welcome with the template picker on first launch.
    @objc func showHome() {
        if home == nil {
            let config = WKWebViewConfiguration()
            config.setURLSchemeHandler(server, forURLScheme: "spotter")
            config.userContentController.add(self, name: "home")
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 540), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            w.title = "Spotter"
            w.titlebarAppearsTransparent = true
            w.backgroundColor = nativeChrome
            w.minSize = NSSize(width: 520, height: 420)
            w.isReleasedWhenClosed = false
            w.center()
            w.setFrameAutosaveName("SpotterHome")
            let v = WKWebView(frame: w.contentView!.bounds, configuration: config)
            v.setValue(false, forKey: "drawsBackground")
            if #available(macOS 13.3, *) { v.isInspectable = true }
            w.contentView = v
            v.load(URLRequest(url: URL(string: "spotter://app/home.html?app=1")!))
            home = w; homeWeb = v
        }
        NSApp.activate(ignoringOtherApps: true)
        home?.makeKeyAndOrderFront(nil)
    }

    /// the titlebar takes the page's own background (--bg-solid), so the window reads as one surface
    let nativeChrome = NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(srgbRed: 0x28/255, green: 0x28/255, blue: 0x2c/255, alpha: 1) : NSColor(srgbRed: 0xf6/255, green: 0xf6/255, blue: 0xf8/255, alpha: 1) }
    /// the app theme's window colour: {bg: "rgb(…)" or "" for Native, dark}
    func chrome(_ m: [String: Any]) {
        guard let w = home else { return }
        // "rgb(r, g, b)" as the page computed it
        let n = (m["bg"] as? String ?? "").split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        if n.count >= 3 {
            w.backgroundColor = NSColor(srgbRed: n[0] / 255, green: n[1] / 255, blue: n[2] / 255, alpha: 1)
            w.appearance = NSAppearance(named: m["dark"] as? Bool == true ? .darkAqua : .aqua)
        } else { w.backgroundColor = nativeChrome; w.appearance = nil }
    }

    /// a view the engine asked the window to show (New spotter), once the page is ready
    func flushGo() { if homeReady, let v = pendingGo { pendingGo = nil; homeWeb?.evaluateJavaScript("homeGo(\(quoted(v)))", completionHandler: nil); snap(homeWeb, as: "home", after: 1.5) } }

    func pushHome() { if homeReady, !homeState.isEmpty { homeWeb?.evaluateJavaScript("homeState(\(homeState))", completionHandler: nil); snap(homeWeb, as: "home", after: 1.5) } }

    func load() {
        let maxh = Int((NSScreen.main?.visibleFrame.height ?? 900) * 0.85)
        web.load(URLRequest(url: URL(string: "spotter://app/demo.html?app=1&maxh=\(maxh)")!))
    }

    func js(_ code: String) { web.evaluateJavaScript(code, completionHandler: nil) }
    func quoted(_ s: String) -> String { String(data: try! JSONSerialization.data(withJSONObject: [s]), encoding: .utf8)!.dropFirst().dropLast().description }

    // MARK: messages from the page

    func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "home" {
            guard let m = message.body as? [String: Any], let what = m["do"] as? String else { return }
            switch what {
            case "ready": homeReady = true; pushHome(); flushGo()
            case "folder": openFolder()
            case "chrome": chrome(m)
            case "reload": reload()
            case "notifprefs": if let u = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") { NSWorkspace.shared.open(u) }
            case "whatsapp":
                if m["on"] as? Bool == true { UserDefaults.standard.set(true, forKey: "whatsapp"); whatsapp.show(chat: "") }
                else { if whatsappOn { whatsapp.window.orderOut(nil); whatsapp.web.load(URLRequest(url: URL(string: "about:blank")!)) }; UserDefaults.standard.set(false, forKey: "whatsapp") }
            case "recording":
                // the key recorder needs the keys itself: global hotkeys pause while it listens
                recording = m["on"] as? Bool == true
                if recording { hotkeys.forEach { UnregisterEventHotKey($0) }; hotkeys = []; hotkeyTargets = [:] } else { registerKeys(lastKeys) }
            default: if let d = try? JSONSerialization.data(withJSONObject: m) { js("spotterNative.home(\(String(decoding: d, as: UTF8.self)))") }
            }
            return
        }
        guard let m = message.body as? [String: Any], let type = m["type"] as? String else { return }
        if ProcessInfo.processInfo.environment["SPOTTER_DEBUG"] != nil, let d = try? JSONSerialization.data(withJSONObject: m) { print(String(decoding: d, as: UTF8.self)); fflush(stdout) }
        switch type {
        case "bars": updateBars(m["items"] as? [[String: Any]] ?? [])
        case "home": if let st = m["state"], let d = try? JSONSerialization.data(withJSONObject: st) { homeState = String(decoding: d, as: UTF8.self); pushHome() }
        case "keys": registerKeys(m)
        case "homeGo": pendingGo = m["view"] as? String; showHome(); flushGo()
        case "prefs": logo.isVisible = m["show_icon"] as? Bool ?? true
        case "size": showPanel(what: m["what"] as? String ?? "pop", id: m["id"] as? String ?? "", w: m["w"] as? CGFloat ?? 440, h: m["h"] as? CGFloat ?? 300)
        case "closed": hidePanel()
        case "call": call(id: m["id"] as? String ?? "", tone: m["tone"] as? String ?? "run", peek: m["peek"] as? String ?? "")
        case "notify": notify(id: m["id"] as? String ?? "", title: m["title"] as? String ?? "Spotter", body: m["body"] as? String ?? "")
        case "webapp": UserDefaults.standard.set(true, forKey: "whatsapp"); whatsapp.show(chat: m["chat"] as? String ?? "")
        case "copy": if let t = m["text"] as? String { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string) }
        case "url": if let s = m["url"] as? String, let u = URL(string: s), ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
        default: break
        }
    }

    // MARK: menu bar items, one per spotter, in the bar order of settings.json (left to right)

    func updateBars(_ list: [[String: Any]]) {
        let ids = list.compactMap { $0["id"] as? String }
        for it in list { if let id = it["id"] as? String { names[id] = it["name"] as? String ?? id } }
        emptyItem.isHidden = !ids.isEmpty
        let fresh = ids.filter { !itemOrder.contains($0) && items[$0] == nil }
        if ids != itemOrder {
            items.values.forEach { NSStatusBar.system.removeStatusItem($0) }
            items = [:]
            // a new status item appears left of the others, so create them right to left
            for id in ids.reversed() {
                let it = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                it.button?.target = self
                it.button?.action = #selector(clicked(_:))
                it.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
                it.button?.identifier = NSUserInterfaceItemIdentifier(id)
                items[id] = it
            }
            itemOrder = ids
        }
        for b in list { if let id = b["id"] as? String { bars[id] = b; draw(id) } }
        // new items arrive one after another, left to right: a fade and a 4 pt drop from the top edge
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for (i, id) in ids.filter(fresh.contains).enumerated() {
            guard let button = items[id]?.button else { continue }
            arriving.insert(id)
            button.alphaValue = 0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06 * Double(i)) { [weak self] in
                guard let self else { return }
                NSAnimationContext.runAnimationGroup({ c in
                    c.duration = 0.38
                    c.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
                    button.animator().alphaValue = self.alpha(id)
                }, completionHandler: { self.arriving.remove(id); self.draw(id) })
                if !reduce {
                    button.wantsLayer = true
                    let drop = CABasicAnimation(keyPath: "transform.translation.y")
                    drop.fromValue = 4; drop.toValue = 0; drop.duration = 0.38
                    drop.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
                    button.layer?.add(drop, forKey: "arrive")
                }
            }
        }
    }

    /// loading, paused or not linked items sit at 55%
    func alpha(_ id: String) -> CGFloat { let b = bars[id] ?? [:]; return (b["loading"] as? Bool ?? false) || b["state"] as? String == "idle" ? 0.55 : 1 }

    func draw(_ id: String, peek: String = "", tone: String = "") {
        guard let b = bars[id], let button = items[id]?.button else { return }
        let state = b["state"] as? String ?? "", count = b["badge"] as? Int ?? 0
        // an empty svg is bar.icon "none": no image at all (the page then always shows a label)
        let svg = b["svg"] as? String ?? ""
        button.image = svg.isEmpty ? nil : glyph(svg) ?? NSImage(systemSymbolName: "circle", accessibilityDescription: nil)
        // the parts the page drew in its bar item, left to right: value, progress sliver, label; then the badge and the state dot
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let title = NSMutableAttributedString()
        func add(_ s: NSAttributedString) { title.append(gap(title.length == 0 ? 3 : 5)); title.append(s) }
        for p in b["parts"] as? [[String: Any]] ?? [] {
            if let v = p["n"] as? String { add(NSAttributedString(string: v, attributes: [.font: font])) }
            if let f = p["sliver"] as? Double { add(inline(sliver(f), font)) }
            if let l = p["l"] as? String { add(NSAttributedString(string: l, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.secondaryLabelColor])) }
        }
        if count > 0 { add(inline(badge(count), font)) }
        if state == "warn" || state == "bad" { add(inline(dot(state == "bad" ? .systemRed : .systemYellow), font)) }
        if !peek.isEmpty {
            let colors: [String: NSColor] = ["warn": .systemOrange, "bad": .systemRed, "good": .systemGreen, "run": .controlAccentColor]
            add(NSAttributedString(string: peek, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: colors[tone] ?? NSColor.labelColor]))
        }
        button.attributedTitle = title
        button.imagePosition = button.image == nil ? .noImage : title.length == 0 ? .imageOnly : .imageLeft
        if let dir = ProcessInfo.processInfo.environment["SPOTTER_SHOTS"] { DispatchQueue.main.async { shoot(button, to: dir, as: id) } }
        if !arriving.contains(id) { button.alphaValue = alpha(id) }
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
        if NSApp.currentEvent?.type == .rightMouseUp { return itemMenu(id, sender) }
        js("spotterNative.open(\(quoted(id)))")
    }
    /// right-click on a bar item: Open, Edit, Remove
    func itemMenu(_ id: String, _ button: NSStatusBarButton) {
        js("spotterNative.close()")
        let menu = NSMenu()
        for (title, act) in [("Open", "open"), ("Edit…", "edit"), ("Remove…", "remove")] {
            if act == "remove" { menu.addItem(.separator()) }
            let mi = menu.addItem(withTitle: title, action: #selector(itemAction(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = [act, id]
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }
    @objc func itemAction(_ mi: NSMenuItem) {
        guard let a = mi.representedObject as? [String], a.count == 2 else { return }
        let (act, id) = (a[0], a[1])
        if act == "remove" {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Remove “\(names[id] ?? id)”?"
            alert.informativeText = "It leaves the menu bar. Its file moves to .trash in the spotters folder, so you can bring it back."
            alert.addButton(withTitle: "Remove")
            alert.addButton(withTitle: "Cancel")
            alert.buttons[0].hasDestructiveAction = true
            if alert.runModal() != .alertFirstButtonReturn { return }
        }
        if let d = try? JSONSerialization.data(withJSONObject: ["do": act, "id": id]) { js("spotterNative.home(\(String(decoding: d, as: UTF8.self)))") }
    }
    @objc func newSpotter() { js("spotterNative.open('new')") }
    @objc func switcher() { js("spotterNative.key('switcher')") }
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
            // open: fade in and settle 8 pt down, like a menu bar popover; reduced motion: fade only. The window stays put
            // and its content layer moves (on the render server), which is smoother than animating the window's frame.
            shown = true
            panel.setFrame(target, display: true)
            panel.alphaValue = 0
            let ease = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1), d = reduce ? 0.16 : 0.34
            NSAnimationContext.runAnimationGroup { c in
                c.duration = d
                c.timingFunction = ease
                panel.animator().alphaValue = 1
            }
            if !reduce, let v = panel.contentView {
                v.wantsLayer = true
                let a = CABasicAnimation(keyPath: "transform")
                a.fromValue = CATransform3DMakeTranslation(0, 8, 0)
                a.toValue = CATransform3DIdentity
                a.duration = d
                a.timingFunction = ease
                v.layer?.add(a, forKey: "open")
            }
        }
        panel.ignoresMouseEvents = false
        snap(web, as: what == "switch" ? "switcher" : "pop-" + id)
        // a non-activating panel takes keys without bringing Spotter forward: the app you are in stays in front
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(web)
        if localMonitor == nil {
            // a click in Spotter's own windows (the home window) also counts as outside; the popover and the bar items do not
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] e in
                guard let self else { return e }
                // by place: on macOS 26 a status item's window doesn't match the window its clicks carry
                let at = NSEvent.mouseLocation
                let own = ([self.logo] + Array(self.items.values)).contains { $0?.button?.window?.frame.contains(at) == true }
                if e.window !== self.panel && !own { self.js("spotterNative.close()") }
                return e
            }
        }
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
        if let m = localMonitor { NSEvent.removeMonitor(m); localMonitor = nil }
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
        // close: fade and lift 4 pt, a little quicker than opening
        let ease = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.6, 1), d = 0.24
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let v = panel.contentView {
            v.wantsLayer = true
            let a = CABasicAnimation(keyPath: "transform")
            a.fromValue = CATransform3DIdentity
            a.toValue = CATransform3DMakeTranslation(0, 4, 0)
            a.duration = d
            a.timingFunction = ease
            a.fillMode = .forwards
            a.isRemovedOnCompletion = false
            v.layer?.add(a, forKey: "close")
        }
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = d
            c.timingFunction = ease
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in self?.panel.contentView?.layer?.removeAnimation(forKey: "close"); park() })
    }

    // MARK: global keys: the switcher, ⌥1–9 by bar order, and each spotter's own hotkey

    func installHotkeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            if let target = App.shared.hotkeyTargets[hk.id] {
                App.shared.js("spotterNative.key(\(App.shared.quoted(target)))")
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func registerKeys(_ m: [String: Any]) {
        lastKeys = m
        if recording { return }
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

    /// SPOTTER_DEBUG_JS: a script to run in the page once it has loaded (for checks)
    func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        guard debug, let code = ProcessInfo.processInfo.environment["SPOTTER_DEBUG_JS"] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { w.evaluateJavaScript(code) { r, e in print("debug js ->", r ?? "nil", e.map { "\($0)" } ?? ""); fflush(stdout) } }
    }

    func webView(_ w: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.targetFrame?.isMainFrame != false, let u = action.request.url, u.scheme != "spotter" {
            if ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
            return decisionHandler(.cancel)
        }
        decisionHandler(.allow)
    }
}

// MARK: - Claude Code: hooks append every session event to ~/.config/spotter/claude/events.jsonl; the page turns them into
// sessions. For a PermissionRequest the hook waits (20 s by default, the number in claude/wait) for Allow or Deny from
// the menu bar, then Claude Code asks in the terminal as usual. Installed only when the user clicks Connect Claude Code.

enum Claude {
    static let dir = spotDir.deletingLastPathComponent().appendingPathComponent("claude")
    static let events = dir.appendingPathComponent("events.jsonl")
    /// the plugin's hook (claude-plugin/ in this repo, installed with /plugin) touches this file each time it runs
    static var installed: Bool { FileManager.default.fileExists(atPath: dir.appendingPathComponent("seen").path) }

    /// The last events (at most 256 KB); the log is trimmed to its newest half once it passes 2 MB.
    static func snapshot() -> [String: Any] {
        var lines: [String] = []
        if let h = try? FileHandle(forReadingFrom: events) {
            let size = (try? h.seekToEnd()) ?? 0
            try? h.seek(toOffset: size > 262_144 ? size - 262_144 : 0)
            let data = (try? h.readToEnd()) ?? Data()
            try? h.close()
            lines = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
            if size > 262_144 { lines.removeFirst() }  // probably cut mid-line
            if size > 2_000_000 { try? (lines.suffix(800).joined(separator: "\n") + "\n").write(to: events, atomically: true, encoding: .utf8) }
        }
        return ["installed": installed, "lines": lines.suffix(800).map { $0 }, "now": Int(Date().timeIntervalSince1970)]
    }

    /// Asks in a native dialog, showing what Claude wants to run (from the event with this rid).
    static func confirmAllow(rid: String) -> Bool {
        let line = (snapshot()["lines"] as? [String])?.last { $0.contains("\"rid\":\"\(rid)\"") }
        let e = line.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }?["e"] as? [String: Any]
        let i = e?["tool_input"] as? [String: Any]
        let what = (i?["command"] ?? i?["file_path"] ?? i?["url"]) as? String ?? e?["tool_name"] as? String ?? "its request"
        NSApp.activate()
        let a = NSAlert()
        a.messageText = "Allow Claude Code?"
        a.informativeText = String(what.prefix(300))
        a.addButton(withTitle: "Allow")
        a.addButton(withTitle: "Cancel")
        return a.runModal() == .alertFirstButtonReturn
    }

    static func answer(rid: String, decision: String) -> Bool {
        let d = dir.appendingPathComponent("answers")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return (try? decision.write(to: d.appendingPathComponent(rid), atomically: true, encoding: .utf8)) != nil
    }

    /// Waits up to 1.5 s for the hook to take the answer (it renames the file to claim it). If it doesn't, takes the
    /// answer back with a rename too, so exactly one side wins and Spotter never reports a decision Claude didn't get.
    static func confirm(rid: String, done: @escaping (Bool) -> Void) {
        let f = dir.appendingPathComponent("answers/\(rid)").path
        DispatchQueue.global().async {
            for _ in 0..<15 where FileManager.default.fileExists(atPath: f) { usleep(100_000) }
            let taken = rename(f, f + ".withdrawn") != 0  // gone: the hook claimed it
            if !taken { unlink(f + ".withdrawn") }
            DispatchQueue.main.async { done(taken) }
        }
    }

}

// MARK: - WhatsApp Web, hosted in its own window. Spotter only reads: the unread count from the page title, and each sender,
// preview and photo from the notifications WhatsApp Web raises itself. It never sends and never marks anything read.

/// Runs inside WhatsApp Web before its own code: a Notification that reports to Spotter, and the page state every 1.5 s.
let waShim = #"""
(() => {
  const post = m => { try { window.webkit.messageHandlers.wa.postMessage(m) } catch {} };
  const toData = async u => { try { if (!u) return ''; const b = await (await fetch(u)).blob(); if (b.size > 150000) return '';
    return await new Promise(r => { const f = new FileReader(); f.onload = () => r(f.result); f.readAsDataURL(b) }) } catch { return '' } };
  class SpotterNotification extends EventTarget {
    constructor(title, o = {}) { super(); this.title = String(title || ''); this.body = String(o.body || ''); this.onclick = null;
      toData(o.icon).then(pic => post({ type: 'note', title: this.title, body: this.body, pic })) }
    close() {}
    static requestPermission(cb) { cb && cb('granted'); return Promise.resolve('granted') }
  }
  SpotterNotification.permission = 'granted';
  Object.defineProperty(window, 'Notification', { value: SpotterNotification, configurable: true, writable: true });
  let last = '';
  setInterval(() => {
    const state = document.querySelector('#pane-side') ? 'linked' : document.querySelector('canvas') ? 'not_linked' : 'loading';
    const m = { type: 'title', title: document.title, state }, j = JSON.stringify(m);
    if (j !== last) { last = j; post(m) }
  }, 1500);
})();
"""#

final class WhatsApp: NSObject, WKScriptMessageHandler, NSWindowDelegate {
    var window: NSWindow!
    var web: WKWebView!
    var state = "loading", unread = 0, lastFrom = ""
    var chats: [[String: Any]] = []  // newest first, only what notifications told us since the chats were last read

    override init() {
        super.init()
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()  // the linked-device login survives restarts
        config.userContentController.add(self, name: "wa")
        config.userContentController.addUserScript(WKUserScript(source: waShim, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 760), configuration: config)
        // WhatsApp Web only serves browsers it supports; this is Safari's own user agent
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "WhatsApp"
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.center()
        window.setFrameAutosaveName("SpotterWhatsApp")
        window.delegate = self
        web.load(URLRequest(url: URL(string: "https://web.whatsapp.com")!))
    }

    var snapshot: [String: Any] { ["state": state, "unread": unread, "last_from": lastFrom, "chats": chats] }

    /// Bring the window up; with a chat name, try to open that chat (best effort: WhatsApp's page may change).
    func show(chat: String) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if web.url?.host != "web.whatsapp.com" { web.load(URLRequest(url: URL(string: "https://web.whatsapp.com")!)) }
        guard !chat.isEmpty, let q = try? JSONSerialization.data(withJSONObject: [chat]), let arg = String(data: q, encoding: .utf8) else { return }
        web.evaluateJavaScript("(() => { const n = \(arg)[0]; const el = [...document.querySelectorAll('#pane-side span[title]')].find(s => s.title === n); el?.click() })()")
    }

    func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let m = message.body as? [String: Any] else { return }
        if m["type"] as? String == "title" {
            state = m["state"] as? String ?? state
            let title = m["title"] as? String ?? ""
            let n = title.range(of: #"^\((\d+)\)"#, options: .regularExpression).flatMap { Int(title[$0].dropFirst().dropLast()) } ?? 0
            if n == 0 && unread > 0 { for i in chats.indices { chats[i]["count"] = 0 } }  // read in WhatsApp
            unread = n
            return
        }
        guard m["type"] as? String == "note", let title = m["title"] as? String, !title.isEmpty else { return }
        var who = "", text = m["body"] as? String ?? "", group = 0
        if let r = text.range(of: #"^[^:\n]{1,40}: "#, options: .regularExpression) {  // groups: "Arjun: Deploying at 10"
            who = String(text[r].dropLast(2)); text = String(text[r.upperBound...]); group = 1
        }
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        let time = f.string(from: Date())
        var chat = chats.first { $0["name"] as? String == title } ?? ["name": title, "count": 0, "lines": [[Any]](), "group": group, "pic": ""]
        chats.removeAll { $0["name"] as? String == title }
        chat["count"] = (chat["count"] as? Int ?? 0) + 1
        chat["time"] = time
        chat["group"] = max(chat["group"] as? Int ?? 0, group)
        chat["lines"] = Array(((chat["lines"] as? [[Any]] ?? []) + [[who, text, "", "", time]]).suffix(6))
        if let pic = m["pic"] as? String, pic.hasPrefix("data:image/") { chat["pic"] = pic }
        chats.insert(chat, at: 0)
        chats = Array(chats.prefix(20))
        lastFrom = title
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { sender.orderOut(nil); return false }  // keep running in the background
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
