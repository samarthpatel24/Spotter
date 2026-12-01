import SwiftUI
import WebKit
import SpotterCore

/// http and https only: a spotter file can't point a web view at a file or a custom scheme.
func webURL(_ s: String?) -> URL? {
    guard let s, let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased() ?? "") else { return nil }
    return u
}

/// A web view that keeps nothing (no cookies or storage left behind) and opens links in the browser.
@MainActor func quietWebView(width: CGFloat, scripts: Bool) -> WKWebView {
    let c = WKWebViewConfiguration()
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

/// Lays the page out at `layoutWidth` and scales it to fit the popover (or by `zoom`).
struct LivePage: NSViewRepresentable {
    let url: URL, layoutWidth: Double, zoom: Double?
    final class Loaded { var url: URL?; var pending: DispatchWorkItem? }
    func makeCoordinator() -> Loaded { Loaded() }
    func makeNSView(context: Context) -> WKWebView {
        let w = quietWebView(width: layoutWidth, scripts: true)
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
/// snapshotted. Taken each time the popover opens.
struct ClipBlock: View {
    let b: Spotter.Block, look: Look
    @Bindable var shot: ClipShot
    var body: some View {
        Section(title: b.title, aside: b["selector"]?.string ?? "", look: look) {
            switch shot.state {
            case .loading: Nothing(text: "Loading \(webURL(b["page"]?.string)?.host() ?? "")…", look: look)
            case let .failed(why): Nothing(text: why, look: look)
            case let .image(img):
                let z = b["zoom"]?.number ?? 1  // never blown up past its own size unless the file asks
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: img.size.width * z, maxHeight: img.size.height * z)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .task(id: (b["page"]?.string ?? "") + " " + (b["selector"]?.string ?? "")) {
            if case .loading = shot.state {} else {  // edited: retake once typing pauses
                try? await Task.sleep(for: .milliseconds(600))
                if Task.isCancelled { return }
            }
            await shot.take(page: webURL(b["page"]?.string), selector: b["selector"]?.string, width: b["width"]?.number ?? 1280) }
    }
}

@MainActor @Observable final class ClipShot: NSObject, WKNavigationDelegate {
    enum State { case loading, failed(String), image(NSImage) }
    var state = State.loading
    @ObservationIgnored private var web: WKWebView?
    @ObservationIgnored private var loaded: CheckedContinuation<Bool, Never>?

    func take(page: URL?, selector: String?, width: Double) async {
        guard let page, let selector, !selector.isEmpty else { state = .failed("A clip needs a page (an http or https address) and a selector"); return }
        let w = quietWebView(width: width, scripts: false)
        w.navigationDelegate = self
        web = w
        let ok = await withCheckedContinuation { c in loaded = c; w.load(URLRequest(url: page)) }
        guard ok else { state = .failed("\(page.host() ?? "The page") didn't load"); return }
        try? await Task.sleep(for: .milliseconds(400))  // fonts and images settle
        let js = "(() => { const e = document.querySelector(\(JSON.string(selector).compact())); if (!e) return null; const r = e.getBoundingClientRect(); return [r.x + scrollX, r.y + scrollY, r.width, r.height]; })()"
        guard let r = try? await w.evaluateJavaScript(js) as? [Double], r.count == 4, r[2] > 0, r[3] > 0 else { state = .failed("Nothing on the page matches \(selector)"); return }
        w.frame.size.height = max(900, r[1] + r[3])
        let cfg = WKSnapshotConfiguration()
        cfg.rect = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
        if let img = try? await w.takeSnapshot(configuration: cfg) { state = .image(img) } else { state = .failed("The clip couldn't be taken") }
        web = nil
    }

    nonisolated func webView(_ w: WKWebView, didFinish n: WKNavigation!) { MainActor.assumeIsolated { loaded?.resume(returning: true); loaded = nil } }
    nonisolated func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { MainActor.assumeIsolated { loaded?.resume(returning: false); loaded = nil } }
    nonisolated func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { MainActor.assumeIsolated { loaded?.resume(returning: false); loaded = nil } }
}

// MARK: - webapp

/// Hosting a web app (WhatsApp) natively waits on a product decision; until then the block says so and opens it.
struct WebAppBlock: View {
    let b: Spotter.Block, look: Look
    var body: some View {
        Section(title: b.title, look: look) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle").foregroundStyle(look.fg3)
                Text("The native app doesn’t host \(b["app"]?.string ?? "web apps") yet. Today’s app still does.").font(.system(size: 12)).foregroundStyle(look.fg2)
                Spacer(minLength: 4)
                if let u = webURL(b["url"]?.string) { Pill("Open", look: look) { NSWorkspace.shared.open(u) } }
            }
        }
    }
}
