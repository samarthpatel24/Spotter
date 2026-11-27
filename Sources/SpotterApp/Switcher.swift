import AppKit
import SwiftUI
import SpotterCore

/// The quick switcher: a glass panel near the top of the screen. Type to filter, ↑ ↓ to move, ↩ to open, Esc to close.
@MainActor final class Switcher {
    @Observable final class Model {
        var query = ""
        var selected = 0
    }

    let engine: Engine
    var onOpen: ((String) -> Void)?
    private var panel: Panel?
    private var monitor: Any?

    init(engine: Engine) { self.engine = engine }

    var isOpen: Bool { panel != nil }
    func toggle() { isOpen ? close() : open() }

    func open() {
        let model = Model()
        let p = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.isReleasedWhenClosed = false
        let view = SwitcherView(engine: engine, model: model, open: { [weak self] id in self?.close(); self?.onOpen?(id) }, close: { [weak self] in self?.close() })
        let host = NSHostingView(rootView: view.padding(Popover.pad))
        p.contentView = host
        let size = NSSize(width: 360 + Popover.pad * 2, height: 420 + Popover.pad * 2)
        let vf = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        p.setFrame(NSRect(x: vf.midX - size.width / 2, y: vf.maxY - vf.height * 0.12 - size.height + Popover.pad, width: size.width, height: size.height), display: true)
        p.alphaValue = 0
        panel = p
        NSApp.activate()
        p.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.16
            c.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
            p.animator().alphaValue = 1
        }
        if let dir = shotsDir { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { shootView(view, to: dir, as: "switcher"); shoot(host, to: dir, as: "switcher-live") } }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        guard let p = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.12
            p.animator().alphaValue = 0
        }, completionHandler: { p.orderOut(nil) })
    }
}

struct SwitcherView: View {
    let engine: Engine
    @Bindable var model: Switcher.Model
    let open: (String) -> Void
    let close: () -> Void
    @FocusState private var focused: Bool

    /// Name or id containing the query; names starting with it first.
    var matches: [Spotter] {
        let q = model.query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return engine.store.spotters }
        let hit = engine.store.spotters.filter { $0.name.lowercased().contains(q) || $0.id.contains(q) }
        return hit.filter { $0.name.lowercased().hasPrefix(q) } + hit.filter { !$0.name.lowercased().hasPrefix(q) }
    }

    var body: some View {
        let list = matches, sel = min(model.selected, max(0, list.count - 1))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find a spotter", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($focused)
                    .onSubmit { if list.indices.contains(sel) { open(list[sel].id) } }
                    .onKeyPress(.downArrow) { model.selected = list.isEmpty ? 0 : (sel + 1) % list.count; return .handled }
                    .onKeyPress(.upArrow) { model.selected = list.isEmpty ? 0 : (sel + list.count - 1) % list.count; return .handled }
                    .onKeyPress(.escape) { close(); return .handled }
                    .onChange(of: model.query) { model.selected = 0 }
            }
            .padding(.horizontal, 12).frame(height: 44)
            Divider().opacity(0.5)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                            Row(spotter: s, shown: engine.shown[s.id], slot: engine.store.settings.slots && i < 9 && model.query.isEmpty ? i + 1 : nil, selected: i == sel)
                                .id(s.id)
                                .onTapGesture { open(s.id) }
                                .onHover { if $0 { model.selected = i } }
                        }
                        if list.isEmpty {
                            Text(engine.store.spotters.isEmpty ? "No spotters yet. Add a file to the spotters folder." : "No spotter matches “\(model.query)”.")
                                .font(.callout).foregroundStyle(.secondary).padding(.vertical, 20)
                        }
                    }
                    .padding(6)
                }
                .onChange(of: sel) { if list.indices.contains(sel) { scroll.scrollTo(list[sel].id) } }
            }
            Divider().opacity(0.5)
            HStack(spacing: 14) {
                Text("↩ Open"); Text("↑↓ Move"); Text("esc Close")
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
            .padding(.horizontal, 14).frame(height: 30)
        }
        .frame(width: 360)
        .frame(maxHeight: 420, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear { focused = true }
    }

    struct Row: View {
        let spotter: Spotter, shown: Engine.Shown?, slot: Int?, selected: Bool
        var body: some View {
            let look = Look.of(spotter), st = shown?.state
            let figure = shown?.bar.parts.compactMap { if case let .number(n) = $0 { n } else { nil } }.joined(separator: " ") ?? ""
            HStack(spacing: 10) {
                Image(systemName: symbol(spotter.icon ?? "dot"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Color.accentColor : .white)
                    .frame(width: 24, height: 24)
                    .background(selected ? Color.white : look.accent, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(spotter.name).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                Spacer(minLength: 8)
                if !figure.isEmpty { Text(figure).font(.system(size: 13, weight: .semibold)).monospacedDigit() }
                if let st, !st.text.isEmpty, st.tone == .warn || st.tone == .bad {
                    Text(st.text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(selected ? .white : look.tone(st.tone))
                }
                if let slot { Text("⌥\(slot)").font(.system(size: 11.5)).foregroundStyle(selected ? .white.opacity(0.8) : .secondary) }
            }
            .padding(.horizontal, 8).frame(height: 38)
            .foregroundStyle(selected ? .white : .primary)
            .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
    }
}
