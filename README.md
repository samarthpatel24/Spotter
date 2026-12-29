<p align="center"><img src="docs/media/readme-hero.gif" width="100%" alt="A wall of quiet menu bar items flies up into a Mac menu bar. The API item climbs past its limit, hops, turns amber and says Slow; its popover opens, changes its chart and rows, and shows four looks."></p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%2B-000?logo=apple&logoColor=white" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-native-0A84FF?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/dependencies-none-28C840" alt="No dependencies">
  <img src="https://img.shields.io/badge/status-early%20(0.1)-FF9F0A" alt="Status: early, 0.1">
  <img src="https://img.shields.io/badge/license-MIT-555" alt="MIT licence">
</p>

<p align="center"><b>Quiet until it matters.</b> Tell your coding agent what to watch, and Spotter puts it in your Mac menu bar: a training run, a build, a server, a status page. When something crosses a line you set, the item hops, changes colour and says one word.</p>

<p align="center">Each item is a <b>spotter</b>: one small JSON file that you or your agent can write. Save it and the bar updates within a second.</p>

<p align="center"><a href="https://spotter.sammatrix.in">Website</a> · <a href="docs/spotter-files.md">Docs</a> · <a href="CHANGELOG.md">Changelog</a></p>

## Ask for one

In Claude Code, with the plugin installed:

*"Watch my training run in the menu bar. Show progress and the best score, and tell me if it stalls."*

Claude looks at your data, writes the file and checks it. If the file runs a command, Spotter asks you before running it.

To install the plugin, run these two in Claude Code:

```
/plugin marketplace add samarthpatel24/Spotter
```

```
/plugin install spotter@spotter
```

Using another agent? See [Coding agents](#coding-agents).

## Install

With Homebrew. It builds Spotter on your Mac with Apple's free Command Line Tools (`xcode-select --install`); no Xcode and no paid account. Needs macOS 26. It builds on your Mac because the app isn't notarized by Apple yet.

```
brew install samarthpatel24/spotter/spotter && ln -sf "$(brew --prefix)/opt/spotter/Spotter.app" ~/Applications/Spotter.app && open ~/Applications/Spotter.app
```

Or from the source:

```
git clone https://github.com/samarthpatel24/Spotter.git && cd Spotter && tools/build-app.sh && open ~/Applications/Spotter.app
```

Both give you the app and the `spotter` command (`run`, `jobs`, `task`, `setup`, `mcp`). Add a spotter from **New Spotter** in the app, from the [templates](https://spotter.sammatrix.in/templates), or ask your coding agent. Spotter checks GitHub once a day for a new version and says so in its menu (Settings → General to turn it off).

## A spotter is one file

<p align="center"><img src="docs/media/readme-anatomy.png" width="100%" alt="An example spotter file with its five parts coloured: name, sources, bar, blocks and alerts, each explained beside it."></p>

Spotters live in `~/.config/spotter/spotters/`, one file each. The full format, block types and alert rules are in [docs/spotter-files.md](docs/spotter-files.md).

## Nine looks

<p align="center"><img src="docs/media/readme-looks.png" width="100%" alt="The same CI popover in nine looks: System, Pit wall, Paper, Night, Papaya, Racing green, Graphite, Dune and Signal."></p>

One line in the file picks a look: `"look": { "theme": "papaya" }`. The menu bar itself is never restyled.

## Coding agents

Spotter keeps each session's status and what it's waiting on, never your prompts.

One hook per agent. `spotter setup claude-code` (or `codex`, `gemini-cli`, `cursor`, `copilot-cli`) adds it for you; it shows the change and asks first.

| Agent | Hook | From the menu bar |
| --- | --- | --- |
| Claude Code | `spotter hook claude-code` | Allow and Deny |
| Codex | `spotter hook codex` | Allow and Deny |
| Gemini CLI | `spotter hook gemini-cli` | Status |
| Cursor | `spotter hook cursor` | Status |
| Copilot CLI | `spotter hook copilot-cli preToolUse` | Status |

Setup for each agent is in [docs/spotter-files.md](docs/spotter-files.md#coding-agents).

**The Claude Code plugin** (two commands, under [Ask for one](#ask-for-one)): its skill lets Claude write and check spotter files for you, report long tasks with `spotter task`, and start dev servers with `spotter run`. Its hooks show Claude Code sessions in Spotter, the same as `spotter setup claude-code` (use one or the other). Other agents: `spotter guide` prints the same guide (add *"Before writing or changing a spotter file, run `spotter guide` and follow it."* to `AGENTS.md` or `GEMINI.md`), and `spotter mcp` offers it as a `guide` tool. See [Agents writing spotters](docs/spotter-files.md#agents-writing-spotters).

## Uninstall

1. Quit Spotter from its menu. Jobs you started keep running: list them with `spotter jobs` and stop each with `spotter stop ID`.
2. Take out each agent hook you added: `spotter setup claude-code remove` (or `codex`, `gemini-cli`, `cursor`, `copilot-cli`).
3. Remove the app. Homebrew: `brew uninstall spotter && rm ~/Applications/Spotter.app`. From the source: `rm -rf ~/Applications/Spotter.app ~/.local/bin/spotter`.
4. To remove your spotters and settings too: `rm -rf ~/.config/spotter && defaults delete dev.spotter.Spotter`.

## More

- [Website](https://spotter.sammatrix.in)
- [Docs](docs/spotter-files.md): the file format, background jobs, agent hooks
- [Changelog](CHANGELOG.md)
- [Contributing](CONTRIBUTING.md): how the app is put together, and the checks
- [Security](SECURITY.md)

**Privacy:** Spotter reads only the sources you add and keeps your files on your Mac. The one call of its own is the daily version check, which sends nothing about you.

## License

[MIT](LICENSE)
