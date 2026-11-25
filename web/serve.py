"""Spotter dev server: serve the demo, proxy JSON sources (local or online), and mirror local pages so elements can be clipped.
Run: python3 serve.py [port]   then open http://127.0.0.1:8791/demo.html

/api/proxy?url=http://127.0.0.1:8790/data   -> fetch any http(s) URL (no CORS needed)
/api/frameable?url=https://example.com      -> {"frameable": bool}: may this page be shown in an iframe?
/mirror/8790/                               -> page on 127.0.0.1:8790, same-origin with the demo
Requests a mirrored page makes for its own absolute paths (e.g. fetch("/data")) are
forwarded to the same port, found via the Referer header.
Pages are only mirrored from 127.0.0.1 / localhost: a mirrored page runs with the demo's origin,
so online pages are never mirrored (they are shown in ordinary cross-origin iframes instead).
The server binds 127.0.0.1 only.
"""
import http.server, json, os, re, sys, urllib.parse, urllib.request

LOCAL = {"127.0.0.1", "localhost", "::1"}
UA = {"User-Agent": "Mozilla/5.0 (Macintosh) Spotter/0.1"}


def frameable(url):
    """False when X-Frame-Options or CSP frame-ancestors forbid embedding the page elsewhere."""
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=5) as r:
        xfo = (r.headers.get("X-Frame-Options") or "").strip().lower()
        csp = (r.headers.get("Content-Security-Policy") or "").lower()
    if xfo in ("deny", "sameorigin"):
        return False
    m = re.search(r"frame-ancestors([^;]*)", csp)
    return not (m and "*" not in m[1])


class Handler(http.server.SimpleHTTPRequestHandler):
    def forward(self, url):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=6) as r:
                body, code, ctype = r.read(), r.status, r.headers.get("Content-Type", "application/octet-stream")
        except Exception:
            body, code, ctype = b'{"error":"unreachable"}', 502, "application/json"
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        q = f"?{u.query}" if u.query else ""
        m = re.match(r"^/mirror/(\d+)(/.*)?$", u.path)
        if m:
            return self.forward(f"http://127.0.0.1:{m[1]}{m[2] or '/'}{q}")
        if u.path == "/api/proxy":
            url = urllib.parse.parse_qs(u.query).get("url", [""])[0]
            t = urllib.parse.urlsplit(url)
            if t.scheme not in ("http", "https") or not t.hostname:
                return self.send_error(400, "url must be http(s)")
            return self.forward(url)
        if u.path == "/api/frameable":
            url = urllib.parse.parse_qs(u.query).get("url", [""])[0]
            if urllib.parse.urlsplit(url).scheme not in ("http", "https"):
                return self.send_error(400, "url must be http(s)")
            try:
                ok = frameable(url)
            except Exception:
                ok = False
            body = json.dumps({"frameable": ok}).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers()
            return self.wfile.write(body)
        ref = re.search(r"/mirror/(\d+)/", self.headers.get("Referer", ""))
        if ref and not os.path.exists(self.translate_path(u.path)):
            return self.forward(f"http://127.0.0.1:{ref[1]}{u.path}{q}")
        return super().do_GET()

    def log_message(self, *a):
        pass


os.chdir(os.path.dirname(os.path.abspath(__file__)))
port = int(sys.argv[1]) if len(sys.argv) > 1 else 8791
print(f"http://127.0.0.1:{port}/demo.html")
http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
