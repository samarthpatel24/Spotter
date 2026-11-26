"""Spotter dev server: serve the demo, proxy JSON sources (local or online), and mirror local pages so elements can be clipped.
Run: python3 serve.py [port]   then open http://127.0.0.1:8791/demo.html

/api/proxy?url=http://127.0.0.1:8790/data   -> fetch any http(s) URL (no CORS needed)
/api/frameable?url=https://example.com      -> {"frameable": bool}: may this page be shown in an iframe?
/mirror/8790/                               -> page on 127.0.0.1:8790, same-origin with the demo
Requests a mirrored page makes for its own absolute paths (e.g. fetch("/data")) are
forwarded to the same port, found via the Referer header.
Pages are only mirrored from 127.0.0.1 / localhost: a mirrored page runs with the demo's origin.
/page?url=https://...                         -> an online page for clipping, with its scripts switched off:
its HTML and CSS load (a <base> points at the site) under a CSP sandbox with no scripts, forms or plugins,
so it can be picked from like a local page but can never call the spotter API.
/api/spotters                               -> GET: every spotter file {dir, fresh, files: [{id, text, mtime}]}
/api/spotters/<id>                          -> PUT: write <id>.json (a JSON object), DELETE: move it to .trash/
/api/settings                               -> PUT: write settings.json (bar order, switcher shortcut, quiet hours)
Spotter files live in ~/.config/spotter/spotters (or $SPOTTER_DIR), the folder the Mac app will watch;
settings.json sits next to that folder.
The server binds 127.0.0.1 only, and the spotter API answers only this page (Host and Origin checked),
so other websites cannot read or change the files.
"""
import html, http.server, json, os, re, sys, time, urllib.parse, urllib.request

LOCAL = {"127.0.0.1", "localhost", "::1"}
DIR = os.path.abspath(os.path.expanduser(os.environ.get("SPOTTER_DIR", "~/.config/spotter/spotters")))
DESIGN = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "design")
SETTINGS = os.path.join(os.path.dirname(DIR), "settings.json")
ID = re.compile(r"^[a-z0-9][a-z0-9_-]{0,63}$")
MAX = 256 * 1024
UA = {"User-Agent": "Mozilla/5.0 (Macintosh) Spotter/0.1"}


def revision(path):
    """FNV-1a of the file's bytes, as the page computes it, or "none" for a missing or empty file."""
    try:
        data = open(path, "rb").read()
    except OSError:
        return "none"
    if not data:
        return "none"
    h = 0x811C9DC5
    for b in data:
        h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
    return format(h, "x")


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

    def page(self, url):
        t = urllib.parse.urlsplit(url)
        if t.scheme not in ("http", "https") or not t.hostname or t.hostname in LOCAL:
            return self.send_error(400, "url must be an online http(s) page")
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=8) as r:
                ctype, final, raw = r.headers.get("Content-Type", ""), r.geturl(), r.read(5 * 1024 * 1024)
                charset = r.headers.get_content_charset() or "utf-8"
        except Exception:
            return self.send_error(502, "could not load that page")
        if "html" not in ctype:
            return self.send_error(415, "that address is not a web page")
        base = f'<base href="{html.escape(final, quote=True)}">'
        doc, n = re.subn(r"<head\b[^>]*>", lambda m: m[0] + base, raw.decode(charset, errors="replace"), count=1, flags=re.I)
        body = (doc if n else base + doc).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        # no scripts, forms, popups or plugins: the page shares this origin, so it must never run code
        self.send_header("Content-Security-Policy", "sandbox allow-same-origin; script-src 'none'; object-src 'none'")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def translate_path(self, path):
        """/design/... are the design pages in ../design; everything else is this folder."""
        p = urllib.parse.unquote(urllib.parse.urlsplit(path).path)
        if p.startswith("/design/"):
            root = os.path.realpath(DESIGN)
            f = os.path.realpath(os.path.join(root, p[len("/design/"):]))
            return f if f.startswith(root + os.sep) else os.path.join(root, "missing")
        return super().translate_path(path)

    def send_json(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def same_page(self, write=False):
        """Only this page may use the spotter API: Host blocks DNS rebinding, Origin blocks other sites."""
        port = self.server.server_address[1]
        ok = {f"127.0.0.1:{port}", f"localhost:{port}"}
        origin = self.headers.get("Origin")
        if self.headers.get("Host") not in ok or (origin or write) and origin not in {f"http://{h}" for h in ok}:
            self.send_json(403, {"error": "only the Spotter page may do this"})
            return False
        return True

    def spotters(self):
        fresh = not os.path.isdir(DIR)
        os.makedirs(DIR, exist_ok=True)
        files = []
        for name in sorted(os.listdir(DIR)):
            id_, ext = os.path.splitext(name)
            if ext != ".json" or not ID.match(id_):
                continue
            path = os.path.join(DIR, name)
            with open(path, encoding="utf-8", errors="replace") as f:
                files.append({"id": id_, "text": f.read(MAX + 1)[:MAX], "mtime": os.path.getmtime(path)})
        settings = open(SETTINGS, encoding="utf-8").read(MAX) if os.path.exists(SETTINGS) else ""
        self.send_json(200, {"dir": DIR.replace(os.path.expanduser("~"), "~", 1), "fresh": fresh, "files": files, "settings": settings})

    def write_json(self, path):
        """Write the request body to path, atomically, if it is one JSON object of at most 256 KB
        and the file is still at the revision the page edited (X-Spotter-Expect)."""
        if not (self.headers.get("Content-Type") or "").startswith("application/json"):
            return self.send_json(415, {"error": "send JSON"})
        n = int(self.headers.get("Content-Length") or 0)
        if n > MAX:
            return self.send_json(413, {"error": "a spotter file is at most 256 KB"})
        text = self.rfile.read(n).decode("utf-8")
        try:
            if not isinstance(json.loads(text), dict):
                raise ValueError
        except ValueError:
            return self.send_json(400, {"error": "the file must hold one JSON object"})
        expect = self.headers.get("X-Spotter-Expect")
        if expect is not None and expect != revision(path):
            return self.send_json(409, {"error": "the file changed on disk"})
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = os.path.join(os.path.dirname(path), "." + os.path.basename(path) + ".tmp")
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, path)  # atomic: a watcher never sees half a file
        self.send_json(200, {"path": os.path.basename(path), "mtime": os.path.getmtime(path)})

    def file_id(self):
        m = re.match(r"^/api/spotters/([^/]+)$", urllib.parse.urlsplit(self.path).path)
        id_ = urllib.parse.unquote(m[1]) if m else ""
        if not ID.match(id_):
            self.send_json(400, {"error": "a spotter id is lowercase letters, digits, - and _"})
            return None
        return id_

    def do_PUT(self):
        if not self.same_page(write=True):
            return
        if urllib.parse.urlsplit(self.path).path == "/api/settings":
            return self.write_json(SETTINGS)
        if id_ := self.file_id():
            self.write_json(os.path.join(DIR, id_ + ".json"))

    def do_DELETE(self):
        if not self.same_page(write=True) or not (id_ := self.file_id()):
            return
        path = os.path.join(DIR, id_ + ".json")
        if not os.path.exists(path):
            return self.send_json(404, {"error": "no such spotter"})
        trash = os.path.join(DIR, ".trash")
        os.makedirs(trash, exist_ok=True)
        os.replace(path, os.path.join(trash, f"{id_}-{time.strftime('%Y%m%d-%H%M%S')}.json"))
        self.send_json(200, {"id": id_, "trashed": True})

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        if u.path == "/api/spotters":
            return self.same_page() and self.spotters()
        q = f"?{u.query}" if u.query else ""
        m = re.match(r"^/mirror/(\d+)(/.*)?$", u.path)
        if m:
            return self.forward(f"http://127.0.0.1:{m[1]}{m[2] or '/'}{q}")
        if u.path == "/page":
            return self.page(urllib.parse.parse_qs(u.query).get("url", [""])[0])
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
