# Security

Spotter runs on your Mac and talks to nothing except the sources you add. Please report a security problem privately through GitHub's **Report a vulnerability** (Security tab) rather than in a public issue.

## What to know

- **Local server.** The Mac app serves its pages from a private `spotter://` scheme inside the app. The browser prototype (`web/serve.py`) binds to `127.0.0.1` only, and its file API answers only the Spotter page: the Host and Origin headers are checked, which blocks other sites and DNS rebinding.
- **Sources.** Spotter fetches the URLs in your spotter files on the interval you set, through its own proxy, so pages need no CORS. Treat a spotter file like a script: it decides which URLs your Mac fetches.
- **Expressions.** Values that start with `=` are JavaScript, run by the engine. Only use spotter files you trust.
- **Clipped pages.** Local pages are mirrored live. Online pages are served with their scripts switched off (a CSP sandbox: no scripts, forms or plugins), so they can't call Spotter's API.
- **WhatsApp.** Off until you open it. It runs WhatsApp Web in its own window with WebKit's storage. Spotter reads the unread count and notification previews, and never sends or marks anything read. macOS asks once to keep WhatsApp's encryption keys in your keychain.
- **Claude Code.** The plugin's hook appends events to `~/.config/spotter/claude/events.jsonl` and, for a permission request, waits for an answer file Spotter writes when you press Allow or Deny. It never edits your Claude Code settings.
