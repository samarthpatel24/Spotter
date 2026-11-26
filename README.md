<p align="center"><img src="docs/media/readme-hero.gif" width="100%" alt="A wall of quiet menu bar items flies up into a Mac menu bar. The API item climbs past its limit, hops, turns amber and says Slow; its popover opens, changes its chart and rows, and shows four looks."></p>

# Spotter

**Quiet until it matters.** Spotter pins anything you watch to the Mac menu bar: a build, a server, a status page, a training run, your coding agents. It stays quiet until something crosses a line you set, then the item hops, tints and says one word.

Each item is a **spotter**, one small JSON file. Edit it in the app, in any editor, or ask your coding agent to. The bar updates within a second.

> **Status:** early (0.1). macOS 26 or later. Website: [spotter.sammatrix.in](https://spotter.sammatrix.in)

## Install

Build it yourself. You need Apple's free Command Line Tools (`xcode-select --install`), not Xcode and not a paid account:

```
git clone https://github.com/samarthpatel24/Spotter.git && cd Spotter && app/build.sh && open app/build/Spotter.app
```

Homebrew (`brew install samarthpatel24/tap/spotter`) is coming when the repository goes public.

## A spotter is one file

<p align="center"><img src="docs/media/readme-anatomy.png" width="100%" alt="An example spotter file with its five parts coloured: name, sources, bar, blocks and alerts, each explained beside it."></p>

Spotters live in `~/.config/spotter/spotters/`, one file each. The full format, block types and alert rules are in [docs/spotter-files.md](docs/spotter-files.md).

## Nine looks

<p align="center"><img src="docs/media/readme-looks.png" width="100%" alt="The same CI popover in nine looks: System, Pit wall, Paper, Night, Papaya, Racing green, Graphite, Dune and Signal."></p>

One line in the file picks a look: `"look": { "theme": "papaya" }`. The menu bar itself is never restyled.

## Coding agents

Spotter keeps each session's status and what it's waiting on, never your prompts.

**Today:** Claude Code, through its plugin. In Claude Code run `/plugin marketplace add samarthpatel24/Spotter`, then `/plugin install spotter@spotter`.

**With the native app (in progress):** one hook per agent.

| Agent | Hook | From the menu bar |
| --- | --- | --- |
| Claude Code | `spotter hook claude-code` | Allow and Deny |
| Codex | `spotter hook codex` | Allow and Deny |
| Gemini CLI | `spotter hook gemini-cli` | Status |
| Cursor | `spotter hook cursor` | Status |
| Copilot CLI | `spotter hook copilot-cli preToolUse` | Status |

Setup for each agent is in [docs/spotter-files.md](docs/spotter-files.md#coding-agents-native-app).

## More

- [Website](https://spotter.sammatrix.in)
- [Docs](docs/spotter-files.md): the file format, background jobs, agent hooks
- [Changelog](CHANGELOG.md)
- [Contributing](CONTRIBUTING.md): the prototype, the checks, how the app is put together
- [Security](SECURITY.md)

**Privacy:** Spotter reads only the sources you add and keeps your files on your Mac.

## License

[MIT](LICENSE)
