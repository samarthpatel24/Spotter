# Spotter handoff

Last updated: 2026-11-26. Read this first, then `DESIGN.md`, `PRODUCT.md` and `README.md`.

## Start here

- **Mac app:** `app/build.sh && open app/build/Spotter.app`. Real menu bar items for every file in `~/.config/spotter/spotters`. It may still be running from last session (quit it from its menu bar icon). Run `SPOTTER_DEBUG=1 app/build/Spotter.app/Contents/MacOS/Spotter` to log what the page sends and every failing `/api` request.
- **Prototype:** `cd web && python3 serve.py`, then http://127.0.0.1:8791/demo.html. The same page the app uses, on a mock desktop. The server is **not** running at the start of a session.
- **Design pages:** `system.html` (components), `app.html` (app screens), `brand.html` (brand), on the same server. These are the quality bar for the polish pass.
- **Git:** GitHub `https://github.com/samarthpatel24/Spotter` (`origin`, branch `main`). Local branch `part-a-design-system` tracks `origin/main` and is **16 commits ahead, not pushed**. Commit locally in chunks; push only when the user says so (`git push origin part-a-design-system:main`).

## What Spotter is

A macOS menu bar app that pins anything you keep an eye on: a training run, a dev server, Claude Code sessions, a status page, WhatsApp, a checklist. Each menu bar item is a **spotter**: one JSON file of blocks bound to data, with its own look. You or Claude edit the file and the bar updates.

## Next steps (agreed order)

1. **Polish pass (asked by the user), mostly done 2026-11-26.**
   - Done: Mac bar items draw Tabler glyphs, a real sliver, dot and badge (checked with `SPOTTER_SHOTS`); idle dims. Edit mode is tabs (Blocks, Alerts, Look, Shortcut) with compact rows like `app.html#editor`. File editor names the file and lists fields as path chips. State words capitalised; no "On this Mac" word; peek no longer clips the label. Popover, switcher, banner and gallery were compared with the design pages and match.
   - Left, if wanted: the gallery's categories and search, line numbers in the file editor (`.editor`), drag to reorder (up/down buttons now), timestamps in field cards show raw numbers, the loading "breathe" on native items (they dim instead). The native popover itself was not screenshotted (WKWebView), only the bar items.
2. **Done 2026-11-26: first launch, home window, motion, guides.** Nothing is seeded. `web/home.html` is the Spotter window (welcome + template picker on first launch, then a live list); the app opens it on every launch (user's choice) and from "Open Spotter". Bar items arrive staggered (web and native). Popover: skeletons while connecting, new parts rise in. Tour on the first popover, one tip for Edit and for the file editor (`spotter-tips`, ⓘ in the window replays). Logo menu shows "No spotters yet" when empty. A hidden main menu gives ⌘W, ⌘Q, copy and paste.
   - Not built from the design's four steps: the permissions step (notifications are asked at launch; launch at login does not exist yet).
2b. **App themes (done 2026-11-26, user asked for all eight as options).** `settings.json` `"theme"`: native, instrument, editorial, glass, terminal, swiss, soft, quiet. Picked from the Spotter window (palette button); previews on `directions.html` (nav: Themes). Applies to popover, switcher, banners and the window, never the menu bar. Rules in `spotter.css` under App themes, `@scope`d. The Mac app themes the window titlebar (`chrome` message). Known limit: the popover's translucency is CSS only, so Native and Glass can't blur the desktop behind them in the app (would need an NSVisualEffectView under the web view).
3. **Customisable menu bar item: icon only for now (user, 2026-11-26).** A way to pick the bar icon (any glyph or none) per spotter. The other options (what it shows, label, colour, compact mode) wait.
4. **Claude Code as a plugin (decided by the user).** Package `~/.config/spotter/claude/hook.sh` and the hooks as a Claude Code plugin in the repo, installed with `/plugin`. Replace the Connect Claude Code button with those steps. Add a way to remove it. The app side already works (see "State").
5. **WhatsApp: waiting for the user's pick.** Advice given: keep it opt-in and off by default (as it is), add no feed sites (X, Instagram, LinkedIn), and use official APIs with keys in the macOS Keychain for Slack, Gmail and GitHub instead of hosting web pages.
6. **Later:** API keys from the Keychain for sources (sources can't send headers yet), Homebrew tap formula that runs `app/build.sh`, app icon, launch at login, settings window, right-click item menus, clipping local pages in the app (no mirror there), DispatchSource file watching instead of 1 s polling.

**Open question:** a free self-signed code-signing certificate so a keychain "Always Allow" survives rebuilds (each ad-hoc build counts as a new app).

## Decisions (final unless the user reopens them)

| Area | Decision |
|---|---|
| Base look | Native macOS (`system`), follows light and dark. Other looks: pitwall, paper, night, papaya, green, graphite, dune, signal |
| Logo / wordmark | **Track S** / **SF semibold** |
| Icons | Tabler outline 1.8, bundled; **hairline** icon boxes; continuous corners |
| Primary button | White on `#007aff` (about 4:1, as macOS). Kept by the user |
| Alerts | Bar call (hop, tint, peek word); banners only for `show: banner` |
| WhatsApp | **Spotter never sends** and never marks read. Photos and previews come from WhatsApp Web's own notifications. Looks close to WhatsApp Web; **Reply in WhatsApp** opens the real window. Never whatsapp-web.js or Baileys. Starts only when the user opens it |
| Claude Code | Hooks delivered as a **Claude Code plugin** (`/plugin`), not by editing `~/.claude/settings.json` |
| Files | `~/.config/spotter/spotters/<id>.json` (or `SPOTTER_DIR`); `settings.json` next to the folder holds `order`, `switcher`, `quiet_hours`. Writes are atomic; removing moves to `.trash/` |
| Shortcuts | `⌥Space` switcher, `⌥1–9` by bar order, `"hotkey": "option+shift+t"` per file |
| First launch | Nothing added automatically; spotters are templates the user picks |
| Menu bar look | Each spotter's bar item is customisable by the user (options to confirm) |
| Crypto | **None.** The user removed the Bitcoin spotter and wants no crypto anything |
| Distribution | **Open source, built from source** (Homebrew tap formula or clone + `app/build.sh`). No $99 Apple account for now: locally built apps open without the Gatekeeper warning |

## State

- **A. Design system, files on disk, B. Shortcuts, C. Alerts:** done (see README for the file format, `alerts`, `hotkey`, `settings.json`).
- **D. Mac app:** works on this Mac. Popover and switcher open, close with a fade, and a second click on an item closes it. Files, settings, the source proxy, global keys and notifications all work.
  - **WhatsApp (`app://whatsapp`):** WhatsApp Web runs in its own window with a page script that reports the title's unread count and each notification (sender, preview, photo as a data URL). It stays off (UserDefaults `whatsapp`) until the user presses Open WhatsApp. Loading it asks for the "WebKit WebCrypto Master Key" keychain item; the user got about 7 prompts across rebuilds and denied them. **Never linked or checked with a phone.** The chat-opening click and the group "Name: text" parsing are best effort.
  - **Claude Code (`app://claude`):** the page turns `~/.config/spotter/claude/events.jsonl` into sessions (`claudeState` in demo.html, tested with sample events). For a PermissionRequest, the hook waits `claude/wait` seconds (20) for an answer file that Allow or Deny writes. **Not connected:** the Connect button's write to `~/.claude/settings.json` is restored to the old content within the same second (most likely a running Claude Code session saving its copy). The agent is blocked from editing hooks. Leftovers on disk: `~/.config/spotter/claude/` (hook.sh, wait, an empty-ish events log) and three `~/.claude/settings.json.spotter-backup-*` files the user can delete.
  - The browser prototype keeps sample feeds for both (templates switch on `?app=1`).
- **The user's spotters folder:** `claude` and `whatsapp` (`app://` sources), `training` (live from `127.0.0.1:8790`, run finished), `github` and `quakes` (live public JSON, with alerts), and `clip` (made by the user). `claude`, `training` and `whatsapp` have no `alerts` yet. Bitcoin is in `.trash/`.

## Files

```
app/Spotter.swift    the Mac app: status items, spotter:// server (files, settings, proxy, webapp, claude), Carbon hotkeys, notifications
app/build.sh         builds app/build/Spotter.app (swiftc, ad-hoc signed); Info.plist next to it
web/home.html        the Spotter window (welcome, picker, live list); draws only, talks to the engine
web/demo.html        the engine + popover; ?app=1 is app mode (posts bars/keys/size/call/notify/webapp to the app)
web/spotter.css      the design system        web/kit.js   shared builders (no page-specific DOM code)
web/serve.py         dev server: files API (Host/Origin checked), settings, proxy, embed check, local page mirror
web/system.html app.html brand.html page.css   design pages
tools/cdp.mjs        tiny Chrome driver for checks (keys, clicks, eval, screenshots)
DESIGN.md PRODUCT.md README.md   spec, brief, how to run + file format
```

Code rules: load `icons-tabler.js`, then `kit.js`, then the page script; never redeclare kit globals (`$`, `I`, `pop`, `track`, `chart`, `fig`...). Third-party SVG goes through `cleanSvg()`. Don't name a JS-added class `pop` (the popover class; it caused the stretched badge bug). In app mode, sizes must not depend on the viewport (the hidden window is 2×2 px).

## How to check work

- **Console errors:** headless Chrome `--dump-dom` with `--enable-logging=stderr --v=1`, grep `CONSOLE|Uncaught`.
- **Interactions:** `node tools/cdp.mjs "<url>" steps.json` (steps: `key`, `type`, `click`, `eval`, `wait`, `shot`, `size`). Test against a second server, `SPOTTER_DIR=<scratch> python3 serve.py 8792`, so real files stay untouched.
- **App:** `SPOTTER_DEBUG=1` logs messages and failing `/api` calls. `SPOTTER_SHOTS=<dir>` saves each bar item as `<id>.png` when drawn, plus `home.png` and `pop-<id>.png` / `switcher.png` (no Screen Recording needed). A fresh `SPOTTER_DIR` shows the welcome; `localStorage` keys `spotter-welcomed` and `spotter-tips` hold what was seen. `SPOTTER_DEBUG_JS="<js>"` runs a script in the page 3 s after load. `osascript -e 'tell application "System Events" to key code 18 using option down'` presses ⌥1. Screenshots of the real menu bar need Screen Recording permission (not granted).
- **Avoid needless rebuilds and relaunches:** each one makes macOS ask for keychain access again once WhatsApp is on.
- **Design detector:** `impeccable detect --json` on the web files; `.seg` cramped-padding is ignored with a reason.

## Working with this user

- Wants speed: small steps, one batch of checks, fix what breaks. No formal review loops unless asked.
- Adds direction mid-task; fold small things in, note the rest here.
- Taste: subtle, native, not "AI-esque". Honest about platform limits.
- Plain English, answer first, short headers and bullets. Single-line shell commands.
- Never edit `~/.claude` settings or hooks for them; give steps or a plugin.
- Subagents on the cheapest model. Never co-author lines; never "review" in commit messages. Ask before AWS tools. Ask before pushing.
