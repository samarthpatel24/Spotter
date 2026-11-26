# Spotter handoff

Last updated: 2026-11-25 (end of the session that finished Part A, files on disk, B, C and a first D). Read this first, then `DESIGN.md`, `PRODUCT.md` and `README.md`.

## Start here

- **Mac app:** `app/build.sh && open app/build/Spotter.app`. Real menu bar items for every file in `~/.config/spotter/spotters`.
- **Prototype:** `cd web && python3 serve.py`, then http://127.0.0.1:8791/demo.html. Same page the app uses, on a mock desktop.
- **Design pages:** `system.html` (components), `app.html` (app screens), `brand.html` (brand), on the same server.
- **Git:** branch `part-a-design-system`, committed in chunks, **not pushed**. Commit locally in chunks; ask before pushing.

## What Spotter is

A macOS menu bar app that pins anything you keep an eye on: a training run, a dev server, Claude Code sessions, a status page, WhatsApp, a checklist. Each menu bar item is a **spotter**: one JSON file of blocks bound to data, with its own look. You or Claude edit the file and the bar updates.

## Decisions (final unless the user reopens them)

| Area | Decision |
|---|---|
| Base look | Native macOS (`system`), follows light and dark. Other looks: pitwall, paper, night, papaya, green, graphite, dune, signal |
| Logo / wordmark | **Track S** / **SF semibold** |
| Icons | Tabler outline 1.8, bundled; **hairline** icon boxes; continuous corners |
| Primary button | White on `#007aff` (about 4:1, as macOS). Kept by the user |
| Alerts | Bar call (hop, tint, peek word), banners only for `show: banner` |
| WhatsApp | **Spotter never sends** and never marks read. Photos and previews come from WhatsApp Web's own notifications. Look close to WhatsApp Web (photos, green unread, chips, chat bubbles); **Reply in WhatsApp** opens the real window. Never whatsapp-web.js or Baileys |
| Files | `~/.config/spotter/spotters/<id>.json` (or `SPOTTER_DIR`); `settings.json` next to the folder holds `order`, `switcher`, `quiet_hours`. Writes are atomic; removing moves to `.trash/` |
| Shortcuts | `⌥Space` switcher, `⌥1–9` by bar order, `"hotkey": "option+shift+t"` per file |
| First launch | **Nothing is added automatically.** Spotters are templates: the welcome window's "Pick a few to start" and New Spotter's gallery create files only when the user picks them. An empty bar shows only the Spotter icon with the designed "No spotters yet" menu. (The prototype still seeds three starters on a fresh folder: remove that.) |
| Menu bar look | **Each spotter's bar item is customisable by the user**, in its file and in the editor's Menu bar tab: icon (any glyph, or none), what it shows (icon only, value, label, progress, badge), which blocks are pinned, a short label, and order. The bar keeps macOS's own colours; only the dot and badge carry state colour. Exact options to confirm with the user |
| Distribution | **Open source, built from source** (Homebrew tap formula that runs `app/build.sh`, or clone and build). No $99 Apple account for now: locally built apps open without the Gatekeeper warning. Pay for signing later only if non-technical users need a download |

## Files

```
app/Spotter.swift    the Mac app: status items, spotter:// server (files, settings, proxy), Carbon hotkeys, notifications
app/build.sh         builds app/build/Spotter.app (swiftc, ad-hoc signed); Info.plist next to it
web/demo.html        the engine + popover; ?app=1 is app mode (posts bars/keys/size/call/notify to the app)
web/spotter.css      the design system        web/kit.js   shared builders (no page-specific DOM code)
web/serve.py         dev server: files API (Host/Origin checked), settings, proxy, embed check, local page mirror
web/system.html app.html brand.html page.css   design pages
DESIGN.md PRODUCT.md README.md   spec, brief, how to run + file format
```

Code rules: load `icons-tabler.js`, then `kit.js`, then the page script; never redeclare kit globals (`$`, `I`, `pop`, `track`, `chart`, `fig`...). Third-party SVG goes through `cleanSvg()`. Don't name a JS-added class `pop` (it is the popover class; that caused the stretched badge bug).

## State of each part

- **A. Design system:** done.
- **Files on disk:** done. Reload every 1 s; a broken file shows File error and keeps its last good version.
- **B. Shortcuts:** done (switcher, ⌥1–9, per-file hotkey recorded in Edit mode).
- **C. Alerts:** done. `alerts` list per file: `above`, `below`, `is`, `changes`, `offline`, `needs_you`; `for`, `quiet` (default 10m), `show` (`peek`, `quiet`, `banner`), `tone`, `say` with `{value}` `{name}`. Fires on change only (true at start = silent). Quiet hours and Mute 1 h = tint only. Edit mode lists rules with a Test button.
- **D. Mac app:** first version works on this Mac (checked: files load, live source via proxy, ⌥1 and ⌥Space open popover and switcher). Not yet:
  1. **WhatsApp is live in the app** (`app://whatsapp`): WhatsApp Web in its own window, a page script reports the title's unread count and each notification (sender, preview, photo). Starts only after the user presses Open WhatsApp once (UserDefaults `whatsapp`), because loading it makes macOS ask for the "WebKit WebCrypto Master Key" keychain item, and every ad-hoc rebuild counts as a new app (the user got about 7 password prompts and denied them). **Not yet linked or checked with a phone**. The chat-opening click and group parsing ("Name: text") are best effort and may need fixing once real notifications arrive.
  2. **Claude Code is live in the app** (`app://claude`): the Connect button installs `~/.config/spotter/claude/hook.sh` and adds hooks to `~/.claude/settings.json` (backup saved). Events go to `claude/events.jsonl`; PermissionRequest waits `claude/wait` seconds (20) for an answer file written by Allow/Deny. **Does not work yet:** the button's write lands but `~/.claude/settings.json` is restored to its old content within the same second (most likely a running Claude Code session saving its copy), and Claude Code's auto-mode classifier blocks the agent from editing hooks. **Waiting on the user:** ship the hooks as a Claude Code plugin they install with `/plugin` (recommended), or they add them with `/hooks`. No remove-hooks button yet.
  3. The browser prototype keeps sample feeds for both (templates switch on `?app=1`).
  4. Homebrew tap formula, app icon, launch at login, settings window / first-run window, right-click item menus, clipping local pages (no mirror in the app), file watching with DispatchSource instead of 1 s polling.
- **Next: polish pass (asked by the user).** The working app is rough next to the design pages. Bring it up to `system.html` / `app.html`: real menu bar items (Tabler glyphs instead of SF Symbols, the sliver, dot and badge as designed, the hop and peek), popover spacing and states in the app, the switcher, banners, Edit mode density, the New spotter gallery, field cards and the editor. Compare screenshot by screenshot.
- **Next after polish:** no auto-added spotters on first launch (templates only, first-run picker); a Menu bar tab in the editor for the bar item's look (see Decisions).
- **Decided by the user:** Claude Code connects through a **Claude Code plugin** installed with `/plugin` (replace the Connect button with those steps). WhatsApp: the user asked for the trade-offs; recommendation given was keep it opt-in and off by default, add no feed sites (X, Instagram, LinkedIn), and use APIs with Keychain-stored keys for Slack, Gmail and GitHub. Waiting for their pick.
- **Open question:** a free self-signed certificate so keychain "Always Allow" survives rebuilds.
- The Bitcoin spotter was removed at the user's request (it is in `spotters/.trash/`). No crypto anything.
- The user's folder has claude/whatsapp (now `app://` sources), training (live, run finished), github, quakes (live public JSON) and a clip spotter they made. claude/training/whatsapp have no `alerts` lists yet.

## How to check work

- **Console errors:** headless Chrome `--dump-dom` with `--enable-logging=stderr --v=1`, grep `CONSOLE|Uncaught`.
- **Interactions:** a small Chrome DevTools driver (Node 24 has WebSocket) that sends keys and evaluates JS; test against a second server `SPOTTER_DIR=<scratch> python3 serve.py 8792` so real files stay untouched.
- **App:** `SPOTTER_DEBUG=1 app/build/Spotter.app/Contents/MacOS/Spotter` prints every message from the page; `osascript -e 'tell application "System Events" to key code 18 using option down'` presses ⌥1. Screenshots of the real menu bar need Screen Recording permission (not granted).
- **Design detector:** `impeccable detect --json` on the web files; `.seg` cramped-padding is ignored with a reason.

## Working with this user

- Wants speed: small steps, one batch of checks, fix what breaks. No formal review loops unless asked.
- Adds direction mid-task; fold small things in, note the rest here.
- Taste: subtle, native, not "AI-esque". Honest about platform limits.
- Plain English, answer first, short headers and bullets. Single-line shell commands.
- Subagents on the cheapest model. Never co-author lines; never "review" in commit messages. Ask before AWS tools.
