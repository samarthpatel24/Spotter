/// The guide for coding agents: how to write, check and change spotter files, report long work and run long processes.
/// One text, three ways in: `spotter guide` (any agent with a shell), the MCP server's `guide` tool, and the Claude Code
/// skill (`claude-plugin/skills/spotter/SKILL.md`, which `spotter guide --skill` prints; a test keeps them the same).
/// Tests also check that every block type, look and icon is listed here and that each full example passes `check`.
public enum Guide {
    /// For the skill's front matter: when an agent should reach for it.
    public static let description = "Spotter is a Mac menu bar app; each menu bar item is one JSON file in ~/.config/spotter/spotters/. Use when the user asks to watch, monitor or track something in the menu bar (an API, a build, CI, a status page, a training run, a file, a script's output), to add, change, fix or turn off a spotter, or to start work that will take more than about 5 minutes and has countable steps (migrations, batch edits, eval runs), so its progress shows in the bar. Also use to run a dev server or long process so it outlives the session."

    /// The skill file: front matter, then the guide.
    public static var skill: String { "---\nname: spotter\ndescription: \(description)\n---\n\n" + text }

    public static let text = #"""
# Spotter

Spotter shows small JSON files as Mac menu bar items. Each file is one **spotter**: where its data comes from
(`sources`), what the bar shows (`bar`), what its popover shows (`blocks`) and when it speaks up (`alerts`). It stays
quiet until a value crosses a line the file sets; then the item hops, tints and says one word. Spotter applies a saved
file within a second. This guide is everything needed to write one; the long reference is
https://github.com/samarthpatel24/Spotter/blob/main/docs/spotter-files.md

First, see what is installed:

```sh
ls ~/.config/spotter/spotters 2>/dev/null; command -v spotter || ls ~/.local/bin/spotter 2>/dev/null
```

- No `spotters` folder: Spotter isn't set up. You can still write the file (make the folder); tell the user it shows
  once they install Spotter: https://spotter.sammatrix.in/install
- No `spotter` command: skip the steps below that use it (`check`, `task`, `run`) and don't mention them.

## Write a spotter, step by step

1. **Pick the file**: `~/.config/spotter/spotters/<id>.json`. The id is lowercase letters, digits, `-` and `_`.
   Never overwrite a file you haven't read; to change one, read it, edit only what you must, keep its other fields.
   To hide one without deleting it, set `"off": true`.
2. **Look at the real data first**, so every path you write exists:
   `curl -s URL | head -c 3000`, `head -c 3000 FILE`, or run the command once. Note the exact field names.
3. **Write the smallest file that does the job**: a name, an icon, one source, the one or two figures that matter in
   the bar, and an alert only if the user wants to hear about something.
4. **Check it**: `spotter check ~/.config/spotter/spotters/<id>.json` prints `ok` or exactly what is wrong. Fix and
   check again until it says `ok`.
5. **Tell the user** what it watches, what the bar shows, when it will speak up, and anything that waits for their
   OK in the popover (a command, a file outside `~/.config/spotter`, a secret sent to a host).

```json
{
  "name": "API health",
  "icon": "globe",
  "sources": { "api": { "url": "https://api.example.com/health", "every": "30s" } },
  "bar": { "blocks": ["latency"] },
  "blocks": [
    { "id": "latency", "type": "value", "title": "Latency", "value": "latency_ms", "unit": "ms", "better": "lower" }
  ],
  "alerts": [ { "when": "latency_ms", "above": 800, "for": "2m", "say": "Slow" } ]
}
```

## The file

| Field | Required | What it is |
|---|---|---|
| `name` | yes | The name in the popover, and in the bar when nothing else shows |
| `blocks` | yes | The popover, top to bottom (a list; may be empty). See Blocks |
| `icon` | no | One of the icon names below |
| `sources` | no | Where data comes from, by name. The first one is the main source |
| `bar` | no | What the menu bar item shows. Without it, the bar shows the icon or the name |
| `alerts` | no | When the item speaks up |
| `status` | no | The word under the name (Live, Stale, Stopped, or the source's own word) |
| `look` | no | The popover's theme, figure style and accent colour |
| `subtitle` | no | A value for the line under the name |
| `link` | no | An `https://` page for the popover's Open button |
| `hotkey` | no | A shortcut that opens it, like `"option+shift+t"` (needs option, or cmd with control) |
| `off` | no | `true` keeps the file but takes it out of the bar and stops it |

Spotter keeps fields it doesn't know and the order you wrote them, so a file can carry notes of its own.

## Sources

```json
"sources": {
  "api":   { "url": "https://api.example.com/stats", "every": "30s" },
  "local": { "url": "http://127.0.0.1:8790/data", "every": "5s" },
  "file":  { "url": "file://~/runs/metrics.jsonl", "lines": 500 },
  "jobs":  { "url": "file://~/.config/spotter/jobs" },
  "disk":  { "command": ["~/bin/disk.sh", "--json"], "every": "1m" }
}
```

- `url`: `https://` or `http://` (a GET that returns JSON), `file://~/x.json` (a JSON file), a `.jsonl` file (the newest
  `lines` lines, as a list), or a folder (every `*.json` in it, as a list, each with its file name as `_id`).
- `command`: a program that prints JSON, as a list of words. No shell: no pipes, `&&`, globs or `$VARS`; wrap those in a
  script. It runs in the home folder, with 20 s and 1 MB limits.
- `every`: how often, like `"5s"`, `"30s"`, `"5m"` (default 5 s). Use 30 s or more for online APIs.
- `headers`: for web urls, like `{"Authorization": "Bearer {secret:github}"}`. See Rules for secrets.
- A command, or a file outside `~/.config/spotter`, runs only after the user clicks Allow in the popover. Say so.
- Blocks read the first source unless they say `"from": "<source name>"`.

## Values

Anywhere a field takes a value, write a **path** into the source's data or a JavaScript **expression** after `=`.

| Path | Reads |
|---|---|
| `latency_ms` | a field |
| `run.epochs` | a field inside a field |
| `evals[0]`, `evals[-1]` | the first, the last item of a list |
| `evals[-1][2]` | the third item of the last item |
| `runs[*].status` | a list: `status` from every item |
| `[-1].loss`, `[*].loss` | the same on data that is itself a list (a `.jsonl` file, a folder) |

Expressions: `d` is the source's data, and inside a table column `r` is the row.
`"= Math.round(100 * d.done / d.total)"`, `"= d.items.filter(i => i.state == 'open').length"`,
`"= d.runs.slice().sort((a, b) => b.t - a.t)"`. They run sandboxed (no network, files or page) for at most 100 ms;
`d` is shared and read-only, so copy before sorting (`slice()`). A missing value shows as "—", never an error.

## Blocks

Every block has a unique `id` and a `type`; `title` (defaults to the id) and `from` are optional.

| Type | Fields |
|---|---|
| `value` | `value` (the figure), `history` (a list of past figures, oldest first), `better` (`"higher"` or `"lower"`), `baseline`, `warn_above`, `warn_below`, `unit`, `fmt` (`"mmss"`, `"k"`), `digits` |
| `progress` | `value`, `total` (required), `eta_min` (minutes left), `ticks` |
| `chart` | `y` (a list, two or more points; required), `x`, `markers`, `better`, `digits`, `fmt` |
| `table` | `rows` (a list), `columns` (each `{"label", "value", "fmt": "badge", "cls", "sub", "align": "right", "digits", "fig": true}`, where `value` reads the row `r`), `actions` (buttons: `{"label", "run": [command] or "open": value, "when", "primary": true}`) |
| `log` | `value` (lines as text, or objects with `text`, `t`, `cls`), `last` (default 6), `colors` (`{"regex": "tone"}`) |
| `sessions` | coding agent sessions from `spotter hook` files; `rows` optional |
| `clip` | `page` (an http(s) url), `selector` (CSS, like `#status`), `width`, `zoom`, `style` |
| `page` | `url`, `height` (300), `width`, `zoom`: a live web page (scripts only for pages on this Mac) |
| `links` | `items`: `[{"label": "Docs", "url": "https://…"}]` |
| `timer` | `focus` (`"25m"`), `break` (`"5m"`), `goal`: kept on this Mac, no source |
| `counter` | `goal`, `step` (1), `unit`: kept on this Mac, no source |
| `checklist` | `items` (a list of text): kept on this Mac, no source |

Tone words colour badges, `cls` and status: `good`, `warn`, `bad`, `run`, `best`, `idle`, `live`, plus words sources
use, such as `ok`, `passed`, `done` (good), `waiting`, `degraded_performance` (warn), `failed`, `error`, `stopped`
(bad), `running`, `working` (run).

## Bar

`"bar": {"blocks": ["latency"], "icon": "bolt", "badge": "unread", "label": "API", "alert": "= d.waiting > 0"}`

- `blocks`: ids of blocks to show in the bar. Only `value` (its figure), `progress` (a thin bar), `table` (its row
  count), `timer`, `counter` and `checklist` show there. Keep it to one or two.
- `icon`: overrides the spotter's icon here, or `"none"`. `badge`: a count. `label`: a short word after the figures.
- `alert`: when true, the item reads "Needs you".

## Alerts

```json
"alerts": [
  { "when": "latency_ms", "above": 800, "for": "2m", "say": "Slow" },
  { "when": "status", "is": "failed", "show": "banner", "tone": "bad", "say": "{name} failed" },
  { "offline": true, "for": "1m" }
]
```

- Exactly one condition per rule: `above` or `below` (a number), `is` (exact value), `changes: true`, `offline: true`,
  `needs_you: true`. The first four need `when` (a value).
- `for`: how long it must hold (`"2m"`). `quiet`: the gap before it can fire again (default `"10m"`).
- `say`: the word; `{value}` and `{name}` fill in. `tone`: `good`, `warn` (default), `bad`, `run`.
  `show`: `peek` (default: hop, tint, word), `quiet` (tint only) or `banner` (plus a notification).
- Alerts fire when something **changes** to match, never for something already true when Spotter starts.

## Status

`"status": {"word": "= d.state", "tone": "= d.ok ? 'good' : 'bad'", "alive": "running", "age": "log_age_s", "stale_after": "10m"}`

`word` shows a word from the data as the state (tone words colour it). `alive` false reads Stopped; `age` (seconds)
over `stale_after` reads Stale. With none of these, a spotter with a working source reads Live.

## Look and icons

`"look": {"theme": "night", "figures": "flap", "accent": "#38bdf8"}`. Themes: `system`, `pitwall`, `paper`, `night`,
`papaya`, `green`, `graphite`, `dune`, `signal`. Figures: `plain` (roll) or `flap` (departures board). Leave `look`
out unless the user asks; they usually pick it in the app.

Icons, by meaning:
- Status: `ok`, `check`, `x`, `warn`, `info`, `bell`, `muted`, `off`, `dot`, `blank`
- Data: `chart`, `value`, `progress`, `counter`, `table`, `log`, `list`, `grid`, `timer`
- Work: `agent`, `code`, `branch`, `bolt`, `gear`, `key`, `lock`, `search`, `refresh`, `eye`, `pen`, `crop`, `palette`, `drag`
- Things: `file`, `folder`, `page`, `photo`, `link`, `globe`, `pin`, `qr`, `trash`
- People and messages: `user`, `users`, `chat`, `mail`, `send`, `phone`, `mic`
- Controls: `play`, `pause`, `plus`, `minus`, `back`, `next`, `more`

## Recipes

GitHub Actions, the latest run of a repo, with a banner when it fails. The bar shows the icon with a dot while the
latest run failed; the token lives in secrets.json:

```json
{
  "name": "CI",
  "icon": "branch",
  "link": "https://github.com/OWNER/REPO/actions",
  "sources": { "gh": { "url": "https://api.github.com/repos/OWNER/REPO/actions/runs?per_page=10", "every": "1m",
                       "headers": { "Authorization": "Bearer {secret:github}" } } },
  "status": { "word": "= d.workflow_runs[0].conclusion || d.workflow_runs[0].status",
              "tone": "= ({success: 'good', failure: 'bad'})[d.workflow_runs[0].conclusion] || 'run'" },
  "blocks": [
    { "id": "runs", "type": "table", "title": "Recent runs", "rows": "workflow_runs",
      "columns": [ { "label": "Workflow", "value": "name" },
                   { "label": "Result", "value": "= r.conclusion || r.status", "fmt": "badge" } ],
      "actions": [ { "label": "Open", "open": "html_url" } ] }
  ],
  "alerts": [ { "when": "workflow_runs[0].conclusion", "is": "failure", "show": "banner", "tone": "bad", "say": "{name} failed" } ]
}
```

A training run that appends one JSON line per step to a file, like `{"step": 120, "loss": 2.31, "time": 1767000000}`
(it asks once to read the file, since it's outside `~/.config/spotter`):

```json
{
  "name": "Training",
  "icon": "chart",
  "sources": { "log": { "url": "file://~/runs/train/metrics.jsonl", "lines": 2000, "every": "10s" } },
  "status": { "age": "= Date.now() / 1000 - d.at(-1).time", "stale_after": "10m" },
  "bar": { "blocks": ["steps", "loss"] },
  "blocks": [
    { "id": "steps", "type": "progress", "title": "Steps", "value": "[-1].step", "total": 10000 },
    { "id": "loss", "type": "value", "title": "Loss", "history": "[*].loss", "better": "lower", "digits": 3 },
    { "id": "curve", "type": "chart", "title": "Loss", "x": "[*].step", "y": "[*].loss", "better": "lower" }
  ],
  "alerts": [ { "when": "[-1].loss", "above": 5, "say": "Loss {value}" } ]
}
```

A script's output as a table with a button (the script prints `{"queues": [{"name": …, "depth": …}]}`; the user
allows it once):

```json
{
  "name": "Queues",
  "icon": "list",
  "sources": { "q": { "command": ["~/bin/queues.sh"], "every": "1m" } },
  "bar": { "blocks": ["deep"] },
  "blocks": [
    { "id": "deep", "type": "value", "title": "Deepest", "value": "= Math.max(...d.queues.map(q => q.depth))", "warn_above": 1000 },
    { "id": "all", "type": "table", "title": "Queues", "rows": "queues",
      "columns": [ { "label": "Queue", "value": "name" }, { "label": "Depth", "value": "depth", "align": "right" } ],
      "actions": [ { "label": "Drain", "run": ["~/bin/queues.sh", "drain"], "when": "= r.depth > 0" } ] }
  ]
}
```

## Rules

- **Tokens never go in a spotter file.** Write `{secret:NAME}` in a header and ask the user to add
  `{"NAME": "…"}` to `~/.config/spotter/secrets.json` and `chmod 600` it. Never read or write that file yourself.
  Secrets go only over https, and the first use asks the user to allow that secret for that host.
- Never write a spotter that runs something destructive on its own; a `run` button is pressed by the user.
- Don't poll faster than the data changes, and keep online sources at 30 s or more.
- Paths must match the real data; check it first (step 2), then `spotter check`.
- One spotter per thing watched. Don't fold unrelated things into one file.

## Long work: report progress

For work over about 5 minutes with countable steps, and only then:

```sh
spotter task "Migrate tables" --of 120     # prints an id, e.g. migrate-tables
spotter task migrate-tables 40 "orders next"
spotter task migrate-tables done           # or: failed "tables 41-44 have bad foreign keys"
```

Update every few steps, not every step. End every task you start with `done` or `failed`. It shows in the user's
Tasks spotter; if they have none, offer to add it (the Tasks template at https://spotter.sammatrix.in/templates).

## Long processes: run them through Spotter

Start dev servers, watchers and long scripts with `spotter run` so they outlive this session and show in the Jobs
spotter: `spotter run --name "Dev server" --url http://localhost:3000 -- npm run dev`. `spotter jobs` lists them and
`spotter stop <id>` ends one. A job that prints progress as `[12/500]` or `45%` (tqdm bars work) shows how far along
it is and the time left, with no spotter file to write.

"""#
}
