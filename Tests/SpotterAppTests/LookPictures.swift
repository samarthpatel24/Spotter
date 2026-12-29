import AppKit
import SwiftUI
import Testing
@testable import SpotterApp
import SpotterCore

/// Not a check: draws the popovers the website, docs and README show, with the app's own views, so the pictures can't
/// show what the app doesn't have. Runs only from tools/capture-looks.sh, which gives it a folder of its own.
@MainActor @Suite(.enabled(if: ProcessInfo.processInfo.environment["SPOTTER_LOOKS"] != nil)) struct LookPictures {
    static let ci = ##"""
    {"name": "CI · api main", "icon": "branch", "sources": {"ci": {"url": "file://DATA", "every": "1s"}}, "status": {"word": "status"},
     "subtitle": "= 'build #' + d.build + ' · ' + d.commit", "blocks": [
      {"id": "time", "type": "value", "title": "Build time", "value": "total_s", "fmt": "mmss"},
      {"id": "stages", "type": "table", "title": "Stages", "rows": "stages", "columns": [
        {"label": "Stage", "value": "name"}, {"label": "Now", "value": "now_s", "fmt": "mmss", "fig": true, "cls": "state", "align": "right"},
        {"label": "Last", "value": "last_s", "fmt": "mmss", "align": "right"}, {"label": "Best", "value": "best_s", "fmt": "mmss", "align": "right", "cls": "= 'best'"}]},
      {"id": "recent", "type": "table", "title": "Recent builds", "rows": "recent", "columns": [
        {"label": "Build", "value": "build"}, {"label": "Time", "value": "time_s", "fmt": "mmss", "cls": "state", "align": "right"},
        {"label": "Result", "value": "result", "fmt": "badge", "align": "right"}]}]}
    """##
    static let ciData = ##"""
    {"build": 482, "commit": "a1f9c3e", "status": "running", "total_s": 97,
     "stages": [{"name": "Lint", "now_s": 19, "last_s": 21, "best_s": 18, "state": "good"}, {"name": "Test", "now_s": 78, "last_s": 124, "best_s": 107, "state": "run"},
      {"name": "Build", "now_s": null, "last_s": 58, "best_s": 55}, {"name": "Deploy", "now_s": null, "last_s": 44, "best_s": 40}],
     "recent": [{"build": "#481", "time_s": 231, "result": "pass", "state": "best"}, {"build": "#480", "time_s": 252, "result": "pass"},
      {"build": "#479", "time_s": 96, "result": "fail", "state": "bad"}, {"build": "#478", "time_s": 238, "result": "pass"}]}
    """##
    static let routine = ##"""
    {"name": "Routine", "icon": "check", "blocks": [{"id": "water", "type": "counter", "title": "Water", "goal": 8, "step": 1, "unit": "glasses"},
      {"id": "reading", "type": "counter", "title": "Reading", "goal": 30, "step": 5, "unit": "min"},
      {"id": "morning", "type": "checklist", "title": "Morning routine", "items": ["Meds", "Stretch 10 min", "Journal", "Plan top 3"]}]}
    """##
    static let focus = ##"{"name": "Focus", "icon": "timer", "blocks": [{"id": "timer", "type": "timer", "title": "Focus", "focus": "25m", "break": "5m", "goal": 6}]}"##

    /// Session files as `spotter hook` writes them, the first one waiting for Allow or Deny.
    static func sessions(_ now: Double) -> [String] {
        [##"{"agent": "claude-code", "project": "docs-site", "status": "needs_you", "asked": \##(now - 6), "ask": "Wants to run a command", "cmd": "npm install sharp", "rid": "00000000-0000-4000-8000-000000000001", "answer_by": \##(now + 600), "last": \##(now)}"##,
         ##"{"agent": "claude-code", "project": "api-server", "status": "working", "started": \##(now - 840), "action": "Editing list.ts", "files": [["list.ts", 3], ["types.ts", 1]], "last": \##(now)}"##,
         ##"{"agent": "codex", "project": "web", "status": "working", "started": \##(now - 130), "action": "Running npm test", "files": [], "last": \##(now)}"##,
         ##"{"agent": "claude-code", "project": "mobile-app", "status": "done", "started": \##(now - 1500), "ended": \##(now - 540), "action": "Finished", "files": [["TabBar.tsx", 2], ["theme.ts", 1], ["App.tsx", 1]], "last": \##(now - 540)}"##]
    }

    /// The System look is Liquid Glass, which loses its colours without a real desktop behind it. So this is PopoverView's
    /// layout, from the same header, blocks and footer, on a plain light ground. Keep it in step with PopoverView.
    static func plain(_ engine: Engine, _ id: String) -> some View {
        var look = Look.system
        look.ground = Color(white: 0.965)
        look.dark = false
        let s = engine.store.spotter(id)
        return VStack(alignment: .leading, spacing: 12) {
            Header(spotter: s, shown: engine.shown[id], look: look)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array((s?.blocks ?? []).enumerated()), id: \.offset) { i, b in
                    if i > 0 { look.line.frame(height: 0.5) }
                    BlockView(block: b, spotter: id, data: s?.data(engine.runner.readings[id], for: b), engine: engine, look: look)
                }
            }
            Footer(spotter: s, reading: s?.sources.first.flatMap { engine.runner.reading(id, $0.key) }, look: look) {}
        }
        .padding(14).frame(width: 320, alignment: .leading).foregroundStyle(look.fg).modifier(Ground(look: look))
    }

    @Test func draw() async throws {
        let out = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SPOTTER_LOOKS"]!)
        let dir = SpotterStore.defaultDir, root = dir.deletingLastPathComponent(), data = root.appending(path: "ci-data.json")
        try #require(ProcessInfo.processInfo.environment["SPOTTER_DIR"] != nil)  // never the real folder
        for d in [dir, Agents.dir] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        func write(_ s: String, _ u: URL) throws { try s.write(to: u, atomically: true, encoding: .utf8) }
        for (i, s) in Self.sessions(Date().timeIntervalSince1970).enumerated() { try write(s, Agents.dir.appending(path: "s\(i).json")) }
        try write(Self.ciData, data)
        try write(Self.ci.replacingOccurrences(of: "DATA", with: data.path), dir.appending(path: "ci.json"))
        try write(Self.routine, dir.appending(path: "routine.json"))
        try write(Self.focus, dir.appending(path: "focus.json"))
        let agents = try #require(Templates.all.first { $0.id == "agents" }).text
        try write(agents.replacingOccurrences(of: "file://~/.config/spotter/agents", with: "file://" + Agents.dir.path), dir.appending(path: "agents.json"))

        let engine = Engine(store: SpotterStore(dir: dir))
        for _ in 0..<100 where engine.runner.readings["ci"] == nil || engine.runner.readings["agents"] == nil { try await Task.sleep(for: .milliseconds(50)) }
        try #require(engine.runner.readings["ci"] != nil && engine.runner.readings["agents"] != nil)
        try await Task.sleep(for: .milliseconds(300))
        for (theme, id) in Look.names.keys.sorted().flatMap({ t in ["ci", "routine", "focus"].map { (t, $0) } }) + [("system", "agents")] {
            // drawn through a real view, never shown: ImageRenderer smears the shadows
            let host = NSHostingView(rootView: Group {
                if theme == "system" { Self.plain(engine, id) } else { PopoverView(engine: engine, id: id, scrolls: false, theme: theme) { _ in } }
            }.clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)))
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .aqua)
            w.backgroundColor = .clear
            w.isOpaque = false
            w.contentView = host
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            let size = host.bounds.size, scale = 888 / size.width  // 888 px wide, the size the pages lay out
            let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 888, pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                                                    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            rep.size = size
            host.cacheDisplay(in: host.bounds, to: rep)
            try #require(rep.representation(using: .png, properties: [:])).write(to: out.appending(path: "\(theme)-\(id).png"))
        }
        engine.runner.pause()
    }
}
