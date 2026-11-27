# Contributing

Thanks for looking. Spotter is small on purpose: plain files, few moving parts, no build step for the web side.

## How it fits together

- **`app/Spotter.swift`** is the Mac app: the menu bar items, the popover panel, the Spotter window, system-wide shortcuts, notifications, the WhatsApp window and a small `spotter://` server that answers the same `/api` routes as the dev server.
- **`web/demo.html`** is the engine and the popover. The app loads it with `?app=1` in a hidden web view: it reads the spotter files, polls sources, runs alerts and tells the app what to draw. In a browser it also draws a mock desktop, which is the prototype.
- **`web/home.html`** is the Spotter window (welcome, New spotter, Settings). It only draws; the engine sends it state and runs its buttons.
- **`web/spotter.css`** and **`web/kit.js`** are the design system and shared builders.
- **`claude-plugin/`** is the Claude Code plugin; `.claude-plugin/marketplace.json` lets `/plugin` install it from this repo.

**The native SwiftUI app is in progress** in `Package.swift`, `Sources/` and `Tests/`: see [docs/native.md](docs/native.md) (`swift build`, `swift test`).

## Run it

```
app/build.sh && open app/build/Spotter.app     # the Mac app (rebuild after any web change: it bundles its own copy)
cd web && python3 serve.py                     # the browser prototype: http://127.0.0.1:8791/demo.html
```

Use a scratch folder so your own spotters stay untouched: `SPOTTER_DIR=/tmp/spotters python3 serve.py 8792`.

App switches, all optional:

| Variable | Does |
|---|---|
| `SPOTTER_DIR` | Use another spotters folder |
| `SPOTTER_DEBUG=1` | Log what the page sends the app |
| `SPOTTER_DEBUG_JS="<js>"` | Run a script in the engine 3 s after load (needs `SPOTTER_DEBUG=1`) |
| `SPOTTER_SHOTS=<folder>` | Save each bar item, the popover and the window as PNGs |
| `SPOTTER_OPEN=<id>` | Native app: open that spotter’s popover at launch (`switcher` for the quick switcher) |

`serve.py` is only needed by the browser prototype. It binds to `127.0.0.1` and does these jobs:

| Route | What it does |
|---|---|
| `/demo.html` | The prototype |
| `/api/proxy?url=…` | Fetches a JSON source, local or online, without CORS |
| `/api/frameable?url=…` | Checks whether a page allows being embedded |
| `/api/spotters` | Lists the spotter files. `PUT` or `DELETE /api/spotters/<id>` writes one (atomically) or moves it to `.trash/`. Only the Spotter page itself may call it: the Host and Origin headers are checked |
| `/mirror/<port>/` | Serves a **local** page from the same origin as the demo, so its elements can be clipped, live. |
| `/page?url=<https url>` | Serves an **online** page for clipping with its scripts switched off (CSP sandbox: no scripts, forms or plugins), so it can never call the spotter API. Its HTML and CSS load; pages that draw everything with JavaScript come up empty, and the clip is a snapshot from when the popover opened. The Mac app serves the same route, so online clips show there too. |

## Checks

Run before every commit:

```
node tools/check-pages.mjs    # syntax of every page script
node tools/check-when.mjs     # time formatting in field cards
node tools/check-state.mjs    # a failing source reads Offline, not Live
claude plugin validate .      # the plugin and marketplace, if you touched them
```

`tools/cdp.mjs` drives headless Chrome for interaction checks: `node tools/cdp.mjs <url> steps.json`. Check layouts in the app too: WebKit and Chrome differ.

## Code rules

- Load `icons-tabler.js`, then `kit.js`, then the page script. Never redeclare kit globals (`$`, `I`, `S`, `row`, `fig`, `pop`, `track`, `chart`…).
- Third-party SVG goes through `cleanSvg()`.
- In app mode, sizes must not depend on the viewport: the hidden engine window is 2×2 px.
- Anything a page loads from the web is untrusted. Online pages are served with scripts off (`/page`); keep it that way.
- Commit messages say what changed and why, in plain words.
