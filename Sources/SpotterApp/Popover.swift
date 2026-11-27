import AppKit
import SwiftUI
import SpotterCore

/// Borderless and transparent: the SwiftUI view draws the popover (glass or a look's ground) and its shadow.
final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Shown or not: the content springs in from the top edge and fades, on the GPU, while the window itself stays put.
/// Reduce Motion: a fade only.
@MainActor @Observable final class Presence {
    var on = false

    func show() { withAnimation(Self.reduce ? .easeOut(duration: 0.12) : .spring(duration: 0.3, bounce: 0.14)) { on = true } }
    func hide(then done: @escaping () -> Void) { withAnimation(.easeIn(duration: 0.12)) { on = false } completion: { done() } }
    static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

struct Appear: ViewModifier {
    let presence: Presence
    func body(content: Content) -> some View {
        let r = Presence.reduce, on = presence.on
        content
            .scaleEffect(on || r ? 1 : 0.94, anchor: .top)
            .offset(y: on || r ? 0 : -4)
            .opacity(on ? 1 : 0)
    }
}

/// The popover under a bar item. It never activates Spotter: the app you are in keeps focus, as with Control Center.
/// Follows its content's height with its top pinned under the bar; closes on Esc, a click outside, or its own item again.
@MainActor final class Popover {
    let engine: Engine
    let bar: Bar
    private(set) var openID: String?
    private var panel: Panel?
    private var anchor: NSRect = .zero
    private var monitors: [Any] = []
    private var presence = Presence()
    /// Room around the popover for its shadow.
    static let pad: CGFloat = 24

    init(engine: Engine, bar: Bar) {
        self.engine = engine
        self.bar = bar
    }

    func toggle(_ id: String) { openID == id ? close() : open(id) }

    func open(_ id: String) {
        close(animated: false)
        openID = id
        // under its item; an item the bar has no room for (behind the notch) has no place on screen: top centre instead
        let screen = NSScreen.main ?? NSScreen.screens[0]
        if let f = bar.button(id)?.window?.frame, NSScreen.screens.contains(where: { $0.frame.intersects(f) }) { anchor = f }
        else { anchor = NSRect(x: screen.visibleFrame.midX, y: screen.visibleFrame.maxY, width: 0, height: 0) }
        let p = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.isReleasedWhenClosed = false
        let presence = Presence()
        self.presence = presence
        let host = NSHostingView(rootView: PopoverView(engine: engine, id: id) { [weak self] size in self?.fit(size) }.modifier(Appear(presence: presence)).padding(Self.pad))
        host.sizingOptions = []
        p.contentView = host
        panel = p
        let size = host.fittingSize
        p.setFrame(frameFor(size), display: true)
        p.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { presence.show() }  // after the first frame, so the spring has a start
        if let dir = shotsDir { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [engine] in shootView(PopoverView(engine: engine, id: id) { _ in }, to: dir, as: "pop-" + id) } }
        watchOutside()
    }

    func close(animated: Bool = true) {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        openID = nil
        guard let p = panel else { return }
        panel = nil
        guard animated else { return p.orderOut(nil) }
        presence.hide { p.orderOut(nil) }
    }

    /// Centred under the item, its top 6 pt below the bar, kept on screen.
    private func frameFor(_ size: NSSize) -> NSRect {
        let vf = (NSScreen.screens.first { $0.frame.intersects(anchor.insetBy(dx: -1, dy: -1)) } ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        var x = anchor.midX - size.width / 2
        x = min(max(x, vf.minX + 8 - Self.pad), vf.maxX - size.width + Self.pad - 8)
        return NSRect(x: x, y: anchor.minY - 6 + Self.pad - size.height, width: size.width, height: size.height)
    }

    /// The content changed size: keep the top where it is.
    private func fit(_ content: CGSize) {
        guard let p = panel else { return }
        let size = NSSize(width: content.width + Self.pad * 2, height: content.height + Self.pad * 2)
        guard abs(size.height - p.frame.height) > 0.5 || abs(size.width - p.frame.width) > 0.5 else { return }
        p.setFrame(frameFor(size), display: true)
    }

    private func watchOutside() {
        // other apps: any click closes; a click on our own item is that item's (it toggles)
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] e in
            // local monitors run on the main thread; only plain values cross into it
            let esc = e.type == .keyDown && e.keyCode == 53, key = e.type == .keyDown, win = e.windowNumber
            let swallow = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                if esc { self.close(); return true }
                if !key, win != self.panel?.windowNumber, !self.bar.isOwn(NSApp.window(withWindowNumber: win)) { self.close() }
                return false
            }
            return swallow ? nil : e
        }) { monitors.append(m) }
    }
}

/// A SwiftUI view as a PNG over a desktop-like gradient (glass needs a real window behind it, so checks see the layout and colours).
@MainActor func shootView(_ v: some View, to dir: String, as name: String) {
    let r = ImageRenderer(content: v.padding(24).background(LinearGradient(colors: [.orange.opacity(0.5), .purple.opacity(0.5), .blue.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)))
    r.scale = 2
    guard let img = r.nsImage, let t = img.tiffRepresentation, let rep = NSBitmapImageRep(data: t) else { return }
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appending(path: name + ".png"))
}

// MARK: - the content

struct PopoverView: View {
    let engine: Engine
    let id: String
    let resized: (CGSize) -> Void

    var body: some View {
        let s = engine.store.spotter(id), look = Look.of(s), shown = engine.shown[id]
        VStack(alignment: .leading, spacing: 12) {
            Header(spotter: s, shown: shown, look: look)
            if let e = engine.store.errors[id] {
                Text(e).font(.callout).foregroundStyle(look.bad).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(engine.runner.pending.values.filter { $0.spotter == id }.sorted { $0.key < $1.key }, id: \.key) { r in
                Approval(request: r, look: look) { engine.runner.approve(r.key) }
            }
            if let s {
                ForEach(Array(s.blocks.enumerated()), id: \.offset) { _, b in
                    BlockView(block: b, data: s.data(engine.runner.readings[id], for: b), eval: engine.eval, look: look)
                }
            }
            Footer(spotter: s, reading: s?.sources.first.flatMap { engine.runner.reading(id, $0.key) }, look: look) { engine.runner.refresh(id) }
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
        .foregroundStyle(look.fg)
        .modifier(Ground(look: look))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
    }
}

/// System: Liquid Glass. Any other look: its own ground, a hairline and a shadow.
struct Ground: ViewModifier {
    let look: Look
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        if let g = look.ground {
            content
                .background(shape.fill(g))
                .overlay(shape.strokeBorder(look.line))
                .clipShape(shape)
                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                .environment(\.colorScheme, look.dark ? .dark : .light)
        } else {
            content.glassEffect(.regular, in: shape)
        }
    }
}

struct Header: View {
    let spotter: Spotter?, shown: Engine.Shown?, look: Look
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbol(spotter?.icon ?? "dot"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(look.accentFg)
                .frame(width: 28, height: 28)
                .background(look.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(look.caps ? (spotter?.name ?? "").uppercased() : spotter?.name ?? "")
                    .font(.system(size: 13.5, weight: look.titleWeight)).tracking(look.caps ? 0.8 : 0)
                Text(shown?.subtitle ?? "").font(.system(size: 11.5)).foregroundStyle(look.fg3).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let st = shown?.state, !st.text.isEmpty {
                HStack(spacing: 5) {
                    Circle().fill(look.tone(st.tone)).frame(width: 6, height: 6)
                    Text(st.text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(look.tone(st.tone))
                }
            }
        }
    }
}

/// A command, or a file outside Spotter's folder, waits for the user's OK. Only a click here (never a file or an agent) allows it.
struct Approval: View {
    let request: SourceRunner.Request, look: Look, allow: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This spotter wants to").font(.caption).foregroundStyle(look.fg3)
            Text(request.what).font(.system(size: 12, design: .monospaced)).lineLimit(3).truncationMode(.middle)
            HStack { Spacer(); Pill("Allow", look: look, primary: true, action: allow) }
        }
        .padding(10)
        .background(look.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// N2 draws value and progress; the other block types arrive in N4.
struct BlockView: View {
    let block: Spotter.Block, data: JSON?, eval: Evaluator, look: Look
    var body: some View {
        switch block.type {
        case "value":
            let v = block["value"] != nil ? eval.value(block["value"], data: data) : eval.value(block["history"], data: data)?.array?.last { $0.number?.isFinite == true }
            VStack(alignment: .leading, spacing: 2) {
                Text(Value.figure(v, fmt: block["fmt"]?.string, digits: block["digits"]?.number.map(Int.init)))
                    .font(.system(size: 30, weight: .semibold, design: look.figures)).monospacedDigit()
                    .contentTransition(.numericText())
                Text(block.title).font(.system(size: 12)).foregroundStyle(look.fg3)
            }
        case "progress":
            let v = eval.value(block["value"], data: data)?.number ?? 0, t = eval.value(block["total"], data: data)?.number ?? 0
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(block.title).font(.system(size: 12)).foregroundStyle(look.fg3)
                    Spacer()
                    Text("\(Value.figure(.number(v))) of \(Value.figure(.number(t)))").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                }
                ProgressView(value: t > 0 ? min(1, max(0, v / t)) : 0).tint(look.accent)
            }
        default:
            HStack {
                Text(block.title).font(.system(size: 12.5))
                Spacer()
                Text(block.type).font(.system(size: 11.5)).foregroundStyle(look.fg3)
            }
            .padding(.vertical, 6)
            .overlay(alignment: .top) { look.line.frame(height: 0.5) }
        }
    }
}

struct Footer: View {
    let spotter: Spotter?, reading: SourceRunner.Reading?, look: Look, refresh: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            if let at = reading?.at {
                TimelineView(.periodic(from: .now, by: 1)) { t in
                    Text("Updated \(ago(t.date.timeIntervalSince(at)))").font(.system(size: 11.5)).foregroundStyle(look.fg3)
                }
            } else if let e = reading?.error, !e.hasPrefix("waiting for your OK") {
                Text(e).font(.system(size: 11.5)).foregroundStyle(look.bad).lineLimit(2)
            }
            Spacer(minLength: 8)
            if spotter?.sources.isEmpty == false { Pill("Refresh", look: look, action: refresh) }
            if let link = spotter?.link, let u = URL(string: link) { Pill("Open", look: look, primary: true) { NSWorkspace.shared.open(u) } }
        }
        .padding(.top, 2)
    }

    func ago(_ s: Double) -> String {
        s < 60 ? "\(max(0, Int(s))) s ago" : s < 3600 ? "\(Int(s / 60)) min ago" : "\(Int(s / 3600)) h ago"
    }
}

struct Pill: View {
    let title: String, look: Look, primary: Bool, action: () -> Void
    init(_ title: String, look: Look, primary: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.look = look; self.primary = primary; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 11).frame(height: 26)
                .foregroundStyle(primary ? look.accentFg : look.fg)
                .background(primary ? look.accent : look.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
