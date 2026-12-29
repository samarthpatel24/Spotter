# Contributing

Thanks for looking. Spotter is small on purpose: plain files, few moving parts, no dependencies.

## How it fits together

Spotter is a Swift package that builds with Apple's Command Line Tools alone (Xcode is optional).

| Path | What |
|---|---|
| `Sources/SpotterCore` | Everything that isn't UI: the JSON type, spotter files and checking, sources, `=` expressions (JavaScriptCore), alerts, jobs, agent hooks, ports, updates. No AppKit or SwiftUI |
| `Sources/SpotterApp` | The menu bar app: the engine, bar items, popovers, quick switcher, the Spotter window (New spotter, each spotter's form and file, Settings) |
| `Sources/spotter` | The `spotter` command: `run`, `jobs`, `stop`, `task`, `check`, `setup`, `hook`, `mcp` |
| `Tests/SpotterAppTests` | The app's engine end to end: a spotter file and its data go in, bar items and alerts come out |
| `Tests/SpotterCoreTests` | Swift Testing tests; `Fixtures/` holds the templates (the app's `Templates.swift` and the site's templates page are checked against them) |
| `tools/build-app.sh` | Wraps the app into `Spotter.app` (ad-hoc signed) and installs it in `~/Applications` |
| `tools/capture-looks.sh` | Draws the popover pictures on the site, in the docs and in the README (`site/media/looks`) with the app's own views. Run it after changing how a popover, a block or a look is drawn |
| `claude-plugin/` | The Claude Code plugin; `.claude-plugin/marketplace.json` lets `/plugin` install it from this repo |
| `site/` | The website. `tools/build-site.mjs` builds its docs and changelog pages from the markdown |

The design notes and the reasons behind them are in [docs/native.md](docs/native.md).

## Run it

```
swift build && swift test
tools/build-app.sh            # release build, installed as ~/Applications/Spotter.app
tools/build-app.sh debug      # faster to build
```

App switches, all optional:

| Variable | Does |
|---|---|
| `SPOTTER_DIR` | Use another spotters folder (its parent holds `jobs/` and `agents/`), so your own spotters stay untouched |
| `SPOTTER_SHOTS=<folder>` | Save each bar item as `<id>.png` and each popover as `pop-<id>.png`: checks without Screen Recording permission |
| `SPOTTER_OPEN=<id>` | Open that spotter's popover at launch (`switcher` for the quick switcher, `window:<id>` for its page in the window) |

## Logs

Spotter writes a few lines to the Mac's log (sources failing and recovering, files that won't load, approvals, alerts):
`log stream --predicate 'subsystem == "dev.spotter.Spotter"'`, or Console.app.

## Checks

Run before every commit:

```
swift test                    # the core
node tools/check-pages.mjs    # site scripts and ?v= stamps, the plugin's manifests and skill front matter
node tools/build-site.mjs     # after editing docs, the changelog, or site CSS/JS
claude plugin validate .      # the plugin and marketplace, if you touched them
```

## Releasing

Changes go under `## Unreleased` at the top of `CHANGELOG.md` (start that section again after a release).
`tools/release.sh 0.2.0` sets the version, dates the changelog, runs the checks, zips the app, commits and tags; it
prints the push, GitHub release and Homebrew tap steps for you to run.

## Code rules

- It must build with the Command Line Tools only: no `@State` (use `@ViewState` for a view's own small state, `@Observable` models for the rest) and no `#Preview` in the app target. See [docs/native.md](docs/native.md).
- The agent guide (`Sources/SpotterCore/Guide.swift`) is how agents learn the file format: change it with the format,
  then `swift run spotter guide --skill > claude-plugin/skills/spotter/SKILL.md` (a test checks they match).
- Anything a spotter file names is untrusted: commands, files outside Spotter's folder and secrets sent to a host all wait for the user's OK.
- Online pages, in clips and `page` blocks, load with scripts off; keep it that way.
- Commit messages say what changed and why, in plain words.
