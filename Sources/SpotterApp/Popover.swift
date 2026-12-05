import AppKit
import SwiftUI
import SpotterCore

/// Borderless and transparent: the SwiftUI view draws the popover (glass or a look's ground) and its shadow.
final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Shown or not: the content springs in from the top edge while the window fades. The fade is the window's, not the
/// content's: Liquid Glass drops out under a SwiftUI opacity, so the text would fade over bare desktop. Reduce Motion: a fade only.
@MainActor @Observable final class Presence {
    var on = false
    @ObservationIgnored private weak var window: NSWindow?

    /// Starts the window see-through: call before it is ordered in.
    init(_ window: NSWindow? = nil) {
        self.window = window
        window?.alphaValue = 0
    }

    func show() {
        fade(to: 1, Self.reduce ? 0.16 : 0.2, .easeOut)
        withAnimation(Self.reduce ? .easeOut(duration: 0.16) : .spring(duration: 0.42, bounce: 0.1)) { on = true }
    }
    func hide(then done: @escaping () -> Void) {
        fade(to: 0, 0.24, .easeInEaseOut)
        withAnimation(.smooth(duration: 0.24)) { on = false } completion: { done() }
    }
    private func fade(to a: CGFloat, _ d: Double, _ curve: CAMediaTimingFunctionName) {
        NSAnimationContext.runAnimationGroup { c in
            c.duration = d
            c.timingFunction = CAMediaTimingFunction(name: curve)
            window?.animator().alphaValue = a
        }
    }
    static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

struct Appear: ViewModifier {
    let presence: Presence
    func body(content: Content) -> some View {
        let r = Presence.reduce, on = presence.on
        content
            .scaleEffect(on || r ? 1 : 0.94, anchor: .top)
            .offset(y: on || r ? 0 : -4)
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
        let presence = Presence(p)
        self.presence = presence
        let host = NSHostingView(rootView: PopoverView(engine: engine, id: id) { [weak self] size in self?.fit(size) }.modifier(Appear(presence: presence)).padding(Self.pad))
        host.sizingOptions = []
        p.contentView = host
        panel = p
        let size = host.fittingSize
        p.setFrame(frameFor(size), display: true)
        p.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { presence.show() }  // after the first frame, so the spring has a start
        if let dir = shotsDir {  // once open, and again once slow blocks (clips) have loaded; or every so often for a series
            // SPOTTER_SHOTS_LIVE: the window as it is on screen, mid-animation included (no backdrop behind the glass)
            let shot: @MainActor @Sendable () -> Void
            if shotsLive { shot = { [host] in shoot(host, to: dir, as: "pop-" + id) } }   // shoot numbers it
            else { shot = { [engine] in shootView(PopoverView(engine: engine, id: id, scrolls: false) { _ in }, to: dir, as: shotName("pop-" + id)) } }
            if let every = shotsEvery { repeatShot(every, shot) } else { for t in [0.6, 6.0] { DispatchQueue.main.asyncAfter(deadline: .now() + t) { shot() } } }
        }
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
            MainActor.assumeIsolated { if let self, !self.bar.isOwn(at: NSEvent.mouseLocation) { self.close() } }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] e in
            // local monitors run on the main thread; only plain values cross into it
            let esc = e.type == .keyDown && e.keyCode == 53, key = e.type == .keyDown, win = e.windowNumber
            let swallow = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                if esc { self.close(); return true }
                if !key, win != self.panel?.windowNumber, !self.bar.isOwn(at: NSEvent.mouseLocation) { self.close() }
                return false
            }
            return swallow ? nil : e
        }) { monitors.append(m) }
    }
}

/// A SwiftUI view as a PNG over a desktop-like gradient (glass needs a real window behind it, so checks see the layout and colours).
@MainActor func shootView(_ v: some View, to dir: String, as name: String) {
    let r = ImageRenderer(content: v.padding(24).background(LinearGradient(colors: [.orange.opacity(0.5), .purple.opacity(0.5), .blue.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)))
    r.scale = shotsScale
    guard let img = r.nsImage, let t = img.tiffRepresentation, let rep = NSBitmapImageRep(data: t) else { return }
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appending(path: name + ".png"))
}

/// Runs `shot` now and then every `seconds` while the app runs (a SPOTTER_SHOTS_EVERY series).
@MainActor func repeatShot(_ seconds: Double, _ shot: @escaping @MainActor @Sendable () -> Void) {
    shot()
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { repeatShot(seconds, shot) }
}

// MARK: - the content

struct PopoverView: View {
    let engine: Engine
    let id: String
    /// Off only for check shots: ImageRenderer can't draw a ScrollView's content.
    var scrolls = true
    /// For the look gallery: this look instead of the spotter's, and only its first few blocks (no web pages, so the
    /// small copies don't each load one).
    var theme: String? = nil
    var firstBlocks: Int? = nil
    let resized: (CGSize) -> Void

    var body: some View {
        let s = engine.store.spotter(id), look = Look.of(s, theme: theme), shown = engine.shown[id]
        VStack(alignment: .leading, spacing: 12) {
            Header(spotter: s, shown: shown, look: look)
            if let e = engine.store.errors[id] {
                Text(e).font(.callout).foregroundStyle(look.bad).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(engine.runner.pending.values.filter { $0.spotter == id }.sorted { $0.key < $1.key }, id: \.key) { r in
                Approval(request: r, look: look) { engine.runner.approve(r.key) }
            }
            if let s, !s.blocks.isEmpty {
                let list = firstBlocks.map { Array(s.blocks.filter { !["page", "clip"].contains($0.type) }.prefix($0)) } ?? s.blocks
                let blocks = VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, b in
                        if i > 0 { look.line.frame(height: 0.5) }
                        BlockView(block: b, spotter: id, data: s.data(engine.runner.readings[id], for: b), engine: engine, look: look)
                    }
                }
                if scrolls {
                    ScrollView { blocks }
                        .scrollBounceBehavior(.basedOnSize)
                        .scrollIndicators(.never)
                        .frame(maxHeight: 560)
                        .fixedSize(horizontal: false, vertical: true)
                } else { blocks }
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
                    Text(st.text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(look.tone(st.tone)).lineLimit(1)
                }
                .layoutPriority(1)  // the state word stays whole; the line under the name truncates instead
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

struct Footer: View {
    let spotter: Spotter?, reading: SourceRunner.Reading?, look: Look, refresh: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            if let at = reading?.at {
                TimelineView(.periodic(from: .now, by: 1)) { t in
                    Text("Updated \(ago(t.date.timeIntervalSince(at)))").font(.system(size: 11.5)).monospacedDigit().foregroundStyle(look.fg3)
                }
            } else if let e = reading?.error, !e.hasPrefix("waiting for your OK") {
                Text(e).font(.system(size: 11.5)).foregroundStyle(look.bad).lineLimit(2)
            }
            Spacer(minLength: 8)
            if spotter?.sources.isEmpty == false { Pill("Refresh", look: look, action: refresh) }
            if let u = webURL(spotter?.link) { Pill("Open", look: look, primary: true) { NSWorkspace.shared.open(u) } }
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
        Button(title, action: action).buttonStyle(PillStyle(look: look, primary: primary))
    }
}

/// A pill that answers a press: a little smaller and a shade deeper while held.
struct PillStyle: ButtonStyle {
    let look: Look, primary: Bool
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 11).frame(height: 28)
            .foregroundStyle(primary ? look.accentFg : look.fg)
            .background(primary ? look.accent : look.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .brightness(c.isPressed ? (look.dark ? 0.08 : -0.06) : 0)
            .scaleEffect(c.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: c.isPressed)
            .contentShape(Rectangle())
    }
}
