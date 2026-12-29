# Spotter docs

Everything Spotter reads and writes: the spotter file and every field in it, sources, values, blocks, alerts, looks,
settings, background jobs, coding agent hooks and the command line.

## Overview

Tell your coding agent what to watch, or set it up yourself. Spotter puts it in the Mac menu bar and stays quiet until
it matters.

![The CI popover in the System look: a build time figure, a table of stages and a list of recent builds.](../site/media/looks/system-ci.webp)

Each item in the bar is a **spotter**: one JSON file that says where its data comes from (**sources**), what the bar
shows (**bar**), what the popover shows when you click it (**blocks**), when it speaks up (**alerts**) and how it looks
(**look**). Edit the file in the app, in any editor, or ask your coding agent to. Spotter notices the change within a
second, applies it and flashes what moved.

A spotter stays quiet while things are normal. When a value crosses a line you set, its bar item hops, takes a tint
and says one short word, and if you ask, a banner appears. Nothing fires for something that was already true when
Spotter started.

| Part | What it is |
|---|---|
| Spotter | One file in `~/.config/spotter/spotters/`, one item in the bar |
| Source | Where data comes from: a URL, a file or a command, checked on an interval |
| Value | A path into a source's data (`evals[-1][2]`) or an expression (`= d.done / d.total`) |
| Bar | The small item in the menu bar: an icon, pinned figures, a badge, a word |
| Block | One part of the popover: a figure, a chart, a table, a log, agent sessions… |
| Alert | A rule that makes the item speak up when a value changes |
| Look | The popover's theme. The menu bar itself is never restyled |

## Quick start

Your first spotter: ask your agent, or make it in the app or by hand.

> **Tip:** Your coding agent can write spotters for you. Tell it once, in `AGENTS.md`, `CLAUDE.md` or `GEMINI.md`:
> *"Spotter shows things in my menu bar. Before writing or changing a spotter file, run `spotter guide` and follow it."*
> See [Agents writing spotters](#agents-writing-spotters).

**In the app.** Click the Spotter icon in the bar (or open the Spotter window) and press **New Spotter**. Paste a URL,
press **Check**, tick what to show, set a name and icon, then **Add to Menu Bar**. Click the new item to open it. In the
Spotter window, **Edit** adds blocks, alerts, a look, a bar icon and a shortcut, and **File** shows the JSON.

**By hand.** Save this as `~/.config/spotter/spotters/api.json`. It checks a health URL every 30 seconds, shows the
latency in the bar, and says "Slow" once it has stayed over 800 ms for two minutes:

```json
{
  "name": "API health",
  "icon": "globe",
  "sources": { "api": { "url": "https://api.example.com/health", "every": "30s" } },
  "bar": { "blocks": ["latency"] },
  "blocks": [
    { "id": "latency", "type": "value", "title": "Latency", "value": "latency_ms", "unit": "ms",
      "better": "lower" }
  ],
  "alerts": [
    { "when": "latency_ms", "above": 800, "for": "2m", "say": "Slow" }
  ]
}
```

`latency_ms` and the other names are fields your API returns. Spotter reads them; it doesn't time the request itself.

## The file

Each spotter is one JSON object in `~/.config/spotter/spotters/<id>.json`. The file name, without `.json`, is its id.

Set `SPOTTER_DIR` to use another folder. A file with an error shows **File error** in the bar and keeps its last good
version until it's fixed; a file that never loaded shows by its id only. Removing a spotter moves its file to
`.trash/<id>-YYYYmmdd-HHMMSS.json` in the same folder. Spotter writes files whole (to a temporary file, then renamed
over), keeps keys in the order you wrote them, keeps fields it doesn't know about, and never saves over a file that
changed on disk since it was read, so an edit in the app never overwrites newer work by hand or by an agent.

```json
{
  "name": "Training run",
  "icon": "chart",
  "hotkey": "option+shift+t",
  "link": "http://127.0.0.1:8790/",
  "subtitle": "run.name",
  "look":    { "theme": "system", "figures": "plain", "accent": "#0a84ff" },
  "sources": { "run": { "url": "http://127.0.0.1:8790/data", "every": "5s" } },
  "status":  { "alive": "alive", "age": "log_age_s", "stale_after": "10m" },
  "bar":     { "blocks": ["progress", "mrr"], "icon": "chart" },
  "blocks": [
    { "id": "progress", "type": "progress", "value": "losses[-1][0]", "total": "= d.epochs * d.train_groups" },
    { "id": "mrr", "type": "value", "title": "MRR", "history": "evals[*][2]", "better": "higher", "baseline": "evals[0][2]" }
  ],
  "alerts": [
    { "when": "losses[-1][1]", "above": 2, "for": "2m", "say": "Loss {value}" }
  ]
}
```

| Field | Type | Default | What it does |
|---|---|---|---|
| `name` | text | required | The name in the popover, and in the bar when nothing else shows |
| `blocks` | list | required | What the popover shows, top to bottom. See [Blocks](#blocks) |
| `icon` | icon name | none | The spotter's icon, also used in the bar unless `bar.icon` says otherwise. See [Icons](#icons) |
| `sources` | object | none | Where data comes from, by name. The first one is the main source. See [Sources and values](#sources-and-values) |
| `bar` | object | name only | What the menu bar item shows. See [The bar](#the-bar) |
| `alerts` | list | none | When the item speaks up. See [Alerts](#alerts) |
| `look` | object | the default look | Theme, figure style and accent for this spotter. See [Looks and states](#looks-and-states) |
| `status` | object | none | Decides the status word (Live, Stale, Stopped…) and the dot in the bar. See [Status](#status) |
| `hotkey` | shortcut | none | Opens this spotter from anywhere, like `"option+shift+t"`. See [Shortcuts](#shortcuts) |
| `subtitle` | value | the source's address | The line under the name. With no source it reads "Saved on this Mac" |
| `link` | URL | none | Adds an **Open** button to the popover's footer. `http://` or `https://` only |
| `off` | true or false | `false` | `true` keeps the file but takes the spotter out of the bar: its sources stop, its alerts stay silent, and its shortcuts and switcher entry go. Turn it back on in Spotter's menu or the window; the field is removed |

### The bar

What the menu bar item shows, left to right: the icon, the pinned blocks' figures, a badge and a label. A dot appears
when the status warns. The item is never empty: with no icon and nothing pinned it shows the spotter's name.

To move an item, hold **⌘** and drag it along the bar; it keeps that place. To take one out without deleting it, turn it
off (`"off": true`, **Turn Off** in its right-click menu, or untick it in Spotter's menu).

| Field | Type | Default | What it does |
|---|---|---|---|
| `bar.blocks` | list of block ids | none | Blocks whose compact form shows in the bar. Each id must be a block in this file |
| `bar.icon` | icon name or `"none"` | the spotter's `icon` | The bar icon. `"none"` hides it; an unknown name shows a dot |
| `bar.badge` | value | none | A count in a small badge, like unread chats. Shown when it is a number |
| `bar.label` | text | none | A word after the figures. Also shown when nothing else is |
| `bar.alert` | value | none | When it is true (not `false`, `0`, `""` or empty), the item reads **Needs you** |

Only some blocks have a compact form in the bar:

| Block type | In the bar |
|---|---|
| `value` | Its figure, formatted with the block's `fmt` and `digits` |
| `progress` | A thin bar filled to `value / total` |
| `table` | The number of rows |
| `timer`, `counter`, `checklist` | The time left, the count, the items done |

### Status

The word under the spotter's name and the colour of its dot. Spotter works it out in this order; the first that
applies wins:

| State | When | Tone |
|---|---|---|
| File error | The file has an error | bad |
| Offline | The main source's last run failed | bad |
| Connecting | No reply from the main source yet | idle |
| Stopped | `status.alive` is `false` | bad |
| Stale | `status.age` (in seconds) is over `status.stale_after` | warn |
| Needs you | `bar.alert` is true | warn |
| The source's word | `status.word` gives one, like "Degraded performance" | from `status.tone`, or the word |
| Live | The spotter has a source and none of the above | live |
| Running | A spotter with no source whose timer runs | run |

| Field | Type | Default | What it does |
|---|---|---|---|
| `status.alive` | value | none | When it is `false`, the state is Stopped |
| `status.age` | value | none | How old the data is, in seconds |
| `status.stale_after` | duration | `"10m"` | The age after which the state is Stale |
| `status.word` | value | none | A word from the source to show as the state. `needs_you` reads "Needs you" |
| `status.tone` | value | the word | Which tone colours the word, if it differs from the word |

Words a source may use, and the tone each one gets:

| Tone | Words |
|---|---|
| good | `operational`, `none`, `done`, `passed`, `pass`, `ok`, `good` |
| warn | `degraded_performance`, `partial_outage`, `minor`, `needs_you`, `waiting`, `warn` |
| bad | `major_outage`, `major`, `critical`, `stopped`, `failed`, `fail`, `error`, `lost`, `bad` |
| run | `working`, `running`, `run` |
| best, idle, live | `best`, `idle`, `live` |

### Shortcuts

`hotkey` is written as modifiers, then one key, joined by `+`: `"option+shift+t"`, `"cmd+option+1"`,
`"cmd+control+space"`. It needs `option`, or `cmd` with `control`: `cmd` or `control` alone (with or without `shift`)
is how your apps' own shortcuts read, like `⌘C` or `⌃C`, and a global one would take them over.

| Part | Accepted |
|---|---|
| Modifiers | `cmd` or `command`; `option`, `opt` or `alt`; `control` or `ctrl`; `shift` |
| Key | A letter or digit, `space`, `f1` to `f19`, or one of `` - = [ ] ; ' , . / ` `` |

`⌥Space` opens the quick switcher. Spotters can also open with `⌥1` to `⌥9` by their place in the bar: turn `slots`
on in [settings.json](#settingsjson) or Settings. It's off at first, since many keyboards type a character with `⌥`
and a digit (`⌥3` is `#` on a British one).

### Icons

Icon names for `icon` and `bar.icon`: `agent`, `back`, `bell`, `blank`, `bolt`, `branch`, `chart`, `chat`, `check`,
`code`, `counter`, `crop`, `dot`, `drag`, `eye`, `file`, `folder`, `gear`, `globe`, `grid`, `info`, `key`, `link`,
`list`, `lock`, `log`, `mail`, `mic`, `minus`, `more`, `muted`, `next`, `off`, `ok`, `page`, `palette`, `pause`, `pen`,
`phone`, `photo`, `pin`, `play`, `plus`, `progress`, `qr`, `refresh`, `search`, `send`, `table`, `timer`, `trash`,
`user`, `users`, `value`, `warn`, `x`. Pick one in **Edit › Look** to see them all.

## Sources and values

Where a spotter's data comes from, and how to pick one figure out of it.

### Sources

`sources` names each source. Every source has either a `url` or a `command`. The first source is the main one: it
decides the status, and blocks read it unless they name another with `from`.

```json
"sources": {
  "run":  { "url": "http://127.0.0.1:8790/data", "every": "5s" },
  "evals": { "url": "file://~/runs/evals.jsonl", "lines": 200 },
  "disk": { "command": ["~/bin/disk.sh", "--json"], "every": "1m" }
}
```

| Field | Type | Default | What it does |
|---|---|---|---|
| `url` | URL | none | An `http://`, `https://` or `file://` address, or an `app://` source built into Spotter |
| `command` | text or list | none | A program to run on this Mac that prints JSON. Use `url` or `command`, not both |
| `every` | duration | settings `every` (5 s) | How often to check it |
| `lines` | number, 1 or more | all | For a `.jsonl` file: how many of the newest lines to read |
| `headers` | object | none | For a web `url`: headers to send, like `{"Authorization": "Bearer {secret:github}"}` |

| Kind | Example | What it reads |
|---|---|---|
| Web | `https://api.example.com/health` | A GET that returns JSON. Local (`http://127.0.0.1:…`) or online |
| File | `file://~/stats.json`, `file:///Users/me/stats.json` | A JSON file |
| JSON lines | `file://~/runs/evals.jsonl` | The newest `lines` lines that parse, as a list. Bad lines are skipped |
| Folder | `file://~/.config/spotter/jobs` | Every `*.json` file directly in it, as a list, each with its file name as `_id` |
| Command | `["~/bin/check.sh", "--json"]` | What the program prints |
| Built in | `app://ports` | What Spotter reads itself: every port a program of yours listens on, with `port`, `pid`, `name`, `command`, `folder`, `project`, `url`, and `from` (the `spotter run` job or agent session that started it). macOS's own programs and desktop apps (a browser's debugging port) are left out; Docker and OrbStack stay |

How each kind is run:

| Rule | Detail |
|---|---|
| Web | At most 1 MB and 10 s. A status outside 200–299, or a reply with an `"error"` field (text, or `true`), counts as a failure |
| File | At most 1 MB. A folder reads at most 500 files and 4 MB, newest first, and says when it left older ones out. Links and subfolders are skipped |
| Command | Run directly, never through a shell: a text command is split on spaces, a list is used as is. A bare name is looked up in `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`, `/bin`, `/usr/sbin`, `/sbin`; `~` is expanded. It runs in your home folder and is stopped after 20 s; output is capped at 1 MB |
| Command environment | Only `PATH`, `HOME`, `LANG`, `USER`, `LOGNAME`, `TMPDIR`, and `SPOTTER=1`. Nothing else from Spotter's own environment is passed on |
| Your OK | A command, or a file outside Spotter's folder, runs only after you allow it in the app. Spotter remembers the exact arguments and the contents of every file they name, so editing the script asks again. Approvals live in the app's own preferences, which spotter files and agents can't change |
| Timing | At most 4 sources run at once. After repeated failures a source waits 2×, 4×… its `every`, up to 5 minutes (or `every`, if longer). While the Mac sleeps nothing runs; on wake everything runs at once, so sleep never reads as stale data |

### Secrets

An API that needs a token reads it from `~/.config/spotter/secrets.json`, so the token never sits in a spotter file:

```json
{ "github": "ghp_…" }
```

```json
"sources": { "ci": { "url": "https://api.github.com/repos/me/app/actions/runs?per_page=5",
                     "headers": { "Authorization": "Bearer {secret:github}" } } }
```

- `secrets.json` must be private to you (`chmod 600 ~/.config/spotter/secrets.json`); otherwise Spotter refuses to read it.
- The first time a secret would go to a host, the popover asks ("send your secret "github" to api.github.com"). A spotter
  file can't send your token anywhere you haven't allowed.
- `secrets.json` is never read as a source, alone or as part of a folder.

### Durations

Durations are a number and a unit: `"30s"`, `"5m"`, `"1.5h"`, `"1d"`. They're used by `every`, `for`, `quiet`,
`stale_after`, and the timer's `focus` and `break`.

### Values

Anywhere a field takes a value, write a **path** into the source's data, or an **expression** starting with `=`.
A number or a list written directly is used as is.

| Path | Reads |
|---|---|
| `latency_ms` | A field |
| `run.epochs` | A field inside a field |
| `evals[0]` | The first item of a list |
| `evals[-1][2]` | The third item of the last item. Negative indexes count from the end |
| `sessions[*].status` | A list: `status` from every item of `sessions` |
| `losses[*][1]` | A list: the second item of every item |

An expression is JavaScript that returns a value. `d` is the source's data and, inside a table column, `r` is the row:

```json
{ "id": "done", "type": "value", "value": "= Math.round(100 * d.done / d.total)", "unit": "%" }
```

Expressions run in a sandbox: no page, no network, no files, and at most 100 ms each. A value that is
missing reads as nothing, and a block shows "—" or a short "No value yet" note instead of breaking.

## settings.json

App-wide settings, in `settings.json` next to the spotters folder (`~/.config/spotter/settings.json`). The Settings
tabs in the Spotter window write all of these except `order`, which you set in the file.

```json
{
  "order": ["training", "claude"],
  "switcher": "option+space",
  "slots": true,
  "quiet_hours": "22:00-07:00",
  "every": "5s",
  "show_icon": true
}
```

| Field | Type | Default | What it does |
|---|---|---|---|
| `order` | list of spotter ids | by id | The order spotters are listed in, and the order new items first appear in the bar, left to right. Spotters not listed follow, sorted by id. After that, ⌘-drag items in the bar: each keeps the place you give it |
| `slots` | true or false | `false` | `⌥1` to `⌥9` open spotters by their place in the bar, left to right as they sit now |
| `switcher` | shortcut | `"option+space"` | Opens the quick switcher |
| `quiet_hours` | `"HH:MM-HH:MM"` | none | During these hours alerts only tint. May wrap past midnight |
| `every` | duration | `"5s"` | How often a source without its own `every` is checked |
| `show_icon` | true or false | `true` | Whether the Spotter icon itself shows in the bar |
| `check_updates` | true or false | `true` | Once a day, ask GitHub's public API whether a newer Spotter is out. Nothing about you is sent |

## Blocks

What a popover can show. Every block has an `id` and a `type`; the rest depends on the type.

| Field | Type | Default | What it does |
|---|---|---|---|
| `id` | text | required | Unique in this file. `bar.blocks` uses it |
| `type` | block type | required | One of the types below |
| `title` | text | the id | The block's label |
| `from` | source name | the first source | Which source this block reads |

| Type | Shows | Reads a source |
|---|---|---|
| `value` | One figure, coloured against its own history | yes |
| `progress` | A bar toward a total, with an ETA | yes |
| `chart` | A line of `y` against `x` | yes |
| `table` | Rows from a list, with optional buttons | yes |
| `log` | The newest lines or events | yes |
| `sessions` | Coding agent sessions, and their questions | yes |
| `clip` | A crop of one element on a web page | no |
| `page` | A whole web page | no |
| `links` | Links you open often | no |
| `timer` | A focus and break timer | no, kept on this Mac |
| `counter` | A count toward a goal | no, kept on this Mac |
| `checklist` | Items to tick off | no, kept on this Mac |

### value

One figure. With a `history` it is coloured as best, better, worse or failing against its own past, and shows the best
so far; with a `baseline` it shows the change. Past figures come from the source: Spotter doesn't record them.

| Field | Type | Default | What it does |
|---|---|---|---|
| `value` | value | the last of `history` | The figure |
| `history` | value (list of numbers) | none | Past figures, oldest first |
| `better` | `"higher"` or `"lower"` | `"higher"` | Which direction is good |
| `baseline` | value | none | A figure to compare with: shows "+0.4 vs base" |
| `warn_above` | number | none | Marks the figure warn when over this |
| `warn_below` | number | none | Marks the figure warn when under this |
| `unit` | text | none | A unit after the figure, like `ms` |
| `fmt` | `"mmss"` or `"k"` | none | `mmss`: seconds as `1:18`. `k`: `12.4k`, `1.20M` |
| `digits` | number | 2 for fractions | Decimal places |

### progress

| Field | Type | Default | What it does |
|---|---|---|---|
| `value` | value | required | How far along |
| `total` | value | required | The end. The bar fills to `value / total` |
| `eta_min` | value | none | Minutes left: shows the finish time and minutes left |
| `ticks` | value (list) | none | Marks along the bar, in the same units as `total` |

### chart

A line through a list of figures. The list comes from the source: Spotter doesn't record past values.

| Field | Type | Default | What it does |
|---|---|---|---|
| `y` | value (list) | required | The line's points. Needs two or more |
| `x` | value (list) | 0, 1, 2… | Where each point sits |
| `markers` | value (list) | none | Vertical marks at these `x` positions |
| `better` | `"higher"` or `"lower"` | `"higher"` | Which direction is good |
| `digits`, `fmt` | as in `value` | 2 | How figures on the chart read |

### table

| Field | Type | Default | What it does |
|---|---|---|---|
| `rows` | value (list) | required | One row per item |
| `columns` | list | required | One column each. Fields below |
| `actions` | list | none | Buttons under a row. Fields below |

| Column field | Type | What it does |
|---|---|---|
| `label` | text | The column heading |
| `value` | value | Read from the row (`r`) |
| `fmt` | `"mmss"`, `"k"` or `"badge"` | `badge` shows the value as a coloured pill by its tone word |
| `fig` | true | Shows the value as a large figure |
| `cls` | value | A tone word (`good`, `warn`, `bad`, `run`, `best`) that colours the cell |
| `sub` | value | A small second line under the value |
| `align` | `"right"` | Right-aligns the column |
| `digits` | number | Decimal places |

| Action field | Type | What it does |
|---|---|---|
| `label` | text | The button's words |
| `call` | text | `allow` or `deny`: answers a coding agent's request. Shows only on a row whose `rid` is a request still waiting, as in the files `spotter hook` writes |
| `run` | text or list | A command to run on this Mac when pressed, like a source's `command`. Use `call` or `run`, not both |
| `open` | value | A web address to open in your browser when pressed, read from the row, like `"url"` |
| `stop` | value | On an `app://ports` row: the `pid` to stop. Spotter asks you first, then asks the process to quit (as Ctrl-C would), and only if it still listens on that row's port |
| `primary` | true | Draws it as the main button |
| `when` | value | Shows the button only for rows where this is true |

A `run` button asks for your OK the first time, the same way a command source does: Spotter remembers the exact
arguments and the contents of the files they name, so an edited script asks again. It runs like a source's command (no
shell, home folder, stopped after 20 s, output must be JSON), then the spotter's sources run again so the popover shows
the change at once. If it fails, the reason shows under the table. A one-row table makes a control panel:

```json
{ "id": "control", "type": "table", "rows": "= [d]",
  "columns": [{ "label": "State", "value": "= r.state", "fmt": "badge" }],
  "actions": [
    { "label": "Pause",  "when": "= r.state == 'running'", "run": ["~/bin/job.sh", "pause"] },
    { "label": "Resume", "when": "= r.state == 'paused'",  "run": ["~/bin/job.sh", "resume"], "primary": true }
  ] }
```

### log

| Field | Type | Default | What it does |
|---|---|---|---|
| `value` | value (list) | required | Lines as text, or objects with `text`, `t` (a time) and `cls` (a tone) |
| `last` | number | 6 | How many of the newest lines to show |
| `colors` | object | none | Regular expression → tone, like `{ "failed": "bad", "ok": "good" }`. The first match colours the line |

### sessions

Coding agent sessions, grouped as **Needs you** (with Deny and Allow where the agent can wait for an answer),
**Working** and **Recent**. See [Coding agents](#coding-agents).

| Field | Type | Default | What it does |
|---|---|---|---|
| `rows` | value (list) | the data itself when it is a list, else `"sessions"` | The sessions |

Each row may have:

| Row field | What it does |
|---|---|
| `status` | `needs_you` and `working` rows get their own groups; the newest four of the rest show under **Recent** |
| `project`, `agent` | The row's name, like "api-server · Claude Code" |
| `action` | What it's doing, in a few words |
| `files` | A list of files edited: shown as a count |
| `started`, `ended`, `last` | Times in seconds since 1970, for how long it has worked and how long ago it ended. `elapsed_s` and `ended_s` give ready counts of seconds instead |
| `ask`, `cmd` | For `needs_you`: what it asks, and the command or path |
| `asked` | For `needs_you`: when it asked, or `waiting_s` for a ready count of seconds |
| `rid`, `answer_by` | A request that can be answered from here, and until when. Spotter then shows what the hook recorded, not the row's own text |

### clip, page and links

| Type | Field | Type | Default | What it does |
|---|---|---|---|---|
| `clip` | `page` | URL | required | An `http://` or `https://` page |
| `clip` | `selector` | CSS selector | required | The element to show, like `#tower` |
| `clip` | `width` | number | 1280 | The width the page is laid out at |
| `clip` | `zoom` | number | fit | How much to scale the crop |
| `clip` | `style` | object | none | How the part looks: `background` (`page`, `none` or `dark`), `colors` (`original`, `mono`, `accent` or `invert`), `corners` (8), `zoom` (1) and `padding` (0) |
| `page` | `url` | URL | required | An `http://` or `https://` page, shown live. Like a clip, only a page on this Mac runs its scripts; a link you click opens in your browser |
| `page` | `height` | number | 300 | Height in the popover, in points |
| `page` | `width` | number | 408 | The width the page is laid out at |
| `page` | `zoom` | number | fit | Scale |
| `links` | `items` | list | required | Each `{ "label": "Docs", "url": "https://…" }`. Every url must be `http://` or `https://` |

In the Spotter window, **Pick on Page…** opens the page as the clip sees it: click a part to pick it, and Bigger or
Smaller to step out to the box around it or into it. A clip of a local page is live. A clip of an online page is a snapshot with scripts off. A page that refuses to be
embedded shows an **Open** button instead.

### timer, counter and checklist

![The Routine popover: a water counter at 0 of 8 glasses, reading at 0 of 30 minutes, and a four-item morning checklist.](../site/media/looks/system-routine.webp)

Kept on this Mac: these need no source, and their state stays in Spotter.

A **timer** runs focus laps and breaks, with **Start** (or **Pause**), **Skip** and **Reset**, and counts laps toward
today's goal. A **counter** adds its `step` each time you press **+**, takes it back with **−** (never below zero), and turns good when it reaches its goal. A
**checklist** ticks items off and remembers when each one was ticked.

Each can sit in the bar too: the time left, the count, or the items done.

| Type | Field | Type | Default | What it does |
|---|---|---|---|---|
| `timer` | `focus` | duration | `"25m"` | Length of a focus lap |
| `timer` | `break` | duration | `"5m"` | Length of a break |
| `timer` | `goal` | number | none | Laps to aim for today |
| `counter` | `goal` | number | none | The count to reach. The figure turns good when it does |
| `counter` | `step` | number | 1 | How much each press adds |
| `counter` | `unit` | text | none | Shown after the goal, like `glasses` |
| `checklist` | `items` | list of text | required | The items. Each remembers when it was ticked |

## Alerts

Rules that make a bar item speak up when a value changes.

Each rule watches one value and fires when it **changes** to match, never for something already true when Spotter
started or when the file was last changed. When it fires, the item hops, takes the rule's tint and says its word; with
`"show": "banner"` a notification appears too. During `quiet_hours` in settings.json, and while a spotter is muted,
alerts only tint.

```json
"alerts": [
  { "when": "latency_ms", "above": 800, "for": "2m", "say": "Slow" },
  { "when": "status", "is": "failed", "show": "banner", "tone": "bad", "say": "{name} failed" },
  { "offline": true, "for": "1m" }
]
```

| Field | Type | Default | What it does |
|---|---|---|---|
| `when` | value | required for `above`, `below`, `is`, `changes` | The value to watch |
| `above` | number | none | Fires when the value goes over this |
| `below` | number | none | Fires when the value goes under this |
| `is` | any | none | Fires when the value becomes exactly this |
| `changes` | `true` | none | Fires every time the value changes to something new (not to nothing) |
| `offline` | `true` | none | Fires when the state becomes Offline or Stopped |
| `needs_you` | `true` | none | Fires when the state becomes Needs you |
| `for` | duration | `0` | How long it must hold before it fires |
| `quiet` | duration | `"10m"` (`0` for `changes`) | The gap before it can fire again |
| `show` | `peek`, `quiet` or `banner` | `peek` | `peek`: hop, tint and word. `quiet`: tint only. `banner`: peek plus a notification |
| `tone` | `good`, `warn`, `bad` or `run` | `warn` (`run` for `changes`, `bad` for `offline`) | The tint |
| `say` | text | `"{value}"` | The word. `{value}` is the value, `{name}` the spotter's name. Offline says "{name} is offline", needs_you "Needs you" |
| `digits` | number | 2 for fractions | Decimal places for `{value}` |

Use exactly one condition per rule: `above`, `below`, `is`, `changes`, `offline` or `needs_you`. Rules that read a value
wait while the source has no data; `offline` and `needs_you` don't.

How `for` and `quiet` play out, for `{ "when": "latency_ms", "above": 800, "for": "2m" }`:

| What happens | Fires? |
|---|---|
| Latency is already over 800 when Spotter starts | No: already true at start |
| It goes over 800 for one minute, then back | No: it didn't hold for 2 minutes |
| It goes over 800 and stays there 2 minutes | Yes, once |
| It stays over 800 for an hour | No more: it fires again only after it goes back under first |
| It drops back, then goes over again 5 minutes after it fired | No: inside the 10-minute quiet gap |
| It goes over again 12 minutes after it fired, and holds 2 minutes | Yes |

## Looks and states

How a popover looks, and how a figure shows it got better or worse.

![The CI popover in each look.](../site/media/looks/system-ci.webp "looks")

One line in the file picks a look for that spotter. The menu bar itself is never restyled.

A look restyles the whole popover: its ground, type, figures, tables, buttons and the colours of its states. Pick one in
**Edit › Look**, or write it in the file. Spotters that don't name a look use the default look, set in the Spotter
window.

`figures` sets how changed digits move: they roll (`plain`) or flip like a departures board (`flap`). `accent` tints
buttons and highlights.

```json
"look": {
  "theme": "papaya",
  "figures": "flap",
  "accent": "#ff9f0a"
}
```

| Field | Type | Default | What it does |
|---|---|---|---|
| `look.theme` | look name | the default look | `system`, `pitwall`, `paper`, `night`, `papaya`, `green`, `graphite`, `dune` or `signal` |
| `look.figures` | `"plain"` or `"flap"` | `"plain"` | How changed digits move: they roll (`plain`) or flip like a departures board (`flap`) |
| `look.accent` | colour | the look's | A colour like `#0a84ff` or `#38bdf8` |

| Look | Name in the file |
|---|---|
| System | `system` |
| Pit wall | `pitwall` |
| Paper | `paper` |
| Night | `night` |
| Papaya | `papaya` |
| Racing green | `green` |
| Graphite | `graphite` |
| Dune | `dune` |
| Signal | `signal` |

### States

A `value` block with a `history` compares its latest figure with the one before and marks it. Each look colours the
states its own way.

| State | When |
|---|---|
| best | The best figure in the history (highest, or lowest when `better` is `"lower"`) |
| good | Better than the figure before |
| warn | Worse than the figure before, or over `warn_above` / under `warn_below` |
| plain | The same as before, or fewer than two figures |

Tables, logs and status words add two more tones: **bad** (failing, offline) and **run** (in progress). See
[Status](#status) for the words that map to each.

## Background jobs

`spotter run` starts a command in the background so it outlives the shell (or coding agent) that started it, and
keeps a record Spotter can show.

```
spotter run --name "Dev server" --url http://localhost:3000 -- npm run dev
spotter jobs
spotter stop dev-server
```

Each job is `~/.config/spotter/jobs/<id>.json`, and its output goes to `~/.config/spotter/jobs/<id>.log`.

| Field | What it holds |
|---|---|
| `name` | The `--name` you gave, or the command |
| `command` | The command and its arguments |
| `folder` | Where it was started |
| `status` | `starting`, `running`, `done`, `failed`, `stopped` or `lost` |
| `exit` | The exit code, once it ends |
| `started`, `ended` | When it started and ended |
| `url` | The `--url` you gave, for an **Open** button |
| `tail` | The last lines of its output |
| `progress` | How far along it is, read from its output: `done`, `total`, and `eta` (when it should finish, in seconds since 1970) once the pace is known. A count like `[101/500]` or `101/500`, or a percent like `45%`, counts; a tqdm bar counts as its count |
| `seen` | A heartbeat the supervisor rewrites every 5 s while the job runs |

**One rule** for every reader: a `running` or `starting` job whose `seen` is over 15 s old, or missing, is `lost` (its
supervisor is gone, after a restart say). Nothing writes "lost"; `spotter jobs`, the Jobs spotter and the MCP all work
it out the same way. `spotter stop` stops the job and everything it started.

A `file://` source that names a folder reads every `*.json` in it as a list (each with its file name as `_id`), so one
spotter shows every job. A ready-made one, with a banner when a job fails:
[jobs.json](../Tests/SpotterCoreTests/Fixtures/jobs.json).

> **Tip:** Tell your agent once, for example in `CLAUDE.md` or `AGENTS.md`: *"Start long-running commands (dev servers, watchers,
> builds) with `spotter run --name NAME -- COMMAND`, and check them with `spotter jobs`."*

## Tasks

Long work an agent reports as it goes: a migration, a batch of edits, an eval run. Hooks already show that a session is
working; a task adds how far along it is, and lasts across sessions.

```
$ spotter task "Migrate tables" --of 120
migrate-tables
$ spotter task migrate-tables 40 "orders next"
$ spotter task migrate-tables done          # or: failed "tables 41-44 have bad foreign keys"
```

Each task is `~/.config/spotter/tasks/<id>.json` (readable only by you): `name`, `status` (`running`, `done`,
`failed`), `done`, `total`, `note` (at most 120 characters, obvious tokens hidden), `project` (the folder it was started
in), `started`, `updated`. Finished tasks are removed after a day, unfinished ones after a week without an update. A
ready-made spotter shows them all, says **stalled** for a running task with no update for 30 minutes, and sends a
banner when one fails or stalls: [tasks.json](../Tests/SpotterCoreTests/Fixtures/tasks.json).

**Telling your agent.** The Claude Code plugin's skill does it for Claude. For other agents, add this to `AGENTS.md`
(Codex, Cursor, Copilot) or `GEMINI.md`:

> When a task will take more than about 5 minutes and has countable steps (migrations, batch edits, eval runs), run
> `spotter task "<name>" --of <N>` first, update it every few steps with `spotter task <id> <n> "<note>"`, and end with
> `spotter task <id> done` or `failed "<why>"`. Skip it for short tasks, and skip it silently if `spotter` isn't installed.

## Coding agents

See every coding agent session in the bar, and answer its permission requests from there.

### Agents writing spotters

One guide tells an agent everything it needs to write a spotter: the steps (look at the real data, write the smallest
file, `spotter check` it), every field, source, value, block type, alert and icon, ready recipes, and the rules (tokens
only through `secrets.json`, never overwrite a file unread). Three ways in, the same text:

| Agent | How it gets the guide |
|---|---|
| Claude Code | The plugin's skill (`/plugin install spotter@spotter`) loads it when you ask for something in the menu bar |
| Any agent with a shell (Codex, Gemini CLI, Cursor, Copilot CLI, OpenCode…) | `spotter guide`. Add one line to `AGENTS.md` or `GEMINI.md`: *"Before writing or changing a spotter file, run `spotter guide` and follow it."* |
| Any agent with MCP | The `guide` tool of `spotter mcp` |

`spotter guide --skill` prints it as a `SKILL.md`, for agents that load skills from a folder.

![The Agents popover: a session waiting for Allow or Deny, two sessions at work and one finished.](../site/media/looks/system-agents.webp)

**Set up:** `spotter setup AGENT` (for example `spotter setup claude-code`) adds the hooks to that agent's config file. It
shows what it will add and asks first, keeps the old file as `<file>.before-spotter`, and leaves a file with comments
alone. `spotter setup AGENT remove` takes them out again.

`spotter hook AGENT` is one hook for every agent below. Each event updates `~/.config/spotter/agents/<agent>-<session>.json`
(readable only by you): agent, project, status (`idle`, `working`, `needs_you`, `done`), a short action ("Running npm
test", "Editing list.ts"), files edited, and for a permission request what it asks to run (first 160 characters).
Prompts, tool output and file contents are never written. Sessions untouched for a day are removed.

> **Note:** Allow and Deny from the menu bar work where the agent has an event that fires only when it would ask you (Claude
> Code and Codex): the hook waits up to 20 s for your answer, then the agent asks in its own window as usual. Spotter says
> "Allowed" only once the hook has taken the answer. The others are watched, never held up: Cursor and Gemini CLI only
> have before-tool hooks, which fire on every call, and Copilot CLI's permissionRequest runs before its own rules (so
> also for calls it already allows); its permission_prompt notification shows the session as needing you instead. A ready-made spotter:
> [agents.json](../Tests/SpotterCoreTests/Fixtures/agents.json).

**Or, for Claude Code, the plugin.** In Claude Code, run `/plugin marketplace add samarthpatel24/Spotter`, then
`/plugin install spotter@spotter`. Its hooks run the same `spotter hook claude-code`, so use the plugin or
`spotter setup claude-code`, not both (the plugin steps aside when your settings already have the hook). It never edits
your Claude Code settings. Remove it with `/plugin uninstall spotter@spotter`.

| Agent | Config file | Events to hook | Command |
| --- | --- | --- | --- |
| Claude Code | `~/.claude/settings.json` | SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, PermissionRequest, Notification, Stop, SessionEnd | `spotter hook claude-code` |
| Codex | `~/.codex/hooks.json` | SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, PermissionRequest, Stop, SessionEnd | `spotter hook codex` |
| Gemini CLI | `~/.gemini/settings.json` | SessionStart, BeforeAgent, BeforeTool, AfterTool, AfterAgent, SessionEnd | `spotter hook gemini-cli` |
| Cursor | `~/.cursor/hooks.json` | sessionStart, beforeSubmitPrompt, preToolUse, postToolUse, stop, sessionEnd | `spotter hook cursor` |
| Copilot CLI | `~/.copilot/hooks/spotter.json` | sessionStart, userPromptSubmitted, preToolUse, postToolUse, notification, agentStop, sessionEnd | `spotter hook copilot-cli EVENT` |

Claude Code, Codex and Gemini CLI use the same shape (one entry per event):

```json
{"hooks": {"PreToolUse": [{"hooks": [{"type": "command", "command": "spotter hook claude-code"}]}]}}
```

Cursor:

```json
{"version": 1, "hooks": {"preToolUse": [{"command": "spotter hook cursor"}]}}
```

Copilot CLI names the event on the command line:

```json
{"version": 1, "hooks": {"preToolUse": [{"type": "command", "bash": "spotter hook copilot-cli preToolUse"}]}}
```


## Command line

The `spotter` command. It lives inside Spotter.app: Homebrew links it into its `bin`, and `tools/build-app.sh` links
it as `~/.local/bin/spotter`. Run `spotter help` for this list.

| Command | What it does |
|---|---|
| `spotter run [--name NAME] [--url URL] -- COMMAND [ARGS...]` | Starts COMMAND in the background so it outlives this shell, and shows it in Spotter. Prints the job's id; its output goes to `~/.config/spotter/jobs/<id>.log` |
| `spotter jobs` | Lists jobs, one per line: id, status, name, and the exit code or URL |
| `spotter jobs --json` | The same, as JSON, each with its `_id` |
| `spotter stop ID` | Stops a job and everything it started |
| `spotter task NAME [--of TOTAL]` | Starts a task and prints its id. See [Tasks](#tasks) |
| `spotter task ID STEPS\|done\|failed [NOTE]` | Moves a task on (how many steps are done), or ends it |
| `spotter guide [--skill]` | How to write a spotter file, for a coding agent. See [Agents writing spotters](#agents-writing-spotters) |
| `spotter check FILE` | Checks a spotter file: prints `ok`, or what is wrong and exits 1 |
| `spotter setup AGENT [remove]` | Adds `spotter hook AGENT` to that agent's hook config, or takes it out. Shows the change and asks first; keeps a backup |
| `spotter mcp` | A read-only MCP server: `guide`, `list`, `get` and `check` spotter files, and `state` (what the menu bar shows, statuses only). Add it with `claude mcp add spotter -- spotter mcp` |
| `spotter hook AGENT [EVENT]` | For an agent's hook config: reads one hook event on stdin and keeps the session in `~/.config/spotter/agents`. AGENT is `claude-code`, `codex`, `gemini-cli`, `cursor` or `copilot-cli`. EVENT only for `copilot-cli`. It never gets in the agent's way: no output and exit 0 unless it has an answer to give |

```
$ spotter run --name "Dev server" --url http://localhost:3000 -- npm run dev
dev-server
Started dev-server. Log: ~/.config/spotter/jobs/dev-server.log. Stop it with: spotter stop dev-server
$ spotter jobs
dev-server  running  Dev server  http://localhost:3000
build  failed  Build  exit 1
$ spotter stop dev-server
Stopped dev-server
```

### Files and variables

| Path or variable | What it is |
|---|---|
| `~/.config/spotter/spotters/<id>.json` | One file per spotter |
| `~/.config/spotter/spotters/.trash/` | Removed spotters |
| `~/.config/spotter/settings.json` | App-wide settings |
| `~/.config/spotter/jobs/<id>.json`, `<id>.log` | Background jobs and their output |
| `~/.config/spotter/agents/<agent>-<session>.json` | Coding agent sessions |
| `~/.config/spotter/tasks/<id>.json` | Tasks agents report with `spotter task` |
| `~/.config/spotter/secrets.json` | Tokens for `headers` (`{secret:NAME}`); private to you |
| `~/.config/spotter/state.json` | What the running app shows, for `spotter mcp` |
| `SPOTTER_DIR` | Use another folder for spotter files |
| `SPOTTER=1` | Set for every command a source runs, so a script can tell |
