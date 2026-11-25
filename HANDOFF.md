# Spotter handoff

Last updated: 2026-11-25 (end of the design-system session). Read this first, then `DESIGN.md`, `PRODUCT.md` and `README.md`.

## Start here

- **Run:** `cd web && python3 serve.py`, then open:
  - http://127.0.0.1:8791/system.html **Components**: tokens, blocks and their options, states, looks, look builder, switcher, alerts, settings, motion.
  - http://127.0.0.1:8791/app.html **App screens**: every screen on a mock desktop, plus the icon and shape picker.
  - http://127.0.0.1:8791/brand.html **Brand**: logo and wordmark options, look and feel.
  - http://127.0.0.1:8791/demo.html the older working prototype (live data, config editor, element picker). It is **not** on the new design system yet.
- **Phase A (design system) is done.** The next agreed step is **B (keyboard shortcuts)**, but first move `demo.html` onto `spotter.css` and `kit.js` (see "Next steps").
- **Git:** the repo is on `main` with **nothing committed**. Commit only when the user asks.

## What Spotter is

A macOS menu bar app that pins anything you want to keep an eye on: a training run, a dev server, Claude Code sessions, a status page, a website, a resume, a checklist, chats such as WhatsApp. Each menu bar item is a **spotter**: one JSON file of blocks bound to data (local or online), with its own look. You or Claude edit the file and the bar updates.

The user's wishes:
- **Very lightweight, easy to run:** a small native app, one install step, no server.
- **Clean and aesthetic.** Each spotter can have its own look on top of a native macOS base.
- **General, not ML-specific.** States (best, better, worse, failing, needs you) are roles that the look styles.
- **Global shortcuts** to open any spotter.
- **User-set alerts,** shown by the spotter itself in the menu bar.
- **A full design system,** designed end to end.

## Decisions (final unless the user reopens them)

| Area | Decision |
|---|---|
| Name | Spotter, after the race spotter who watches what the driver can't see |
| Base look | Native macOS (`system` look): SF, translucent materials, follows light and dark. Other looks sit on top: pitwall, paper, night, papaya, green, graphite, dune, signal, or a custom one from the look builder |
| Motion | Subtle and native. Steady state is still; only change moves. Reduced motion is honoured (OS setting or `data-motion="reduce"`) |
| Logo | **Track S** (`LOGOS.s` in `web/kit.js`) |
| Wordmark | Not picked yet. The default is SF semibold (`brand.html#wordmark`) |
| Icons | **Tabler outline, regular (1.8 stroke)**, bundled in `web/icons-tabler.js` (MIT) so it works offline |
| Icon box | **Hairline**: a 1px `--line-2` outline and a `--fg-2` glyph. The user rejected colour, tint, neutral and none as "too AI-esque" |
| Corners | **Continuous** (`corner-shape: squircle`) with round as the fallback |
| Alerts | **Bar call, not banners.** The spotter's bar item hops once, tints in the state colour, and can peek a word for about 2 s, then stays still with its dot or badge. Banners are opt-in per rule (`show: banner`) |
| Claude Code | A `sessions` block: Needs you (permission card with Deny, Always allow, Allow), Working (action, tasks, context, diff, expandable), Recent |
| WhatsApp | A `webapp` block (Mac app only). Badge = unread chats from the page title; previews only from WhatsApp Web's own notifications. No sending, no marking read. **Never** whatsapp-web.js or Baileys (accounts get banned). Replies happen in the real WhatsApp window that Spotter hosts |
| Adding sources | Visual field cards (readable label, value drawn, block kind, small raw path) with a live popover preview. The clip picker offers "Values" or "Live clip" |
| Stack | Native Swift shell later (`app/`): `NSStatusItem`, one `WKWebView` popover reusing this HTML, spotter files in `~/.config/spotter/spotters/*.json`, reloaded on change, Homebrew cask |

## Files

```
HANDOFF.md           this file
DESIGN.md            the design system in google design.md format. spotter.css wins if they disagree
PRODUCT.md           users, purpose, positioning, principles
README.md            how to run, spotter file format, block types (predates the new design pages)
web/spotter.css      THE design system: look contract, looks, every component, motion
web/kit.js           shared JS: icons, builders (pop, blk, val, chart, sessions, WhatsApp, callBar), logos, UI options, page header
web/icons-tabler.js  bundled Tabler path data (load before kit.js)
web/page.css         layout for the three design pages only (not product)
web/system.html      Components page
web/app.html         App screens page (includes the icon and shape picker at #options)
web/brand.html       Brand page
web/demo.html        older prototype runtime with live data. Still on old tokens
web/serve.py         dev server: proxy, embed check, local page mirror
.impeccable/         design records; config.json holds detector ignores (with reasons)
```

Rules for the code:
- **`kit.js` must contain no page-specific DOM code.** Pages call its builders. A page-only line in it once broke `app.html`.
- Load order on every page: `icons-tabler.js`, then `kit.js`, then the page script. Don't redeclare kit's globals (`TOP1`, `SESS`, `WA`, `withIc` and so on) in a page.
- Third-party SVG (icon libraries in the picker) goes through `cleanSvg()`.
- `localStorage` keys: `spotter-ui` (icon set, box, corners; `v:2`), `spotter-logo`, `spotter-wordmark`, `spotter-icons-<set>-<style>` (icon cache). The demo still uses `mb-panels-v2` and `mb-local`.
- URL params: `?appearance=light|dark|auto`, `&motion=reduce`, `&box=…`, `&corners=round` (preview without saving).

## What the design pages cover

- **Components:**
  - tokens, and the menu bar item states;
  - popovers: training plain and flap, Claude Code sessions, WhatsApp, Today;
  - the block catalog: 13 types (value, progress, chart, table, log, clip, page, links, timer, counter, checklist, sessions, webapp), each with an options table, JSON and live variants;
  - states: Connecting, Offline, Stale, Stopped, Needs you, File error, Empty, Finished, Paused, plus every control state and long text;
  - 10 looks with a plain or flap switch, and the look builder (outputs `look` JSON with contrast checks);
  - the quick switcher (`⌥Space`, `⌥1–9`);
  - alerts: bar call demos plus optional banners, and the alert rule editor with `show`;
  - settings, and motion replays.
- **App screens:**
  - the icon and shape picker;
  - the menu bar with live popovers, right-click menus and the app menu;
  - first run (4 steps), the New spotter gallery, Connect a source (visual field cards);
  - the spotter editor (7 tabs, live preview), the clip picker (values or live clip);
  - Settings (8 panes), the switcher over the desktop;
  - WhatsApp (4 states plus the real window), and alerts on the desktop plus Notification Center.
- **Brand:** 8 logo options (Track S picked), 3 wordmarks, the icon in context, principles, voice (do and don't), and the icon set.

## Next steps (agreed order)

1. **Move `demo.html` onto the design system.** Use `spotter.css` and `kit.js`. Replace its old tokens (`--id`, `--pb`, `--up`, `--dn`, `--bad`, `data-theme`), icons and look chips. Wire in the bar call, the sessions block, the WhatsApp states and the visual field cards. Also:
   - Rename the localStorage keys to `spotter-*`.
   - Delete the unused `LOCAL_TYPES`.
2. **Real spotter files on disk** (`spotters/*.json`) that the prototype reads, writes and reloads, so Claude can edit them live.
3. **B. Keyboard shortcuts.** `⌥Space` switcher, `⌥1–9` by bar order, optional `"hotkey"` per file. The UI is designed: switcher, key recorder, Shortcuts pane.
4. **C. Alerts in the prototype.** An `alerts` list per spotter: `{"when":"losses[-1][1]","above":2,"for":"2m","show":"peek","say":"Loss {value}"}`, plus `below`, `changes`, `offline`, `needs_you`, a quiet period between repeats, and quiet hours. Trigger `callBar()` on the real bar item; banners only for `show: banner`.
5. **D. Native app.** Swift `NSStatusItem` plus `WKWebView`, file watching, global hotkeys, `UNUserNotificationCenter` (opt-in banners), the `webapp` block (WhatsApp Web in its own `WKWebView`, catching `Notification` calls via a user script), clipping online pages through user scripts, no Python server.
   - Before building permission answers for Claude Code, check what its current hooks actually support.

## Open questions for the user
- Wordmark: SF semibold, SF rounded, or titling caps?
- The primary button's white text on `#007aff` is about 4:1 (same as macOS). Keep it, or darken the button?

## How to check work (what this session used)

- **Console errors.** Headless Chrome with logging, then grep for console lines:
  `"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --virtual-time-budget=3000 --enable-logging=stderr --v=1 --dump-dom "http://127.0.0.1:8791/app.html" 2>&1 >/dev/null | grep -E "CONSOLE|Uncaught"`
- **Screenshots.** Take one tall headless screenshot (`--window-size=1360,9000 --screenshot=out.png "…?appearance=dark"`), then crop with ffmpeg: `ffmpeg -y -i out.png -vf "crop=1360:1500:0:3000" part.png`. `sips` ignores crop offsets.
- **Animations.** A static screenshot misses them. Render a temporary page with `animation-play-state:paused` and a negative `animation-delay`, then delete it.
- **Design detector.** `~/.claude/plugins/marketplaces/impeccable/skill/scripts/impeccable detect --json web/system.html web/app.html web/brand.html web/spotter.css web/page.css`. The remaining findings are known:
  - shadow alpha values;
  - `.seg` padding, which is ignored with a reason.
- Headless Chrome won't render narrower than about 500px.

## Working with this user

- **Wants speed.** Build in small steps, take one batch of screenshots, fix only what breaks. No formal review loops unless asked.
- **Adds direction mid-task, often.** Fold small things into the current step; otherwise note them here and say so.
- **Make reasonable calls.** They said "don't wait, just go ahead". Offer choices on the page itself (pickers) when taste is involved, then apply their pick as the default.
- **Taste:** subtle, native, not "AI-esque". No colourful gradient tiles and no loud effects. Honest about real platform limits (WhatsApp, Claude Code).
- **Communication:** plain English, lead with the answer, short headers and bullets.
- **Commands:** single-line shell commands only.
- **Subagents:** cheapest suitable model (haiku).
- **Git:** never add co-author lines, never mention "review" in commit messages.
- **AWS:** ask before any AWS tool use.
