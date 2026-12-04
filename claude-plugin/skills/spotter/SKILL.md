---
name: spotter
description: Spotter is a Mac menu bar app; each menu bar item is one JSON file in ~/.config/spotter/spotters/. Use when the user asks to watch, monitor or track something in the menu bar (an API, a build, CI, a status page, a training run, a file, a script's output), to add, change or fix a spotter, or to start work that will take more than about 5 minutes and has countable steps (migrations, batch edits, eval runs), so its progress shows in the bar. Also use to run a dev server or long process so it outlives the session.
---

# Spotter

Spotter shows small JSON files as Mac menu bar items. It stays quiet until something crosses a line the file sets,
then the item hops, tints and says one word. Full format: https://github.com/samarthpatel24/Spotter/blob/main/docs/spotter-files.md

Before anything, check what is installed:

```sh
ls ~/.config/spotter/spotters 2>/dev/null; command -v spotter || ls ~/.local/bin/spotter 2>/dev/null
```

- No `spotters` folder: Spotter isn't set up. You can still write the file (make the folder), but tell the user it shows
  once they install Spotter: https://spotter.sammatrix.in/install
- No `spotter` command: skip everything below that uses it (`check`, `task`, `run`) and say nothing about it.

## Add or change a spotter

1. Pick the file: `~/.config/spotter/spotters/<id>.json`, where `<id>` is lowercase letters, digits, `-` and `_`.
   Never overwrite an existing file without asking; read it first if you are changing it.
2. Find the data: a URL that returns JSON (try it with `curl -s URL | head -c 2000`), a JSON or `.jsonl` file, a folder
   of JSON files, or a command that prints JSON. Write values as paths into that data (`latency_ms`, `runs[0].status`,
   `items[-1]`, `rows[*].name`) or as JavaScript after `=`, where `d` is the data (`"= d.done / d.total * 100"`).
3. Write the file, then check it: `spotter check ~/.config/spotter/spotters/<id>.json` prints `ok` or what is wrong.
   The bar updates within a second of saving.
4. Tell the user what it watches and when it will speak up.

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

The parts:

- `sources`: by name; the first is the main one. `{"url": "https://…" | "file://~/x.json", "every": "30s"}` or
  `{"command": ["~/bin/check.sh", "--json"]}`. A command, or a file outside `~/.config/spotter`, runs only after the
  user clicks Allow in the popover: tell them. No shell, so no pipes or `$VARS` in a command.
- **Tokens never go in a spotter file.** Use `"headers": {"Authorization": "Bearer {secret:github}"}` and ask the user to
  put `{"github": "…"}` in `~/.config/spotter/secrets.json` (then `chmod 600` it). Never read or write that file
  yourself. The first use asks the user to allow that secret for that host.
- `blocks` (each needs a unique `id` and a `type`):
  `value` (`value`, `history`, `better`, `unit`), `progress` (`value`, `total`), `chart` (`y`, `x`),
  `table` (`rows`, `columns`: `[{"label", "value", "fmt": "badge"}]`, where `r` is the row), `log`, `links`
  (`items`: `[{"label", "url"}]`), `page` (`url`), `timer`, `counter`, `checklist`.
- `bar.blocks`: ids of `value`, `progress` or `table` blocks to show in the bar. `bar.badge`: a count.
- `alerts`: one condition each: `above`, `below`, `is`, `changes: true`, `offline: true`. Optional `for` ("2m"),
  `say` ("{name} failed", "{value}"), `"show": "banner"` for a notification. They fire on change, never for something
  already true when Spotter starts.
- `status.word`: a word from the data shown as the state (`"= d.status"`); `failed`, `running`, `done` colour it.
- `icon`: one of chart, agent, branch, timer, globe, chat, check, search, gear, list, key, bell, warn, bolt, code,
  file, folder, mail, lock, link, eye, user, play, pause, progress, table, log, value.
- `link`: an `https://` page for the popover's Open button.

## Long work: report progress

For work over about 5 minutes with countable steps, and only then:

```sh
spotter task "Migrate tables" --of 120     # prints an id, e.g. migrate-tables
spotter task migrate-tables 40 "orders next"
spotter task migrate-tables done           # or: failed "tables 41-44 have bad foreign keys"
```

Update every few steps, not every step. End every task you start with `done` or `failed`. The user sees it in their
Tasks spotter; if they have none, offer to add it (the Tasks template at https://spotter.sammatrix.in/templates).

## Long processes: run them through Spotter

Start dev servers, watchers and long scripts with `spotter run` so they outlive this session and show in the Jobs
spotter: `spotter run --name "Dev server" --url http://localhost:3000 -- npm run dev`. `spotter jobs` lists them and
`spotter stop <id>` ends one.

For a long job with countable steps (an eval, a training run, a batch script), start it with `spotter run` and have
it print progress as `[12/500]` or `45%` (tqdm bars work as they are). The Jobs spotter then shows how far along it is
and the time left, with no spotter file to write. Write a full spotter only when the user wants more, such as charts
or alerts on a metric.
