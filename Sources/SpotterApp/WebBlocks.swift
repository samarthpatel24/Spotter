import SwiftUI
import WebKit
import SpotterCore

/// http and https only: a spotter file can't point a web view at a file or a custom scheme.
func webURL(_ s: String?) -> URL? {
    guard let s, let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased() ?? "") else { return nil }
    return u
}

/// A web view that keeps nothing: no cookies or storage left behind.
@MainActor func quietWebView(width: CGFloat, scripts: Bool, setup: (WKWebViewConfiguration) -> Void = { _ in }) -> WKWebView {
    let c = WKWebViewConfiguration()
    setup(c)
    c.websiteDataStore = .nonPersistent()
    c.defaultWebpagePreferences.allowsContentJavaScript = scripts
    let w = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: 900), configuration: c)
    w.setValue(false, forKey: "drawsBackground")
    return w
}

struct LinksBlock: View {
    let b: Spotter.Block, look: Look
    var body: some View {
        let items = (b["items"]?.array ?? []).compactMap { x -> (String, URL)? in webURL(x["url"]?.string).map { (x["label"]?.string ?? $0.host() ?? "", $0) } }
        Section(title: b.title, aside: "\(items.count)", look: look) {
            VStack(spacing: 2) {
                ForEach(items.indices, id: \.self) { i in
                    let (label, url) = items[i]
                    Button { NSWorkspace.shared.open(url) } label: {
                        HStack(spacing: 9) {
                            Text(String(label.prefix(1)).uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(look.accentFg)
                                .frame(width: 22, height: 22).background(look.accent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Text(label).font(.system(size: 12.5)).lineLimit(1)
                            Spacer()
                            Text(url.host() ?? "").font(.system(size: 11)).foregroundStyle(look.fg3).lineLimit(1)
                        }
                        .padding(.vertical, 4).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - page

struct PageBlock: View {
    let b: Spotter.Block, look: Look
    var body: some View {
        let url = webURL(b["url"]?.string), h = b["height"]?.number ?? 300, w = b["width"]?.number ?? 408
        Section(title: b.title, aside: url?.host() ?? "", look: look) {
            if let url {
                LivePage(url: url, layoutWidth: w, zoom: b["zoom"]?.number)
                    .frame(height: h)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(look.line))
            } else { Nothing(text: "A page needs an http or https url", look: look) }
        }
    }
}

/// Lays the page out at `layoutWidth` and scales it to fit the popover (or by `zoom`). Like a clip, only a page on
/// this Mac runs its scripts; a link you click opens in the browser.
struct LivePage: NSViewRepresentable {
    let url: URL, layoutWidth: Double, zoom: Double?
    final class Loaded: NSObject, WKNavigationDelegate {
        var url: URL?, pending: DispatchWorkItem?
        // per navigation, so a new address or a local page that redirects online gets the right setting
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, preferences: WKWebpagePreferences,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
            if a.navigationType == .linkActivated, let u = webURL(a.request.url?.absoluteString) {
                NSWorkspace.shared.open(u)
                return decisionHandler(.cancel, preferences)
            }
            preferences.allowsContentJavaScript = a.request.url.map(Local.onThisMac) ?? false
            decisionHandler(.allow, preferences)
        }
    }
    func makeCoordinator() -> Loaded { Loaded() }
    func makeNSView(context: Context) -> WKWebView {
        let w = quietWebView(width: layoutWidth, scripts: Local.onThisMac(url))
        w.navigationDelegate = context.coordinator
        w.load(URLRequest(url: url))
        context.coordinator.url = url
        return w
    }
    func updateNSView(_ w: WKWebView, context: Context) {
        let c = context.coordinator
        if c.url != url {  // a new address: load it once typing pauses, not on every keystroke
            c.url = url
            c.pending?.cancel()
            let load = DispatchWorkItem { [weak w, url] in w?.load(URLRequest(url: url)) }
            c.pending = load
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: load)
        }
        let fit = zoom ?? min(1, w.bounds.width > 0 ? w.bounds.width / layoutWidth : 292 / layoutWidth)
        if abs(w.pageZoom - fit) > 0.01 { w.pageZoom = fit }
    }
}

// MARK: - clip

/// One element of a web page: the page is laid out off screen with its own scripts off, then just that element is
/// snapshotted. Taken each time the popover opens. `style` changes how it looks (see `restyle` and `ClipLook`).
struct ClipBlock: View {
    let b: Spotter.Block, look: Look
    @Bindable var shot: ClipShot
    var body: some View {
        let style = b["style"], bg = style?["background"]?.string
        Section(title: b.title, aside: b["selector"]?.string ?? "", look: look) {
            switch shot.state {
            case .loading: Nothing(text: "Loading \(webURL(b["page"]?.string)?.host() ?? "")…", look: look)
            case let .failed(why): Nothing(text: why, look: look)
            case let .image(img):
                let z = (b["zoom"]?.number ?? 1) * (style?["zoom"]?.number ?? 1)  // never blown up past its own size unless the file asks
                Shrink(by: min(1, style?["zoom"]?.number ?? 1)) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: img.size.width * z, maxHeight: img.size.height * z)
                }
                    .modifier(ClipColors(colors: style?["colors"]?.string, accent: look.accent))
                    .padding(style?["padding"]?.number ?? 0)
                    .background(bg == "dark" ? Color(white: 0.11) : .clear)
                    .clipShape(RoundedRectangle(cornerRadius: style?["corners"]?.number ?? 8, style: .continuous))
            }
        }
        .task(id: [b["page"]?.string, b["selector"]?.string, bg].map { $0 ?? "" }.joined(separator: " ")) {
            if case .loading = shot.state {} else {  // edited: retake once typing pauses
                try? await Task.sleep(for: .milliseconds(600))
                if Task.isCancelled { return }
            }
            let page = webURL(b["page"]?.string)
            repeat {  // a page on this Mac stays live: taken again every few seconds while the popover is open
                await shot.take(page: page, selector: b["selector"]?.string, width: b["width"]?.number ?? 1280, background: bg)
                guard let page, Local.onThisMac(page) else { return }
                try? await Task.sleep(for: .seconds(5))
            } while !Task.isCancelled
        }
    }
}

/// Loads a page off screen and waits for it.
@MainActor class PageLoader: NSObject, WKNavigationDelegate {
    private var loaded: CheckedContinuation<Bool, Never>?
    func load(_ w: WKWebView, _ page: URL) async -> Bool {
        w.navigationDelegate = self
        return await withCheckedContinuation { c in loaded = c; w.load(URLRequest(url: page)) }
    }
    nonisolated func webView(_ w: WKWebView, didFinish n: WKNavigation!) { MainActor.assumeIsolated { loaded?.resume(returning: true); loaded = nil } }
    nonisolated func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { MainActor.assumeIsolated { loaded?.resume(returning: false); loaded = nil } }
    nonisolated func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { MainActor.assumeIsolated { loaded?.resume(returning: false); loaded = nil } }
}

@MainActor @Observable final class ClipShot: PageLoader {
    enum State { case loading, failed(String), image(NSImage) }
    var state = State.loading
    @ObservationIgnored private var web: WKWebView?

    func take(page: URL?, selector: String?, width: Double, background: String? = nil) async {
        guard let page, let selector, !selector.isEmpty else { state = .failed("A clip needs a page (an http or https address) and a selector"); return }
        // scripts run only for pages on this Mac (a local dashboard draws its charts with them); online pages stay a quiet snapshot
        let local = Local.onThisMac(page)
        let w = quietWebView(width: width, scripts: local)
        web = w
        guard await load(w, page) else { state = .failed("\(page.host() ?? "The page") didn't load"); return }
        try? await Task.sleep(for: .milliseconds(local ? 1200 : 400))  // fonts and images settle; a local page's scripts draw
        if let background, background != "page" { _ = try? await w.evaluateJavaScript("(\(restyle))(\(JSON.string(selector).compact()), \(JSON.string(background).compact()))") }
        let js = "(() => { const e = document.querySelector(\(JSON.string(selector).compact())); if (!e) return null; const r = e.getBoundingClientRect(); return [r.x + scrollX, r.y + scrollY, r.width, r.height]; })()"
        guard let r = try? await w.evaluateJavaScript(js) as? [Double], r.count == 4, r[2] > 0, r[3] > 0 else { state = .failed("Nothing on the page matches \(selector)"); return }
        w.frame.size.height = max(900, r[1] + r[3])
        let cfg = WKSnapshotConfiguration()
        cfg.rect = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
        if let img = try? await w.takeSnapshot(configuration: cfg) { state = .image(img) } else { state = .failed("The clip couldn't be taken") }
        web = nil
    }
}

/// The parts of a page a snip could show, read as a clip sees the page (scripts off), for the on-device model to choose
/// from: at most 60, top of the page first.
@MainActor final class PageOutline: PageLoader {
    private var web: WKWebView?
    func read(_ page: URL, width: Double = 1280) async -> [Draft.Part] {
        let w = quietWebView(width: width, scripts: false)
        web = w
        defer { web = nil }
        guard await load(w, page) else { return [] }
        try? await Task.sleep(for: .milliseconds(300))
        guard let s = try? await w.evaluateJavaScript(Self.script) as? String, let d = s.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([Draft.Part].self, from: d)) ?? []
    }

    static let script = """
    (() => { \(selectorJS)
      const out = [], skip = ['script', 'style', 'noscript', 'svg', 'path', 'br', 'link', 'meta'];
      const walk = (e, depth) => {
        for (const c of e.children) {
          if (out.length >= 60 || depth > 5 || skip.includes(c.localName)) continue;
          const r = c.getBoundingClientRect();
          if (r.width < 40 || r.height < 16) continue;
          const text = (c.innerText || '').replace(/\\s+/g, ' ').trim().slice(0, 90);
          const links = c.querySelectorAll('a').length, pics = c.querySelectorAll('img, svg, picture').length;
          if (text || pics) out.push({ selector: path(c), what: '<' + c.localName + '>' + (c.id ? ' id ' + c.id : '') + ', ' + Math.round(r.width) + '×' + Math.round(r.height) + ' at the top + ' + Math.round(r.top + scrollY) + ', ' + links + ' links, ' + pics + ' images: ' + text });
          walk(c, depth + 1);
        }
      };
      walk(document.body, 0);
      return JSON.stringify(out);
    })()
    """
}

/// Offers its content a fraction of the width it's offered: a zoom below 1 that works even when the content is already
/// fitted to the popover.
struct Shrink: Layout {
    let by: Double
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width.map { $0 * by }, height: nil)) ?? .zero
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: b.height))
    }
}

struct ClipColors: ViewModifier {
    let colors: String?, accent: Color
    func body(content: Content) -> some View {
        switch colors {
        case "mono": content.grayscale(1)
        case "accent": content.grayscale(1).colorMultiply(accent)
        case "invert": content.colorInvert().hueRotation(.degrees(180))
        default: content
        }
    }
}

/// Before a clip is taken: "none" clears the part's light backgrounds and its outline; "dark" turns them dark and dark
/// text light. Either way the page behind the part goes, so its round corners show through. Off-screen copy only.
let restyle = """
(sel, mode) => {
  const root = document.querySelector(sel); if (!root) return;
  const lum = c => { const m = (c || '').match(/[\\d.]+/g); if (!m || (m[3] !== undefined && +m[3] === 0)) return null; return (0.2126 * m[0] + 0.7152 * m[1] + 0.0722 * m[2]) / 255; };
  const set = (e, k, v) => e.style.setProperty(k, v, 'important');
  for (const e of [root, ...root.querySelectorAll('*')]) {
    const cs = getComputedStyle(e), bl = lum(cs.backgroundColor);
    if (bl !== null && bl > 0.75) set(e, 'background-color', mode === 'dark' ? '#1c1c1e' : 'transparent');
    if (mode === 'dark') {
      const tl = lum(cs.color); if (tl !== null && tl < 0.45) set(e, 'color', '#f2f2f7');
      if ((lum(cs.borderTopColor) ?? 0) > 0.75) set(e, 'border-color', 'rgba(255,255,255,.12)');
    }
  }
  if (mode === 'dark' && lum(getComputedStyle(root).backgroundColor) === null) set(root, 'background-color', '#1c1c1e');
  if (mode === 'none') { set(root, 'border-color', 'transparent'); set(root, 'box-shadow', 'none'); }
  for (let e = root.parentElement; e; e = e.parentElement) set(e, 'background', 'transparent');  // round corners show through
}
"""

// MARK: - picking a part

/// `name(e)`: a short name for an element; `path(e)`: the shortest selector, from the element up, that matches only it.
let selectorJS = """
const name = e => {
  if (e.id) return '#' + CSS.escape(e.id);
  let s = e.localName; const cls = [...e.classList].slice(0, 2);
  if (cls.length) s += '.' + cls.map(CSS.escape).join('.');
  const p = e.parentElement;
  if (p && [...p.children].filter(c => c.matches(s)).length > 1) s += ':nth-of-type(' + ([...p.children].filter(c => c.localName === e.localName).indexOf(e) + 1) + ')';
  return s;
};
const path = e => {
  const parts = [];
  for (let x = e; x && x !== document.documentElement; x = x.parentElement) {
    parts.unshift(name(x));
    const s = parts.join(' > ');
    if (document.querySelectorAll(s).length === 1) return s;
  }
  return parts.join(' > ');
};
"""

/// Picks a part of a page by clicking it: the page is shown as the clip will see it (laid out at the clip's width, its
/// own scripts off); hovering names each part, a click picks it, Bigger and Smaller step out and in.
@MainActor @Observable final class PagePicker: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    var selector: String
    @ObservationIgnored let web: WKWebView
    @ObservationIgnored private var loaded = false

    init(page: URL, width: Double, selector: String) {
        self.selector = selector
        let js = Self.script
        web = quietWebView(width: 960, scripts: false) { c in
            c.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        }
        super.init()
        web.configuration.userContentController.add(self, contentWorld: .defaultClient, name: "pick")
        web.navigationDelegate = self
        web.setValue(true, forKey: "drawsBackground")
        web.pageZoom = 960 / width
        web.load(URLRequest(url: page))
    }

    func done() { web.configuration.userContentController.removeScriptMessageHandler(forName: "pick", contentWorld: .defaultClient) }
    func step(_ way: String) { web.evaluateJavaScript("__spotterPick.\(way)()", in: nil, in: .defaultClient) }

    nonisolated func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        MainActor.assumeIsolated { if let s = m.body as? String { selector = s } }
    }
    /// The first load only: links and forms on the page don't navigate.
    nonisolated func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        MainActor.assumeIsolated { decisionHandler(loaded || a.targetFrame?.isMainFrame == false ? .cancel : .allow) }
    }
    nonisolated func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        MainActor.assumeIsolated {
            loaded = true
            if !selector.isEmpty { w.evaluateJavaScript("__spotterPick.show(\(JSON.string(selector).compact()))", in: nil, in: .defaultClient) }
        }
    }

    static let script = """
    (() => {
      const mk = css => { const d = document.createElement('div'); d.style.cssText = 'pointer-events:none;z-index:2147483647;display:none;border-radius:4px;' + css; document.documentElement.append(d); return d; };
      const hov = mk('position:fixed;outline:2px solid #0a84ff;background:rgba(10,132,255,.08)');
      const tag = mk('position:fixed;background:#0a84ff;color:#fff;font:12px ui-monospace,Menlo,monospace;padding:2px 6px');
      const sel = mk('position:absolute;outline:3px solid #0a84ff;box-shadow:0 0 0 99999px rgba(0,0,0,.28)');
      const own = e => e === hov || e === tag || e === sel;
      \(selectorJS)
      const box = (o, e, fixed) => { const r = e.getBoundingClientRect(); Object.assign(o.style, { display: 'block', left: (r.left + (fixed ? 0 : scrollX)) + 'px', top: (r.top + (fixed ? 0 : scrollY)) + 'px', width: r.width + 'px', height: r.height + 'px' }); return r; };
      let cur = null;
      const pick = e => { if (!e || own(e) || e === document.documentElement) return; cur = e; box(sel, e, false); webkit.messageHandlers.pick.postMessage(path(e)); };
      addEventListener('mousemove', ev => {
        const e = ev.target; if (!e || own(e) || e === document.documentElement || e === document.body) { hov.style.display = tag.style.display = 'none'; return; }
        const r = box(hov, e, true); tag.textContent = name(e);
        Object.assign(tag.style, { display: 'block', left: Math.max(0, r.left) + 'px', top: Math.max(0, r.top - 22) + 'px' });
      }, true);
      addEventListener('click', ev => { ev.preventDefault(); ev.stopPropagation(); pick(ev.target); }, true);
      window.__spotterPick = {
        bigger() { if (cur && cur.parentElement && cur.parentElement !== document.documentElement) pick(cur.parentElement); },
        smaller() { const c = cur && [...cur.children].find(c => !own(c)); if (c) pick(c); },
        show(s) { try { pick(document.querySelector(s)); } catch (e) {} }
      };
    })();
    """
}

struct PagePickerView: View {
    let picker: PagePicker
    let use: (String) -> Void, cancel: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            WebHost(web: picker.web).frame(width: 960, height: 600)
            Divider()
            HStack(spacing: 8) {
                Text(picker.selector.isEmpty ? "Click a part of the page" : picker.selector)
                    .font(.system(.body, design: .monospaced)).lineLimit(1).truncationMode(.head)
                    .foregroundStyle(picker.selector.isEmpty ? .secondary : .primary)
                Spacer()
                Button("Bigger") { picker.step("bigger") }.disabled(picker.selector.isEmpty)
                Button("Smaller") { picker.step("smaller") }.disabled(picker.selector.isEmpty)
                Button("Cancel", role: .cancel) { cancel() }.keyboardShortcut(.cancelAction)
                Button("Use This Part") { use(picker.selector) }.keyboardShortcut(.defaultAction).disabled(picker.selector.isEmpty)
            }
            .padding(12)
        }
        .onDisappear { picker.done() }
    }
}

struct WebHost: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ w: WKWebView, context: Context) {}
}
