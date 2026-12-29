# Security

Spotter runs on your Mac and talks to nothing except the sources you add, plus one daily version check. Please report a security problem privately through GitHub's **Report a vulnerability** (Security tab) rather than in a public issue.

## What to know

- **Treat a spotter file like a script.** It decides which URLs your Mac fetches. Anything more waits for your OK in the app: running a command, reading a file outside Spotter's folder, and sending a secret from `secrets.json` to a host. Spotter remembers the exact command and the contents of the files it names, so an edited script asks again. Approvals live in the app's own preferences, which spotter files and agents can't change.
- **Secrets** go only over https, only to a host you allowed, and never follow a redirect to another site.
- **Expressions.** Values that start with `=` run in a frozen JavaScriptCore context with no page, network or files, and stop after 100 ms.
- **Pages and clips.** Pages on this Mac (localhost) are shown live. Online pages, in a `page` block or a clip, load with their scripts switched off, keep no cookies or storage, and open a link you click in your browser.
- **Coding agents.** `spotter hook AGENT` (or the Claude Code plugin, which runs the same hook) keeps each session's status in `~/.config/spotter/agents/`, readable only by you: never prompts, replies, tool output or file contents; a command's first 160 characters, with obvious tokens hidden. Allow and Deny only appear for a request a hook is really waiting on. `spotter setup` shows the change to your agent's config and asks first.
- **Ports.** The Ports template reads listening ports from the kernel. Its Stop button asks first, and only stops a process of yours that still listens on that port.
- **Logs.** Spotter writes a few lines to the Mac's own log (a source failing, a file that won't load, approvals, alerts), with the ids, addresses and messages from your files, never a secret. They stay on your Mac.
- **Updates.** Once a day Spotter asks GitHub's public API for the latest release: a plain request with no cookies and nothing about you. Turn it off in Settings → General.
