# Spotter handoff

Last updated: 2026-11-26 (second session of the day). Read this first, then `DESIGN.md`, `PRODUCT.md` and `README.md`.

## Start here

- **Git:** GitHub `https://github.com/samarthpatel24/Spotter` (`origin`, `main`). Local branch `part-a-design-system` tracks `origin/main`; **everything is pushed** (up to `6d1c767`). The user said: commit and push as you go (`git push origin part-a-design-system:main`). `settings-wip` is merged and can be deleted.
- **Mac app:** `app/build.sh && open app/build/Spotter.app`. **Rebuild after any web change**: the app bundles its own copy of the web files.
- **Prototype:** `cd web && python3 serve.py`, then http://127.0.0.1:8791/demo.html. A `serve.py` from an older session may still be running (it was pid 17999); restart it to get `/page`.
- **Checks to run after every edit:** `node tools/check-pages.mjs` (syntax of every page script; added after a broken `home.html` was pushed) and `node tools/check-when.mjs`.
- **The user's rule:** don't fix glitches that only live in the browser prototype (desk, picker overlay); fix what also reaches Spotter.app.

## What Spotter is

A macOS menu bar app that pins anything you keep an eye on: a monitor, a dev server, Claude Code sessions, a status page, WhatsApp, a checklist. Each menu bar item is a **spotter**: one JSON file of blocks bound to data. You or Claude edit the file and the bar updates.

## Done this session

- **Settings tabs** in the Spotter window, all wired: show icon, global check rate `every`, theme, default look, bar order (arrows), switcher key, per-spotter hotkeys, **⌥1–9 on/off** (`slots`, for layouts that type brackets with ⌥+digit), quiet hours, notification settings, accounts (WhatsApp on/off, Claude Code plugin commands), reload, tips, about. Reopening the app shows the window, so a hidden icon is never a dead end.
- **App icon** (`app/Spotter.icns`, Track S on the purple tile, macOS grid).
- **New spotter is set up in the window before it reaches the bar:** pick a start → name, icon, source URL (no `https://` needed) → Check lists the fields → pick → Add to menu bar. Every entry point (logo item, logo menu, Spotters tab, `N`) goes there. **Monitor** replaced Training run (any JSON URL, pick numbers, offline alert on).
- **Remove a spotter:** trash in the popover footer, trash on each Spotters row (both click twice), right-click a bar item in the app (Open / Edit / Remove with a macOS alert). Old `confirm()` never showed in WKWebView, so removing did nothing in the app before.
- **Clip from online pages:** `/page?url=` in `serve.py` and in the app's server fetches the page and serves it with a CSP sandbox (no scripts, forms, plugins) plus `<base>`, so the picker can read it but it can never call the spotter API. JS-only sites come up empty; online clips are snapshots. The picker itself is still browser-only.
- **Menu bar icon per spotter:** `bar.icon` (glyph name or `"none"`), picked in Edit › Look. No icon and nothing pinned shows the name. The app draws no image for none.
- **Claude Code as a plugin:** `claude-plugin/` (hook + `hooks/hooks.json`) and `.claude-plugin/marketplace.json`; `claude plugin validate .` passes. Install: `/plugin install spotter --marketplace samarthpatel24/Spotter` (two-step for Claude Code < 2.1.275). The hook touches `~/.config/spotter/claude/seen`; the app treats that as installed. The settings.json installer is gone. **Not installed into the user's Claude Code** (their rule); hook tested against a scratch HOME.
- **Polish:** drag block rows to reorder; field cards show times as "5 min ago"; switcher state words ellipsize; list rows' hover buttons take no room until hover; long footer messages no longer push buttons out.

## Next steps

1. **WhatsApp: waiting for the user's pick.** Advice given earlier: keep it opt-in and off by default, add no feed sites, use official APIs with keys in the Keychain for Slack, Gmail and GitHub.
2. **Real desktop blur under the popover** (NSVisualEffectView behind the panel's web view, masked to the popover's rect and radius, only for Native and Glass; the engine would send the radius with `size`). Needs eyes on the real screen: `SPOTTER_SHOTS` snapshots the web view only.
3. **Clip picker in the app.** When built: close the popover before opening it; a bad address must clear the old page; warn on very large picks (the browser picker happily took a 21458 px `main`).
4. **Polish left:** line numbers in the file editor, a loading breathe on native items (they only dim), gallery categories and search (only ~11 starts, may not be needed).
5. **Later:** Keychain API keys for sources, Homebrew tap formula, open at login, DispatchSource file watching instead of 1 s polling.
6. **Known edge:** with `SPOTTER_DIR` set, the app reads Claude events from `<SPOTTER_DIR>/../claude` but the hook always writes `~/.config/spotter/claude`.

**Open question:** a free self-signed code-signing certificate so a keychain "Always Allow" survives rebuilds.

## Decisions (final unless the user reopens them)

| Area | Decision |
|---|---|
| Base look | Native macOS (`system`), follows light and dark. Per-spotter looks: pitwall, paper, night, papaya, green, graphite, dune, signal |
| App themes | All eight offered; a theme shapes the app, a look recolours one spotter; menu bar never themed |
| Logo / wordmark / app icon | **Track S** / **SF semibold** / Track S on the purple tile |
| Icons | Tabler outline 1.8, bundled (`trash` added); hairline icon boxes; continuous corners |
| New spotters | Set up in the Spotter window; nothing reaches the bar until **Add to menu bar**. The first-run picker still adds the ticked templates directly |
| Removing | Two-click inline confirm in the page, a macOS alert from the bar item's right-click; files go to `.trash/` |
| Clipping online pages | Scripts off (CSP sandbox), never mirrored live; local pages are mirrored live |
| Alerts | Bar call (hop, tint, peek word); banners only for `show: banner` |
| WhatsApp | **Spotter never sends** and never marks read. Previews come from WhatsApp Web's own notifications. Off until the user opens it |
| Claude Code | Plugin from this repo via `/plugin`; never edit `~/.claude` for the user |
| Files | `~/.config/spotter/spotters/<id>.json` (or `SPOTTER_DIR`); `settings.json` next to it: `order`, `switcher`, `quiet_hours`, `theme`, `every`, `show_icon`, `slots` |
| Shortcuts | `⌥Space` switcher, `⌥1–9` by bar order (can be turned off), `"hotkey"` per file |
| Settings | Tabs in the Spotter window; the spotter editor stays in the popover |
| Menu bar item | Customisable per spotter, **icon only** for now (`bar.icon`) |
| Crypto | **None** |
| Distribution | Open source, built from source. No paid Apple account for now |

## State of integrations

- **WhatsApp (`app://whatsapp`):** WhatsApp Web in its own window; off until opened (Settings › Accounts or the spotter). Turning it off loads `about:blank`. The keychain "WebCrypto" prompt was denied about 7 times; **never linked with a phone**.
- **Claude Code (`app://claude`):** reads `~/.config/spotter/claude/events.jsonl`; permission requests wait 20 s for Allow/Deny. Needs the plugin installed by the user. Leftovers from the old installer: three `~/.claude/settings.json.spotter-backup-*` files the user can delete.
- **The user's spotters:** `claude`, `whatsapp`, `training` (its own file; no longer a template), `github`, `quakes`, `clip`, plus any made since in the prototype.

## Files

```
app/Spotter.swift     the Mac app: status items (right-click menu), spotter:// server (/api, /page), home window, Carbon hotkeys (paused while recording), notifications, WhatsApp
app/build.sh          builds app/build/Spotter.app; copies the web files and Spotter.icns
claude-plugin/        the Claude Code plugin: hooks/spotter.sh, hooks/hooks.json, .claude-plugin/plugin.json
.claude-plugin/       marketplace.json for /plugin
web/demo.html         the engine + popover; homeSnap()/homeCmd() talk to the window; ?app=1 is app mode
web/home.html         the Spotter window: welcome, New spotter setup, settings tabs; draws only
web/spotter.css       the design system (incl. .icons/.icb pickers, .cmd, .btn.sure)
web/kit.js            shared builders; never redeclare its globals (row, $, I, S, fig, pop, track, chart...)
web/serve.py          dev server: files API, settings, proxy, /mirror (local, live), /page (online, scripts off)
tools/cdp.mjs         tiny Chrome driver; tools/check-pages.mjs and tools/check-when.mjs are the checks
```

Code rules: load `icons-tabler.js`, then `kit.js`, then the page script; never redeclare kit globals (`home.html` uses `srow`, `ST`, `rollFig` for that reason). Banners, tiles and the switcher use `.ic`; icon-picker buttons use `.icb`. The popover patcher keeps only the first element of each part: give a new section its own part key. Don't name a JS-added class `pop`. In app mode, sizes must not depend on the viewport.

## How to check work

- **Interactions:** `node tools/cdp.mjs "<url>" steps.json` against `SPOTTER_DIR=<scratch>/spotters python3 serve.py 8792`. In `eval` steps use `var` (top-level `const` redeclares fail) and don't name a variable `H` (the page has one). The home frame is `document.querySelector('#home').contentDocument`; a fresh profile starts on the welcome, so call `contentWindow.go('settings')` first. Build step files with Python, not shell quoting.
- **App:** `SPOTTER_DEBUG=1` is required for `SPOTTER_DEBUG_JS` to run. `SPOTTER_SHOTS=<dir>` saves bar items (white on transparent: view them on a dark background) and `home.png` after each window update. Read page state with `NATIVE.post({type:'dbg',...})` and grep the log. Screenshots of the real menu bar need Screen Recording (not granted); right-click menus are untested for that reason.
- **WebKit differs from headless Chrome** (flex buttons, `@scope`, URL parsing: Chrome accepts `https://not a url`). Check layouts in the app too.

## Working with this user

- Wants speed: small steps, one batch of checks, fix what breaks. Commit and push as you go.
- Adds direction mid-task; fold small things in, note the rest here. Asks for status mid-task: answer in one line and keep going.
- Taste: subtle, native, not "AI-esque". Honest about platform limits; don't claim features that aren't built.
- Plain English, answer first, short headers and bullets. Single-line shell commands.
- Never edit `~/.claude` settings or hooks for them; give steps or a plugin.
- Subagents on the cheapest model. Never co-author lines; never "review" in commit messages. Ask before AWS tools.
