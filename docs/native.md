# The native app (in progress)

Spotter is moving from a Swift shell around a hidden web page (`app/` + `web/demo.html`) to a fully native SwiftUI app for macOS 26 and later. Both live in this repo until the native one does everything the current one does; then `app/` and `web/` go.

```
swift build          # builds with the Command Line Tools alone; Xcode is optional
swift test           # Swift Testing
tools/build-app.sh   # builds Spotter.app and installs it in ~/Applications (open ~/Applications/Spotter.app)
```

To try it on other files, start it with `SPOTTER_DIR=/some/spotters .build/Spotter.app/Contents/MacOS/Spotter`. Until cut-over
its bundle id is `dev.spotter.native`, so it never shares preferences or menu bar places with today’s app.

## Layout

| Path | What |
| --- | --- |
| `Package.swift` | The package. Tools version 6.0 on purpose (see below) |
| `Sources/SpotterCore` | Everything that isn't UI: the JSON type, values and expressions, spotter files and checking, alerts. No AppKit or SwiftUI |
| `Sources/SpotterApp` | The menu bar app: the engine that ties store, sources and alerts together, the bar items, popovers and switcher |
| `Sources/spotter` | The `spotter` command line |
| `tools/build-app.sh` | Wraps the app into `Spotter.app` (ad-hoc signed) |
| `Tests/SpotterCoreTests` | Tests, with `Fixtures/` written by the current engine so both read files the same way |

## Rules

- **Users must be able to build with the Command Line Tools only** (that is how the Homebrew formula installs Spotter):
  - Use `@Local` (Spotter's own wrapper) instead of `@State`. SwiftUI's `@State` is a macro whose plugin ships only with Xcode. `@Environment`, `@Binding`, `@FocusState`, `@AppStorage`, `@Namespace`, `@Observable` and `@Bindable` all work without Xcode.
  - Keep `#Preview` code out of the app target (previews need Xcode too).
- **Tools version 6.0, platform `.macOS("26.0")`.** With 6.2 the Command Line Tools' build passes a broken plugin-server path, so Swift Testing's macros fail to load. 6.0 builds and tests cleanly and still targets macOS 26. The Swift 6.4 Command Line Tools also stopped passing Swift Testing's macro plugin (`plugins/testing`), so `Package.swift` adds `-plugin-path` for the test target only.
- **Files stay compatible.** The same JSON format and `settings.json`; keys keep their order and unknown fields survive a save (`JSON` is ordered for this reason). `=` expressions run in JavaScriptCore with no page, network or files.
- **Look and motion** follow [interface-rules.md](interface-rules.md).

## Look decisions (2026-11-27)

- **App theme: native only.** The switcher, window and popover frame use Liquid Glass and follow light and dark; each spotter
  keeps its own accent. `theme` in settings.json is still read and ignored.
- **Popover looks:** the System look is glass; the other eight looks paint the whole popover (ground, type, colours), as today.
- **Icons: SF Symbols.** The 56 icon names in files map to SF Symbols (`Sources/SpotterApp/Icons.swift`).

## Phases

| Phase | What | Done when |
| --- | --- | --- |
| N1 Core (done) | Files, folder watching, sources (http, `file://` files and folders, approved commands), values and expressions, state, alerts, settings, agent sessions | Tested against real spotter files |
| N2 Shell (done) | Menu bar items, glass popovers, quick switcher, hotkeys, notifications, right-click menus, open at login, approval prompts | Your spotters live in the bar |
| N3 Agents (done but OpenCode) | `spotter run` for background jobs, `spotter hook <agent>` for coding agents, and `spotter mcp` (read-only first; see [Agents](#agents-background-jobs-and-the-mcp)) | An agent can start a job, a session or a spotter and you see it in the bar |
| N4 Blocks (done) | All 12 block types (Swift Charts; web views only where a web page is the content) | Every template works |
| N5 Window (built, being checked) | One window with a sidebar: New spotter (from a URL, or described to Apple's on-device model), each spotter's form and File tab beside its live popover, Settings panes | Everything the current app does |
| N6 Polish | Motion, symbol effects, accessibility, the bar call | Feels like Apple made it |
| N7 Cut-over | Remove `app/` and `web/`, Homebrew formula; the bundle id becomes `dev.spotter.Spotter` (the preview's preferences come along once, `Preferences.bring`) | One native app |

## Agents, background jobs and the MCP

One rule: **nothing is special-cased for one agent or one use.** Agents and tools write small JSON files into a folder; a
spotter reads the folder with a `file://` source; alerts and blocks work on that data like any other.

```
~/.config/spotter/
  jobs/<id>.json        one per background job (spotter run)
  agents/<id>.json      one per agent session (spotter hook <agent>)
```

**Background jobs.** Coding agents start dev servers, builds, test watchers and long scripts in the background, then lose
track of them. `spotter run [--name "dev server"] [--url http://localhost:3000] -- npm run dev` starts the command
detached (it outlives the agent's shell), keeps its log in `jobs/<id>.log` (capped at 1 MB), and writes `jobs/<id>.json`:
name, command, folder, pid, started, status (`running`, `done`, `failed`), exit code, the last log lines, url. Agents only
add a prefix; there is nothing to poll. A Jobs template shows them all, with alerts on `failed`. `spotter stop <id>`
ends one.

**Coding agents.** Claude Code, Codex, Gemini CLI, Cursor, Copilot CLI and OpenCode all have hooks with the same
life cycle (session start, prompt, before and after a tool, permission, stop). `spotter hook <agent>` is the one hook for
all of them: a table that ships with the app (data, not code) maps each agent's event names and fields onto one shape,
and its Allow and Deny reply. A new agent is a table entry. Built (`Sources/SpotterCore/Agents.swift`): Claude Code,
Codex, Gemini CLI, Cursor, Copilot CLI. OpenCode next: its hooks are JS plugins, so it needs a small plugin that pipes
each event to `spotter hook opencode`.
- **Reduced at ingestion:** the hook updates its session's file instead of appending to a shared log, so a busy session
  can't push a quiet one out, and files older than a day are removed on each run, even while Spotter is closed.
- **Redacted at ingestion:** no prompts, tool output or file contents; a tool's name, a short action ("Editing
  list.ts"), and for a permission request the first 160 characters of the command, with obvious tokens (`Bearer …`,
  `token=…`, `sk-…`) shown as `•••`.
- **Approvals:** only where the agent's hook can wait for an answer. Spotter reports Allow or Deny as done only after the
  hook claims the answer (both sides claim it with a rename). A request the hook stopped waiting on shows "answer in the
  terminal". No "always allow". The hook waits only while the app runs (it holds a lock on `agents/.app.lock`), so
  with Spotter closed the agent asks at once.

**The MCP server** (`spotter mcp`, stdio; built, read-only: `list`, `get`, `check`, `state`; add it with `claude mcp add spotter -- spotter mcp`). The app keeps `state.json` (each spotter's status word, tone and last update; private to you) for `state`, which also lists jobs and agent sessions by status only.
- **Only after the Jobs and Agents views work in the native menu bar**, checked end to end: a job finishing, a lost
  supervisor, an agent request that times out.
- **Read-only first:** `list`, `get`, `check`, `state`. It opens the folder with `SpotterStore(readOnly: true)` and
  never polls: `state` reads the running app's snapshot, so sources aren't fetched twice.
- **Small by default:** `state` returns status, timestamps and exit codes only. Command and search snippets, job
  arguments, log tails and source values stay out unless you turn sharing on in the app's settings (never a field in a
  spotter file, which an agent could write).
- **Writes later, after:** checks for block types, source references and polling bounds; saves that name the revision
  they edited (already in `SpotterStore.save`); showing the diff and any new network destination or command before it
  applies. Agent-written files start with field paths and bounded transforms; `=` JavaScript needs your trust.
- **Never over MCP:** agent approvals, raw prompts.

**The legacy Claude path** (`claude-plugin/`, read by the current app) appends a reduced copy of each event to
`claude/events.jsonl` (no prompts, replies, tool output or file contents; private to you; cut to 800 lines past 2 MB).
It goes at cut-over; the plugin then calls `spotter hook claude-code` instead.
Today's app runs a spotter file's `=` expressions inside its own page, so they can reach the page's API (read and save
spotter files, fetch through its proxy). Allow is therefore confirmed in a native dialog the page can't answer. The
native app runs expressions in a frozen JavaScriptCore context with no page, network or files; until cut-over, use
spotter files you trust with today's app.

**Local sources are gated.** A `command`, or a `file://` outside `~/.config/spotter`, runs only after you approve it in
the app (approvals live in the app's preferences, which no spotter file or MCP call can reach; an agent with a shell could, as it could edit any of your files). Commands run
without a shell, with a minimal environment, 20 s and 1 MB limits; editing an approved script asks again.

## Lessons taken from SwiftBar

[SwiftBar](https://github.com/swiftbar/SwiftBar) does many of the same menu bar jobs. What we copy:

- One `NSStatusItem` per spotter with `autosaveName` set to the spotter's id, so its place in the bar survives launches. Keep the same item when its file changes.
- Status item actions on mouse-up (`sendAction(on: [.leftMouseUp, .rightMouseUp])`); mouse-down swallows clicks.
- Per-source runs: cancel before starting, rearm only after a run ends, a generation counter so a stale run can't rearm.
- Folder watching with `DispatchSource` (`O_EVTONLY`) and a 0.5 s debounce, then diff so unchanged spotters keep their identity.
- Stop polling on sleep, restart on wake, and don't count sleep as staleness.
- Patch popover content in place instead of rebuilding it.

What we avoid: a timer per item (one shared scheduler instead), retrying only on wake (back off failing sources instead), and deleting `NSStatusItem` UserDefaults keys.
