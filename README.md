<p align="center"><img src="docs/media/readme-hero.gif" width="100%" alt="A wall of quiet menu bar items flies up into a Mac menu bar. The API item climbs past its limit, hops, turns amber and says Slow; its popover opens, changes its chart and rows, and shows four looks."></p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%2B-000?logo=apple&logoColor=white" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-native-0A84FF?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/dependencies-none-28C840" alt="No dependencies">
  <img src="https://img.shields.io/badge/status-early%20(0.1)-FF9F0A" alt="Status: early, 0.1">
  <img src="https://img.shields.io/badge/license-MIT-555" alt="MIT licence">
</p>

<p align="center"><b>Quiet until it matters.</b> Spotter pins anything you watch to the Mac menu bar: a build, a server, a status page, a training run, your coding agents. It stays quiet until something crosses a line you set, then the item hops, tints and says one word.</p>

<p align="center">Each item is a <b>spotter</b>, one small JSON file. Edit it in the app, in any editor, or ask your coding agent to. The bar updates within a second.</p>

<p align="center"><a href="https://spotter.sammatrix.in">Website</a> · <a href="docs/spotter-files.md">Docs</a> · <a href="CHANGELOG.md">Changelog</a></p>

## Install

Build it yourself. You need Apple's free Command Line Tools (`xcode-select --install`), not Xcode and not a paid account. Homebrew is coming.

There are two apps for now. They read the same files, so you can switch at any time; run one at a time.

**The native app (preview):** all five coding agents, the `spotter` command (`run`, `setup`, `mcp`), secrets for APIs. No editor yet: add spotters from the [templates](https://spotter.sammatrix.in/templates) or ask your coding agent.

```
git clone https://github.com/samarthpatel24/Spotter.git && cd Spotter && tools/build-app.sh && open ~/Applications/Spotter.app
```

**Today's app:** the editor, New spotter and WhatsApp. Claude Code only, through its plugin.

```
git clone https://github.com/samarthpatel24/Spotter.git && cd Spotter && app/build.sh && open app/build/Spotter.app
```

## A spotter is one file

<p align="center"><img src="docs/media/readme-anatomy.png" width="100%" alt="An example spotter file with its five parts coloured: name, sources, bar, blocks and alerts, each explained beside it."></p>

Spotters live in `~/.config/spotter/spotters/`, one file each. The full format, block types and alert rules are in [docs/spotter-files.md](docs/spotter-files.md).

## Nine looks

<p align="center"><img src="docs/media/readme-looks.png" width="100%" alt="The same CI popover in nine looks: System, Pit wall, Paper, Night, Papaya, Racing green, Graphite, Dune and Signal."></p>

One line in the file picks a look: `"look": { "theme": "papaya" }`. The menu bar itself is never restyled.

## Coding agents

Spotter keeps each session's status and what it's waiting on, never your prompts.

**Native app:** one hook per agent. `spotter setup claude-code` (or `codex`, `gemini-cli`, `cursor`, `copilot-cli`) adds it for you; it shows the change and asks first.

| Agent | Hook | From the menu bar |
| --- | --- | --- |
| Claude Code | `spotter hook claude-code` | Allow and Deny |
| Codex | `spotter hook codex` | Allow and Deny |
| Gemini CLI | `spotter hook gemini-cli` | Status |
| Cursor | `spotter hook cursor` | Status |
| Copilot CLI | `spotter hook copilot-cli preToolUse` | Status |

Setup for each agent is in [docs/spotter-files.md](docs/spotter-files.md#coding-agents-native-app).

**The Claude Code plugin:** run `/plugin marketplace add samarthpatel24/Spotter`, then `/plugin install spotter@spotter`. Its skill lets Claude write and check spotter files for you ("watch my API's latency in the menu bar"), report long tasks with `spotter task`, and start dev servers with `spotter run`. Its hooks show Claude Code sessions in today's app. Other agents: paste the snippet from [Tasks](docs/spotter-files.md#tasks-native-app) into `AGENTS.md`.

## More

- [Website](https://spotter.sammatrix.in)
- [Docs](docs/spotter-files.md): the file format, background jobs, agent hooks
- [Changelog](CHANGELOG.md)
- [Contributing](CONTRIBUTING.md): the prototype, the checks, how the app is put together
- [Security](SECURITY.md)

**Privacy:** Spotter reads only the sources you add and keeps your files on your Mac.

## License

[MIT](LICENSE)
