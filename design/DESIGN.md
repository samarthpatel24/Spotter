---
version: alpha
name: Spotter
description: Menu bar spotters for anything you keep an eye on. Native macOS base look, per-spotter looks on top, quiet until something changes.
colors:
  # System look, light. Dark values are in the Colors section.
  background: "#f6f6f8"
  on-background: "#1d1d1f"
  on-background-secondary: "#3c3c43"
  on-background-tertiary: "#6e6e73"
  primary: "#007aff"
  on-primary: "#ffffff"
  best: "#8944ab"
  good: "#1f7a35"
  warn: "#9a6700"
  bad: "#d70015"
  run: "#0064d6"
  warn-dot: "#ffcc00"
  flap-cell: "#e9e9ee"
  flap-bezel: "#c7c7cc"
  # System look, dark
  background-dark: "#28282c"
  on-background-dark: "#f5f5f7"
  on-background-secondary-dark: "#d1d1d6"
  on-background-tertiary-dark: "#a1a1a6"
  primary-dark: "#0a84ff"
  best-dark: "#c77dff"
  good-dark: "#30d158"
  warn-dark: "#ffd60a"
  bad-dark: "#ff6961"
  run-dark: "#409cff"
  # macOS chrome the app draws (menu bar dot and badge, window buttons)
  ink: "#000000"   # shadows and darkening mixes only
  system-red: "#ff3b30"
  window-close: "#ff5f57"
  window-minimize: "#febc2e"
  window-zoom: "#28c840"
  # symbol tile tints (system colours)
  tint-blue: "#0a84ff"
  tint-indigo: "#5e5ce6"
  tint-purple: "#bf5af2"
  tint-pink: "#ff375f"
  tint-red: "#ff453a"
  tint-orange: "#ff9500"
  tint-yellow: "#f5b700"
  tint-green: "#28c74f"
  tint-mint: "#00bfb3"
  tint-teal: "#2fb0c9"
  tint-cyan: "#32a8e6"
  tint-graphite: "#7c7c82"
typography:
  hero:
    fontFamily: -apple-system, "SF Pro Display"
    fontSize: 34px
    fontWeight: 700
    letterSpacing: -0.02em
    fontFeature: tnum
  figure:
    fontFamily: -apple-system, "SF Pro Display"
    fontSize: 22px
    fontWeight: 600
    letterSpacing: -0.01em
    fontFeature: tnum
  headline:
    fontFamily: -apple-system, "SF Pro Text"
    fontSize: 15px
    fontWeight: 600
    lineHeight: 1.25
  body:
    fontFamily: -apple-system, "SF Pro Text"
    fontSize: 13px
    fontWeight: 400
    lineHeight: 1.4
  secondary:
    fontFamily: -apple-system, "SF Pro Text"
    fontSize: 12px
    fontWeight: 400
  caption:
    fontFamily: -apple-system, "SF Pro Text"
    fontSize: 11px
    fontWeight: 600
    letterSpacing: 0.02em
  look-title:
    # pitwall and papaya titles, captions, pills, buttons
    fontFamily: Titillium Web
    fontWeight: 900
    letterSpacing: 0.06em
  look-figure:
    # pitwall, papaya and night figures
    fontFamily: JetBrains Mono
    fontWeight: 500
    fontFeature: tnum
  look-figure-serif:
    # paper and green figures (installed with macOS)
    fontFamily: Iowan Old Style
  search:
    # quick switcher field
    fontFamily: -apple-system, "SF Pro Text"
    fontSize: 17px
  badge:
    # unread count on a bar item
    fontFamily: -apple-system, "SF Pro Text"
    fontSize: 10.5px
    fontWeight: 700
  code:
    fontFamily: ui-monospace, "SF Mono", Menlo
    fontSize: 12px
    lineHeight: 1.5
rounded:
  # round corners; with corner-shape support the larger surfaces switch to continuous corners (see Shapes)
  flap: 2px
  cell: 4px
  control: 6px
  block: 8px
  menu: 10px
  popover: 12px
  switcher: 14px
  banner: 16px
  full: 999px
  # continuous-corner sizes, used only inside @supports (corner-shape: squircle)
  c-control: 9px
  c-segment: 11px
  c-block: 13px
  c-surface: 20px
  c-float: 24px
spacing:
  s1: 4px
  s2: 8px
  s3: 12px
  s4: 16px
  s5: 24px
motion:
  ease: cubic-bezier(.16, 1, .3, 1)
  ease-in: cubic-bezier(.4, 0, 1, 1)
  fast: 120ms
  base: 180ms
  slow: 260ms
components:
  bar-item:
    height: 22px
    padding: 0 7px
    rounded: 5px
    typography: "13px/1 -apple-system, 500"
  popover:
    width: 360px
    backgroundColor: "{colors.background} at 82%, blur 24px"
    rounded: "{rounded.popover}"
  button:
    height: 24px
    padding: 0 10px
    rounded: "{rounded.control}"
    backgroundColor: "rgba(0,0,0,.07)"
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
  field:
    height: 24px
    padding: 0 8px
    rounded: "{rounded.control}"
  pill:
    padding: 2px 7px
    rounded: "{rounded.full}"
    typography: "{typography.caption}"
  toggle:
    size: 30px x 18px
  switcher:
    width: 460px
    rounded: "{rounded.switcher}"
  banner:
    width: 344px
    rounded: "{rounded.banner}"
  settings-window:
    width: 640px
    sidebar: 170px
    rounded: 12px
---

# Spotter design system

Source of truth: `web/spotter.css`. Live reference: `design/system.html` (served at `/design/system.html` by `web/serve.py`) (every element, every look, light and dark, motion replays). This file describes them; if they disagree, the CSS wins.

## Overview

Spotter lives in the macOS menu bar. The bar item is the product: it answers "is it OK?" before anything is clicked. The popover, switcher, banners and settings explain and act on that answer.

- **Base look is System.** SF font, translucent materials, follows light and dark mode. The app chrome (switcher, settings, banners) always uses it. New spotters start with it.
- **Looks sit on top.** Each spotter can pick a look (`pitwall`, `paper`, `night`, `papaya`, `green`). A look changes colour, type and depth only, never shape or timing.
- **Quiet until it matters.** Steady state is still and neutral. Colour and motion are spent on change: a new best, a failure, something that needs you.
- **States are roles, not meanings.** `best`, `good`, `warn`, `bad`, `run` are named slots. The spotter file decides what earns them; the look decides what they look like. Nothing domain-specific is baked in.

Usage: wrap a surface in `class="sp" data-look="<look>"`. For System, add `data-appearance="light|dark"` to force a mode, or leave it out to follow the OS.

## Colors

Two layers of tokens. **Look tokens** (the look contract) can be overridden by a look. **Structure tokens** cannot.

Look contract, the full list a look may set:
`--bg --bg-solid --surface --surface-2 --line --line-2 --fg --fg-2 --fg-3 --accent --accent-fg --best --good --warn --bad --run --warn-dot --font --font-fig --font-code --case --track --w-title --flap-cell --flap-bezel --flap-seam --blur --shadow`

| Role | Use | System light | System dark |
|---|---|---|---|
| `--bg` | Popover, switcher, banner material | `rgba(246,246,248,.82)` | `rgba(40,40,44,.80)` |
| `--bg-solid` | Opaque windows, cut-outs on charts | `#f6f6f8` | `#28282c` |
| `--surface` / `--surface-2` | Hover, fields, chips / buttons, tracks | 4% / 7% black | 6% / 10% white |
| `--line` / `--line-2` | Hairlines between rows / control edges | 8% / 15% black | 9% / 17% white |
| `--fg` `--fg-2` `--fg-3` | Primary, secondary, tertiary text | `#1d1d1f` `#3c3c43` `#6e6e73` | `#f5f5f7` `#d1d1d6` `#a1a1a6` |
| `--accent` | Progress, chart line, primary button, selection | `#007aff` | `#0a84ff` |
| `--best` | Best ever | `#8944ab` | `#c77dff` |
| `--good` | Better, live, done | `#1f7a35` | `#30d158` |
| `--warn` | Slower, stale, needs you | `#9a6700` | `#ffd60a` |
| `--bad` | Failing, offline | `#d70015` | `#ff6961` |
| `--run` | Running, in progress (text) | `#0064d6` | `#409cff` |

Rules:
- State colours are text colours: each passes 4.5:1 on `--bg-solid` in its mode. `--run` is a darker or lighter blue than `--accent` for that reason; `--accent` is for fills (progress, chart, primary button, selection).
- The primary button's white text on `#007aff` is about 4:1, the same as the native macOS button. The user chose to keep it rather than darken the button.
- Tints are derived with `color-mix(in srgb, <role> 12–18%, transparent)`, never new hexes (pills, block flash, selection, focus glow).
- The menu bar item uses the menu bar's own colours (`.mbar`, `.mbar.dark`), not the spotter's look, because macOS owns the bar. Only the dot and badge carry state colour.

Looks (contract overrides only):

| Look | Ground | Accent | Figures | Character |
|---|---|---|---|---|
| `system` | Translucent grey | System blue | SF, plain | Native |
| `pitwall` | `#0a0b0e` | `#e10600` | JetBrains Mono | Timing screen, caps titles in Titillium Web 900 |
| `paper` | `#fbfaf6` | `#2f5fd0` | Iowan Old Style | Warm page |
| `night` | `#070b1a` | `#38bdf8` | JetBrains Mono | Deep blue |
| `papaya` | `#111214` | `#ff8000` | JetBrains Mono | Orange on charcoal, caps titles |
| `green` | `#06231a` | `#d4af37` | Iowan Old Style | Gold on racing green |
| `graphite` | `#1c1c1e` | `#e8e8ea` | SF, plain | Neutral dark, monochrome accent |
| `dune` | `#f4ede2` | `#c2410c` | Iowan Old Style | Sand and terracotta |
| `signal` | `#000000` | `#ffd60a` | SF, plain | Black and yellow, highest contrast |

A look can also be made in the look builder (`system.html#builder`). It outputs `{"look": {theme, figures, accent, ground, text, states, font, figure_font, titles, material}}`; surfaces, lines and secondary text are mixed from ground and text, and running text is moved toward the text colour until it passes 4.5:1.

## Typography

- One scale for everything: 11 / 12 / 13 / 15 / 22 / 34 (`--t-cap --t-sec --t-body --t-head --t-fig --t-hero`).
- Body is 13px, like macOS. Captions are 11px semibold in `--fg-3`.
- Figures use `--font-fig` with tabular numerals, so digits don't jump as values change.
- A look may set `--case: uppercase` and `--track` for titles, captions, pills and buttons (pitwall, papaya). Body text never changes case.
- `--font-code` is for log lines, paths and JSON only.

## Layout

- 4px spacing scale: 4, 8, 12, 16, 24. Tight inside a group, larger between groups.
- Popover: 360px wide (fits 360 to 520). Header `12 16 8`, body padding 8, blocks padded `8 8 12`, footer `8 12` above a hairline.
- Blocks stack vertically, separated by `.5px --line` hairlines, never boxed in cards.
- Value rows: label and sub-line left, figure right.
- Tables: right-align numbers (`.r`), sub-lines under the name, action rows (`tr.act`) right-aligned with no top rule.

## Elevation & Depth

- Floating surfaces (popover, switcher, banner) use `--bg` plus `backdrop-filter: blur(var(--blur)) saturate(1.6)` and `--shadow`. That is the macOS material, not decoration.
- `--shadow` is one stack: a soft offset drop, a tight contact shadow, and a .5px outline ring. Elements get either a shadow or a hairline, not both.
- Opaque looks set `--blur: 0px` and a solid `--bg`.
- Settings is a window, not a floating panel, so it uses `--bg-solid`.

## Shapes

- Radius scale: 2 (flap cells), 4 (keycaps), 6 (controls, bar items), 8 (blocks, rows, rule cards), 10 (menus, tiles), 12 (popover, windows), 14 (switcher), 16 (banner, dock), full (pills, badges, toggles, tracks, reply field). No other values.
- Continuous corners: where the engine supports `corner-shape`, popovers, windows, menus, banners, tiles, symbol tiles and the app icon use `corner-shape: squircle` with a larger radius, like macOS. Round corners are the fallback, and `data-corners="round"` on the root turns continuous corners off.
- Status dots are 6–7px circles. Idle is an outlined circle.
- Icons: 24-unit grid, 1.8px stroke, round caps and joins, `currentColor`, two-tone (soft 22% fills under the strokes). Drawn as SVG, never emoji or glyphs. Menu bar items always use the plain glyph (macOS template images).
- **Decided by the user:** Tabler icons (outline, 1.8 stroke), bundled in `web/icons-tabler.js` (MIT) so the app works offline, with continuous corners. Logo: **Track S**. Wordmark: **SF semibold**. Primary button: **white on `--accent`**, kept as macOS does it.
- Icon box: the default is **Hairline** (a 1px `--line-2` outline and a `--fg-2` glyph) until the user picks one. The other quiet styles are Well (slightly sunken), Keycap (barely raised, with a 1px bottom edge), Quiet colour (neutral box, muted tint glyph) and Plain (no box). The earlier Colour, Tint, Neutral and None styles stay available. All are compared on `app.html#options`; a viewer's pick is saved in that browser (`localStorage("spotter-ui")`).
- Where symbol tiles go: template and block tiles (36), list rows, the switcher (28), sidebars (20), banners (36), popover titles (26) and the block catalog. Menus and the menu bar keep plain glyphs, as macOS does.

## Components

**Menu bar item** (`.bi` in `.mbar`)
- Parts: icon (15px), value `.n` (tabular, 600), label `.l`, progress sliver, dot, badge.
- States: normal; `warn` (yellow dot); `bad` (red dot, pings twice when it turns bad, then still); badge (red count); `idle` (55% opacity); `loading` (icon breathes); `open` (pressed background).

**Popover** (`.pop`)
- `.pop-h`: title (`--w-title`, `--case`), subtitle, state word.
- `.pop-b`: blocks. `.pop-f`: actions plus `.pop-meta` ("Updated 2 s ago").
- State word (`.state`): `live` (breathing dot), `warn`, `bad`, `run`, `best`, `idle`.

**Blocks** (`.blk`, header `.blk-h` with a `.cap` title and meta)
- value (`.val` with `.fig`): plain figures by default; `.fig.flap` puts each character in a split-flap cell. Tone classes: `is-best is-good is-warn is-bad is-run is-dim`.
- progress (`.track`, with `b` tick marks for checkpoints) and `.meta` facts.
- chart (`.chart`): grid lines, axis labels, line, area tint, `mark-best` and `mark-now` dots.
- table (`.tbl`) with `.pill` statuses (`run warn good bad`) and action rows.
- log (`.log`): time column plus line, in code font.
- links (`.links`): favicon tile, name, hint on the right.
- chat (`.wa-list`, `.wa-chat`, `.wa-thread`): close to WhatsApp Web inside any look. Round profile photo (WhatsApp's grey default avatar when there is none), name, time in WhatsApp green when unread, a one-line preview (`Name: ` in groups, media as icon + word), a green unread count; All / Unread / Groups chips. Clicking a chat shows its last lines as bubbles on the chat wallpaper; in place of a composer, **Reply in WhatsApp** opens the real window on that chat. WhatsApp's colours are scoped tokens (`--wa`, `--wa-badge`, `--wa-wall`, `--wa-bub`) that switch with the look's colour-scheme via `light-dark()`.
- checklist (`.check`): done items are struck through in `--fg-3`.
- timer: a `.fig.hero` plus buttons.
- clip and page (`.frame`): a live page or element, 150px high by default; blocked sites show a `.notice` with an Open button.
- counter: a figure plus a `.stepper`.
- webapp (WhatsApp and others): the badge counts unread chats from the page title; previews come from the page's own notifications (only with previews on, never for muted chats). States: Not linked (QR steps), New messages, Previews off, Logged out. Profile photos come from the same notifications (their icon). Spotter never sends and never marks read (decided by the user); no unofficial client libraries.
- Field cards (`.fcard`): how a source's fields are shown when connecting a URL or reading values from a clipped element. Each card has a readable label, the value drawn as a figure, sparkline, track, pill or log lines, the kind of block it becomes, and the raw path in small grey text. A live popover preview builds beside them.
- sessions (`.sess`, `.sess-need`, `sessions()` in `web/kit.js`): agent sessions such as Claude Code, in three groups.
  - **Needs you** sits on top: the exact command or tool waiting for permission, branch and model tags, how long it has waited, and Deny · Always allow · Allow.
  - **Working** rows show the current action with a tool icon, a task bar, a context meter (amber at 80% and above), lines changed and elapsed time. Clicking a row opens Claude's last message, the task list (done, now, next) and the files changed.
  - **Recent** is one line per finished or failed session.
  - The popover is 440 wide; the header gives totals and the footer gives tokens today.
- Every block's options and variants are listed on `system.html#blocks`.

**Controls**
- `.btn` (24px, never wraps), `.btn.pri`, `.btn.ghost`, disabled at 40%.
- `.field` (text, number, time, `select.field`), focus shows a 3px accent glow.
- `.toggle` (`role="switch"`, `aria-checked`), `.seg` segmented control, `kbd`.

**Quick switcher** (`.switch`, ⌥Space)
- Search field, list of spotters (icon, name, subtitle, state, `⌥n` hint), footer with key hints.
- The selected row fills with `--accent`. Shows an empty state when nothing matches.

**Bar call** (`.bi.call`, `callBar()` in `web/kit.js`): how a spotter asks for attention. This is the default; banners are not.
- One small hop like a Dock icon (3px, then a 1px rebound, 620ms) and a tint in the state colour (`call-warn`, `call-bad`, `call-good`, `call-run`) that fades within 1.5s.
- An optional peek word slides out of the item ("Loss 2.41", "Needs you") and tucks back after about 2.2s. A badge pops when its count changes.
- After that the item is still; its dot or badge stays until you look. With reduced motion there's no hop; the tint stays, because it carries information.
- Each alert rule picks `show`: `hop` (default), `peek`, `glow` (tint only) or `banner` (hop plus a macOS banner).

**Notification banner** (`.note`, optional)
- App-coloured icon tile, title and time, body, then either `.acts` buttons or a `.reply` field.
- Slides in from the right (`.in`) and lifts out (`.out`). Only used for alerts set to `banner`, or for failures if that setting is on. Chat banners open the chat in the real app window; Spotter never types or sends.

**Alert rule** (`.rule`): one line of the spotter's `alerts` list, written as plain fields:
`{"when": "losses[-1][1]", "above": 2, "for": "2m", "say": "Loss spiked to {value}"}`. The other conditions are `below`, `changes`, `offline` and `needs_you`.

**Spotter window** (`web/home.html`): opens on every launch and from the Spotter menu.
- First launch: a three-step welcome (the logo draws its racing line, then the car lands; pick templates; you're set, with Show me around). Nothing is added until the user picks.
- After that: a live list of every spotter (symbol, name, sub-line, the bar item's value, state word, shortcut; Edit on hover), the folder and the switcher key in the footer. No spotters: an empty state with Pick templates.
- It only draws; the engine page sends it the state and runs what its buttons ask.

**App themes** (`[data-theme]` in `spotter.css`, previews on `directions.html`): the whole app's style, one of `native` (default), `instrument`, `editorial`, `glass`, `terminal`, `swiss`, `soft`, `quiet`. Picked in Settings › Appearance and saved as `"theme"` in `settings.json`.
- Applies to the popover, quick switcher, banners and the Spotter window. **Never the menu bar**, which macOS draws.
- Unlike looks, a theme may change shape, type, layout and motion: Instrument and Glass/Soft lay value blocks out two to a row, the square themes square every edge, Quiet turns motion off and shows state by shape.
- Rules are wrapped in `@scope ([data-theme=x]) to ([data-theme])`, so a themed preview inside another theme keeps its own. Token rules sit on the surface itself: `.sp[data-theme=x][data-look=system]`, so a spotter with its own look keeps that look's colours inside the theme's shapes.
- Blocks carry `data-type` so a theme can tell value blocks from the rest.

**Tip** (`.tip`, `.tip-on`): a short note pointing at one control, with an arrow, inside the popover. The first-run tour (state word, Edit, File, shortcuts; "1 of 4", Skip tour, Next) and one tip the first time Edit or the file editor opens. The control gets a 2px accent outline. Each shows once.

**Settings window** (`.win`)
- Sidebar with eight panes: General, Appearance, Spotters, Shortcuts, Notifications, Accounts, Advanced, About. Rows are `.row`: label and sub-line on the left, control on the right. Settings always uses the sidebar; the spotter editor uses toolbar tabs. In the app the panes live in the Spotter window (`home.html`); the spotter editor stays in the popover. General holds the Spotter icon toggle and the global check rate (`every`).
- Key recorder (`.rec`, `.listening`): needs a modifier. Esc cancels, Delete clears.

**States** (`.notice`, `.empty`, `.skel`, `.code`)
- `.notice` sits at the top of the popover body: icon, a bold first sentence saying what happened, then what to do, then `.acts`. Tones: none, `good`, `warn`, `bad`. Last good values stay on screen, dimmed with `is-dim` and dated.
- States covered: Connecting (skeletons), Offline, Stale, Stopped, Needs you, File error (with the failing line marked in `.code`), Empty, Finished, Paused.
- `.field.invalid` for a bad value; disabled controls sit at 45%.

**Symbol tile** (`.sym`, `sym(name, size)` in `web/kit.js`)
- A glyph on a system tint (`.t-blue`, `.t-orange` and so on), white, with a top highlight, a hairline and a small contact shadow. Sizes: 20 (sidebars), 28 (rows, switcher), 36 (tiles, banners), 40 and up (previews).
- Box styles: `color` (default), `tint`, `neutral`, `none`, set by `data-iconbox` on the root.

**Menus** (`.menu`, `.mi`, `.k` shortcut, `hr`, `.hd` heading, `aria-checked` for ticks)
- The app menu (spotters with state dots and `⌥n`, New spotter, Quick switcher, Pause all, Settings, Quit), a spotter's right-click menu (Open, Refresh, Pause, Edit, Look, Alerts, Show file, Show in menu bar, Mute, Remove), and the empty app menu.

**Windows** (`.window`, `.titlebar`, `.toolbar`, `.wbody`, `.wsplit`, `.wfoot`, `.steps`)
- First run (four steps), New spotter (template gallery with categories and search), Connect a source (URL test plus a field tree, `.tree` and `.chip`), Spotter editor (toolbar tabs Blocks, Data, Bar, Alerts, Look, Shortcut, File, with a live preview), Clip picker.
- Tiles (`.tile`) lift on hover and show a check badge when picked. List rows (`.lrow`) have a grip, a symbol, title and sub-line, then icon buttons (`.ib`). The file tab shows the spotter JSON in `.editor` with line numbers.

**App icon and logo** (`.appicon`, `LOGOS` in `web/kit.js`)
- Eight logo options on `brand.html`; the pick is saved in `localStorage("spotter-logo")` and used everywhere. The app icon is the glyph on the logo's gradient in a macOS rounded square.

## Motion

| Moment | Spec |
|---|---|
| Popover open | 180ms `--ease`, from `translateY(-4px) scale(.97)` and transparent |
| Popover close | 120ms `--ease-in`, to `scale(.98)` and transparent |
| Value changes | Only the changed characters move: plain rolls up 260ms with a 2px blur; flap flips 360ms |
| Block updates | Accent tint at 12%, fades out over 900ms |
| Banner | In 260ms from 28px right; out 180ms lifting 8px |
| Switcher open | 160ms from `scale(.98)` with a 2px blur |
| Bar call | 620ms hop and a 1.5s state tint; the peek word shows for about 2.2s |
| Turns bad | Red ring pings twice from the dot, then stops |
| Launch | Bar items arrive left to right, 60ms apart: 380ms fade and a 4–5pt drop from the top edge |
| Welcome | The logo's line draws in 900ms, the dot lands at 980ms; title and text rise after it |
| New part of a view | Rises 6px with a 2px blur, 260ms (a tab, Edit rows, the editor, a home row). Steps slide 18px, 300ms, by direction |
| Connecting | Blocks show grey skeleton bars that breathe; each block rises in when its data arrives |
| Tip | 260ms in from 4px toward its control |
| Live | State dot breathes on a 2.4s cycle; nothing else loops (the loading breathe is the other) |

Reduced motion (OS setting, or `data-motion="reduce"` from the app setting): every animation and transition drops to 1ms. The popover, switcher and banner use a 120ms fade instead.

## Do's and Don'ts

Do:
- Keep the bar item to one icon plus one value, and let the dot or badge carry state.
- Bind every tone class to a rule in the spotter file (best ever, below threshold, and so on).
- Use tabular figures for anything that updates.
- Derive tints from roles with `color-mix`.
- Label sample data as sample.

Don't:
- Add tokens to a look beyond the contract, or change spacing, radius or timing per look.
- Colour steady state. Green everywhere means nothing.
- Loop animations other than the live dot and the loading breathe.
- Box blocks in cards or nest cards. Hairlines separate blocks.
- Use a coloured side stripe on alerts or rows.
- Use emoji or Unicode glyphs as icons. Keycap symbols (⌥ ⌘ ⇧ ⌃ ↩) in `kbd` are text, not icons.
