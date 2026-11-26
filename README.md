# Spotter

Spotter pins anything you want to keep an eye on to the macOS menu bar, and speaks up when something needs you. That can be a training run, a dev server, a Claude Code session, a status page, your resume, a website, or a checklist.

Each menu bar item is a **spotter**: one small JSON file of blocks bound to your data, local or online, with its own look. You can edit a spotter by hand, in the built-in editor, or by asking Claude Code to change the file.

> Status: web prototype. The native macOS app (`app/`) is not built yet.

## Run the Mac app

```
app/build.sh && open app/build/Spotter.app
```

This builds `Spotter.app` from source with Apple's free Command Line Tools (`xcode-select --install`). An app built on your own Mac opens without the "unverified developer" warning, so no paid Apple account is needed. Each spotter in `~/.config/spotter/spotters` becomes a real menu bar item; the Spotter icon at the right has Open Spotter, New Spotter, Quick Switcher and Open Spotters Folder. Each launch the items arrive one after another and the **Spotter window** opens: a live list of every spotter. The first launch adds nothing on its own; the window welcomes you and lets you pick templates. The first popover you open shows a short tour, and Edit and the file editor each show one tip the first time (the ⓘ in the window shows them again). `⌥Space` opens the switcher and `⌥1`–`⌥9` open spotters from any app. Banners from alert rules go through Notification Center.

The app reuses the prototype page (`web/demo.html?app=1`) as its engine and popover, and serves the same `/api` routes itself, so there is no Python and no server. Set `SPOTTER_DEBUG=1` and run `app/build/Spotter.app/Contents/MacOS/Spotter` to print what the page sends the app. Add `SPOTTER_SHOTS=<folder>` to save each menu bar item as `<id>.png` whenever it is drawn (no Screen Recording permission needed).

In the app, WhatsApp and Claude Code are live: WhatsApp Web runs in its own window (open it from the WhatsApp spotter to link your phone; Spotter only reads, never sends), and Claude Code connects through Spotter's Claude Code plugin (below), so sessions, permission requests and Allow/Deny work from the menu bar. Settings are tabs in the Spotter window. Not in the app yet: clipping local pages, launch at login and an app icon.

## Run the prototype

```
cd web && python3 serve.py
```

Open http://127.0.0.1:8791/demo.html. The Spotter window (`home.html`) sits on the mock desktop; click a spotter in it or in the mock menu bar, then press **Edit**.

Each spotter is a file in `~/.config/spotter/spotters/<id>.json` (set `SPOTTER_DIR` to use another folder). On a new folder nothing is added: the Spotter window shows the welcome and the template picker. Edit a file by hand or ask Claude Code to change it: the prototype checks the folder every second, applies the change and flashes what moved. `settings.json`, next to the spotters folder, holds the bar order (which also decides `⌥1`–`⌥9`), the switcher shortcut, quiet hours, the app theme, how often sources are checked (a source's own `every` wins) and whether the Spotter icon shows in the bar: `{"order": ["training", "claude"], "switcher": "option+space", "quiet_hours": "22:00-07:00", "theme": "native", "every": "5s", "show_icon": true}`. With the icon hidden, open the app again (Finder or Spotlight) or use the quick switcher to reach the Spotter window. The Settings tabs in the Spotter window write all of these. Themes (`native`, `instrument`, `editorial`, `glass`, `terminal`, `swiss`, `soft`, `quiet`) restyle the popovers, the switcher and the Spotter window, never the menu bar; pick one in Settings › Appearance, or compare them on `directions.html`. A file with an error shows **File error** and keeps its last good version until it is fixed. **New spotter** (the logo item, the logo menu, or the Spotters tab) opens the Spotter window: pick a start (Monitor, Service status, Focus timer, Blank and more), set the name, icon and source URL, press Check to see the fields, pick what to show, then **Add to menu bar**. Nothing reaches the bar before that. To remove a spotter use the trash in its popover footer, the trash on its row in the Spotters tab (click twice), or right-click its bar item in the app. Its file moves to `.trash/` in the same folder.

`serve.py` is only needed by the browser prototype. It binds to `127.0.0.1` and does these jobs:

| Route | What it does |
|---|---|
| `/demo.html` | The prototype |
| `/api/proxy?url=…` | Fetches a JSON source, local or online, without CORS |
| `/api/frameable?url=…` | Checks whether a page allows being embedded |
| `/api/spotters` | Lists the spotter files. `PUT` or `DELETE /api/spotters/<id>` writes one (atomically) or moves it to `.trash/`. Only the Spotter page itself may call it: the Host and Origin headers are checked |
| `/mirror/<port>/` | Serves a **local** page from the same origin as the demo, so its elements can be clipped, live. |
| `/page?url=<https url>` | Serves an **online** page for clipping with its scripts switched off (CSP sandbox: no scripts, forms or plugins), so it can never call the spotter API. Its HTML and CSS load; pages that draw everything with JavaScript come up empty, and the clip is a snapshot from when the popover opened. The Mac app serves the same route, so online clips show there too. |

## Claude Code plugin

Spotter reads Claude Code through a plugin in this repo (`claude-plugin/`). It never edits your Claude Code settings. In Claude Code, run:

```
/plugin install spotter --marketplace samarthpatel24/Spotter
```

On Claude Code older than 2.1.275, run `/plugin marketplace add samarthpatel24/Spotter`, then `/plugin install spotter@spotter`. The plugin's hook appends each session event to `~/.config/spotter/claude/events.jsonl`. For a permission request it waits up to 20 s (the number in `~/.config/spotter/claude/wait`) for Allow or Deny from the menu bar, then lets Claude Code ask as usual. To remove it, run `/plugin uninstall spotter@spotter`. The commands are also in Settings › Accounts.

## Spotter file

```json
{
  "name": "Training run",
  "look":    { "theme": "system", "figures": "plain", "accent": "#0a84ff" },
  "sources": { "run": { "url": "http://127.0.0.1:8790/data", "every": "5s" } },
  "status":  { "alive": "alive", "age": "log_age_s", "stale_after": "10m" },
  "bar":     { "blocks": ["progress", "mrr"], "icon": "chart" },
  "blocks": [
    { "id": "progress", "type": "progress", "value": "losses[-1][0]", "total": "= d.run.epochs * d.run.train_groups" },
    { "id": "mrr", "type": "value", "title": "MRR", "history": "evals[*][2]", "better": "higher", "baseline": "evals[0][2]" },
    { "id": "tower", "type": "clip", "page": "http://127.0.0.1:8790/", "selector": "#tower" }
  ]
}
```

- **hotkey**: an optional shortcut that opens this spotter from anywhere, written like `"option+shift+t"` (`cmd`, `option`, `control`, `shift`, then one key). Every spotter also opens with `⌥1`–`⌥9` by its place in the bar (turn this off in Settings › Shortcuts if your keyboard types characters with ⌥ and a digit), and `⌥Space` opens the quick switcher.
- **bar**: what the menu bar item shows. `blocks` are the pinned blocks' values, `badge` a count, `label` a word, and `icon` the bar icon: an icon name such as `"bell"`, `"none"` for no icon, or left out to use the spotter's `icon`. With no icon and nothing pinned, the item shows the spotter's name, so it never disappears. Pick it in Edit › Look.
- **look**: the theme, figure style (`flap` or `plain`) and accent colour for this spotter only. When it's left out, the default look applies.
- **sources**: URLs polled on an interval. They can be local (`http://127.0.0.1:…`) or online (`https://…`).
- **status**: decides the status word (Live, Stale, Stopped, Offline) and the dot on the bar item.
- **bar**: which blocks show in the menu bar, an optional `label`, an `alert` expression that raises "Needs you", and a `badge` (a count, like unread chats).
- **alerts**: rules that make the bar item call (a small hop, a tint, a short word) and, if you ask, show a banner. Each rule watches one value and fires when it changes, never for something already true at start:
  `{"when": "losses[-1][1]", "above": 2, "for": "2m", "say": "Loss {value}"}`. Conditions: `above`, `below`, `is`, `changes`, `offline`, `needs_you`. Optional: `for` (how long it must hold), `quiet` (gap before it can fire again, 10 min by default), `show` (`peek`, `quiet` for a tint only, or `banner`), `tone` (`good`, `warn`, `bad`, `run`). During `quiet_hours` in settings.json alerts only tint.
- **Values** are paths such as `evals[-1][2]` or `sessions[*].status`, or JavaScript expressions starting with `=`. In an expression, `d` is the source data and `r` is a table row.

### Block types

| Type | Shows |
|---|---|
| `value` | One figure, coloured against its own `history` |
| `progress` | A bar toward a `total`, with optional `eta_min` and `ticks` |
| `chart` | A line of `y` against `x`, with optional `markers` |
| `table` | Rows from a list. Columns can use `fmt` (`mmss`, `k`, `badge`), `fig` and `cls`. Optional `actions` |
| `log` | The latest lines or events. `colors` maps a regex to a state (`best`, `good`, `warn`, `bad`, `run`) |
| `sessions` | Agent sessions (Claude Code): Needs you with Deny, Always allow and Allow; Working, expandable; Recent. Rows use `project`, `branch`, `model`, `status`, `tool`, `action`, `ask`, `cmd`, `todo`, `tasks_done`, `context_pct`, `added`, `removed` |
| `webapp` | A web app the Mac app hosts, like WhatsApp Web: unread chats and previews from its own notifications. States: linked, previews off, not linked, logged out |
| `clip` | A live crop of one element on a local page |
| `page` | Any web page, live, unless the site blocks embedding (then an Open button) |
| `links` | Links you open often: resume, docs, dashboards |
| `timer`, `counter`, `checklist` | Local state, no source needed |

### States

A block can compare a figure with its own `history` and mark it as best, better, worse or failing. How each state looks comes from the spotter's theme.

## Layout

```
web/          prototype runtime (demo.html) and dev server (serve.py)
PRODUCT.md    who it is for and the principles behind it
.impeccable/  design records: direction, mocks, surface brief
```
