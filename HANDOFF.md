# Spotter handoff

Last updated: 2026-11-26 (end of session). Read this first, then `DESIGN.md`, `PRODUCT.md` and `README.md`.

## Start here

- **Git:** GitHub `https://github.com/samarthpatel24/Spotter` (`origin`, `main`). Local branch `part-a-design-system` tracks `origin/main`; **everything up to this handoff is pushed**. Commit locally as you go (the user asked for that); push only when the user says so (`git push origin part-a-design-system:main`).
- **Unfinished work: branch `settings-wip`** (local only, one commit on top of this handoff). It holds the Settings tabs in `web/home.html`, half done. See "Next steps" 1.
- **Mac app:** `app/build.sh && open app/build/Spotter.app`. Each launch the bar items arrive, then the Spotter window opens. Real items for every file in `~/.config/spotter/spotters`.
- **Prototype:** `cd web && python3 serve.py`, then http://127.0.0.1:8791/demo.html (mock desktop + the Spotter window in a frame). Servers are **not** running at the start of a session.
- **Design pages** on the same server: `system.html` (components), `app.html` (app screens), `brand.html`, `directions.html` (nav: **Themes**, previews of the 8 app themes).

## What Spotter is

A macOS menu bar app that pins anything you keep an eye on: a training run, a dev server, Claude Code sessions, a status page, WhatsApp, a checklist. Each menu bar item is a **spotter**: one JSON file of blocks bound to data. You or Claude edit the file and the bar updates.

## Next steps (agreed order)

1. **Finish the Settings tabs (in progress, branch `settings-wip`).** The user asked for the design's settings window (`app.html#settings`) as tabs in the Spotter window, the editor staying in the popover. User picked two extras: **a global refresh rate** and **hide the Spotter icon** (not open at login).
   - Done on the branch (`web/home.html`): sidebar with General, Appearance, Spotters, Shortcuts, Notifications, Accounts, Advanced, About. Panes redraw only when their data changes (never while typing or recording a key). Spotters rows got move-left/right arrows. Key recorder sends `{do:'recording',on}` and then `{do:'hotkey',id,key}` / `{do:'switcherKey',key}`. Theme picker moved into Appearance. Untested.
   - Still to do in `web/demo.html`:
     - `homeSnap()`: add `every`, `show_icon`, `quiet` (= `quiet_hours`), `look` (= `DEF_LOOK`), `looks` (= `LOOKS`), `accounts` `{whatsapp:{state}|null, claude:{installed}|null}` from the first `app://` or `demo://` source of each kind, and per item `hotkey` (label or '') and `slot` (`⌥n` or '').
     - `homeCmd()`: `set` (keys `every` checked with `parseDur`, `show_icon` boolean, `quiet_hours` matching `HH:MM-HH:MM` or ''), `look`, `move` (swap in `SETTINGS.order`, `order()`, `syncItems()`), `hotkey` (`mutate`, check `parseKey`), `switcherKey`, `url` (`NATIVE.post({type:'url'})` or `window.open`), `reload` (browser: `location.reload()`).
     - `SET_DEF`: add `every: '5s'`, `show_icon: true`. `poll()` and the footer use `s.every || SETTINGS.every`. Hide `#bi-new` when `show_icon` is false; post `{type:'prefs', show_icon}` to the app.
     - Prototype card: drop Default look and Shortcuts (now in Settings); guard `drawLooks`/`drawKeys` for missing elements.
   - Still to do in `app/Spotter.swift`: `prefs` → `logo.isVisible`; `applicationShouldHandleReopen` → `showHome()` (so a hidden icon is still reachable); home `do` cases `whatsapp` (`on`: set UserDefaults and `whatsapp.show`; off: UserDefaults false, `orderOut`, load `about:blank`; `show()` reloads WhatsApp Web if the page isn't it), `notifprefs` (open `x-apple.systempreferences:com.apple.preference.notifications`), `reload`, `recording` (unregister hotkeys while on; keep the last `keys` message and re-register when off).
   - Then: check every pane in the browser and with `SPOTTER_SHOTS`, update README/DESIGN, commit, merge into `part-a-design-system`.
2. **Customisable menu bar item: icon only for now (user, 2026-11-26).** Pick the bar icon (any glyph or none) per spotter. The other options (what it shows, label, colour, compact mode) wait.
3. **Claude Code as a plugin (decided by the user).** Package `~/.config/spotter/claude/hook.sh` and the hooks as a Claude Code plugin in the repo, installed with `/plugin`. Replace the Connect Claude Code button with those steps; add a way to remove it. The app side already works.
4. **WhatsApp: waiting for the user's pick.** Advice given: keep it opt-in and off by default (as it is), add no feed sites, use official APIs with keys in the Keychain for Slack, Gmail and GitHub.
5. **Polish leftovers (optional):** the gallery's categories and search, line numbers in the file editor (`.editor`), drag to reorder blocks, timestamps in field cards show raw numbers, a loading breathe on native items (they dim), real desktop blur under the popover (NSVisualEffectView; Native and Glass are CSS-only translucency in the app), long state words overflow in the switcher.
6. **Later:** Keychain API keys for sources, Homebrew tap formula, app icon, open at login, right-click item menus, clipping local pages in the app, DispatchSource file watching instead of 1 s polling.

**Open question:** a free self-signed code-signing certificate so a keychain "Always Allow" survives rebuilds.

## Done this session (2026-11-26)

- **Polish:** Edit mode is tabs (Blocks, Alerts, Look, Shortcut) with compact rows; file editor shows the file name and path chips; capitalised state words; no repeated "On this Mac"; peek no longer clips the label. Native bar items draw Tabler glyphs, a real sliver, dot and red badge; paused and not-linked items dim.
- **First launch:** nothing is seeded. The Spotter window (`web/home.html`) shows a 3-step welcome (logo draws itself, pick templates, you're set) or an empty state. Logo menu: Open Spotter, and "No spotters yet" when empty.
- **Every launch:** bar items arrive one after another (web and native), then the Spotter window opens (user's choice).
- **Motion:** skeletons while a source connects, blocks rise in when data lands, new popover parts (tabs, rows, editor) rise in, welcome steps slide.
- **Guides:** a 4-step tour on the first popover opened, one tip each for Edit and the file editor (`localStorage spotter-tips`), replayable from the window.
- **App themes:** `"theme"` in `settings.json`: native, instrument, editorial, glass, terminal, swiss, soft, quiet. Popover, switcher, banners and the window; **never the menu bar**. Rules in `spotter.css` (App themes, `@scope`d so previews keep their own theme). Grid themes put value blocks two to a row (`data-type` on blocks). The Mac app themes the window titlebar (`chrome` message). Only Quiet changes motion.
- **Mac app extras:** hidden main menu (⌘W, ⌘Q, copy, paste), a click in the window closes the popover, `SPOTTER_SHOTS` also saves `home.png`, `pop-<id>.png`, `switcher.png`.

## Decisions (final unless the user reopens them)

| Area | Decision |
|---|---|
| Base look | Native macOS (`system`), follows light and dark. Per-spotter looks: pitwall, paper, night, papaya, green, graphite, dune, signal |
| App themes | All eight offered as options; a theme shapes the app, a look recolours one spotter inside it; menu bar never themed |
| Logo / wordmark | **Track S** / **SF semibold** |
| Icons | Tabler outline 1.8, bundled; **hairline** icon boxes; continuous corners |
| Primary button | White on `#007aff` (about 4:1, as macOS). Kept by the user |
| Alerts | Bar call (hop, tint, peek word); banners only for `show: banner` |
| WhatsApp | **Spotter never sends** and never marks read. Previews and photos come from WhatsApp Web's own notifications. **Reply in WhatsApp** opens the real window. Never whatsapp-web.js or Baileys. Starts only when the user opens it |
| Claude Code | Hooks delivered as a **Claude Code plugin** (`/plugin`), not by editing `~/.claude/settings.json` |
| Files | `~/.config/spotter/spotters/<id>.json` (or `SPOTTER_DIR`); `settings.json` next to the folder holds `order`, `switcher`, `quiet_hours`, `theme` (soon `every`, `show_icon`). Writes are atomic; removing moves to `.trash/` |
| Shortcuts | `⌥Space` switcher, `⌥1–9` by bar order, `"hotkey": "option+shift+t"` per file |
| First launch / each launch | Nothing added automatically; the Spotter window opens on every launch |
| Settings | Tabs in the Spotter window; the spotter editor stays in the popover |
| Menu bar item | Customisable per spotter, **icon only** for now |
| Crypto | **None.** No crypto anything |
| Distribution | **Open source, built from source** (Homebrew tap or clone + `app/build.sh`). No paid Apple account for now |

## State of integrations

- **WhatsApp (`app://whatsapp`):** WhatsApp Web in its own window; reports unread count and each notification. Off (UserDefaults `whatsapp`) until the user presses Open WhatsApp. Asks for the "WebKit WebCrypto Master Key" keychain item; the user denied about 7 prompts across rebuilds. **Never linked with a phone.**
- **Claude Code (`app://claude`):** the page turns `~/.config/spotter/claude/events.jsonl` into sessions. Permission requests wait 20 s for Allow/Deny from the popover. **Not connected:** writing `~/.claude/settings.json` gets reverted by a running Claude Code. Leftovers: `~/.config/spotter/claude/` and three `~/.claude/settings.json.spotter-backup-*` files the user can delete.
- **The user's spotters:** `claude`, `whatsapp` (`app://`), `training` (`127.0.0.1:8790`, run finished), `github`, `quakes` (live public JSON, with alerts), `clip`. Bitcoin is in `.trash/`.

## Files

```
app/Spotter.swift    the Mac app: status items, spotter:// server, home window, Carbon hotkeys, notifications, WhatsApp window
app/build.sh         builds app/build/Spotter.app (swiftc, ad-hoc signed); copies demo.html, home.html, spotter.css, kit.js, icons
web/demo.html        the engine + popover; ?app=1 is app mode. Sends the home window its state (homeSnap) and runs its buttons (homeCmd)
web/home.html        the Spotter window: welcome, picker, list (settings tabs on settings-wip); draws only. ?preview=<theme> shows sample data
web/spotter.css      the design system, incl. motion (.enter, .bi.arrive), tips (.tip) and App themes ([data-theme], @scope)
web/kit.js           shared builders (no page-specific DOM code); PAGES = the design site nav
web/serve.py         dev server: files API (Host/Origin checked), settings, proxy, embed check, local page mirror
web/system.html app.html brand.html directions.html page.css   design pages (directions = app themes)
tools/cdp.mjs        tiny Chrome driver: key, type, click, eval, wait, shot, size
```

Code rules: load `icons-tabler.js`, then `kit.js`, then the page script; never redeclare kit globals (`$`, `I`, `S`, `fig`, `pop`, `track`, `chart`, `row`...; home.html uses `ST` and `rollFig` for that reason). Third-party SVG goes through `cleanSvg()`. Don't name a JS-added class `pop`. In app mode, sizes must not depend on the viewport (the hidden window is 2×2 px). The design site's `.stage` class belongs to page.css; directions.html uses `.dstage`.

## How to check work

- **Interactions:** `node tools/cdp.mjs "<url>" steps.json` against a scratch server: `SPOTTER_DIR=<scratch>/spotters python3 serve.py 8792`, so real files stay untouched. The home frame is `document.querySelector('#home').contentDocument`; its buttons post to the engine asynchronously.
- **App:** `SPOTTER_DEBUG=1` logs engine messages (not home-window ones) and failing `/api` calls. `SPOTTER_SHOTS=<dir>` saves bar items and the window/popover as PNGs. `SPOTTER_DEBUG_JS="<js>"` runs in the engine page 3 s after load, e.g. `homeCmd({do:'open',id:'ci'})`. A fresh `SPOTTER_DIR` shows the welcome. Screenshots of the real menu bar need Screen Recording (not granted).
- **WebKit differs from headless Chrome** (found this session: flex buttons that won't shrink, `@scope` root matching). Check new layouts in the app with `SPOTTER_SHOTS` too.
- **Design detector:** `impeccable detect --json` on the web files (8 advisory findings are old: desk colours).

## Working with this user

- Wants speed: small steps, one batch of checks, fix what breaks. Commit locally as you go. No formal review loops unless asked.
- Adds direction mid-task; fold small things in, note the rest here. Asks for status mid-task: answer in one line and keep going.
- Taste: subtle, native, not "AI-esque". Honest about platform limits; don't claim features that aren't built.
- Plain English, answer first, short headers and bullets. Single-line shell commands.
- Never edit `~/.claude` settings or hooks for them; give steps or a plugin.
- Subagents on the cheapest model. Never co-author lines; never "review" in commit messages. Ask before AWS tools. Ask before pushing.
