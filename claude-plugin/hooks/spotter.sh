#!/bin/sh
# Spotter plugin hook for Claude Code (installed with /plugin, never written into your settings): hands each event to
# `spotter hook claude-code`, the same hook `spotter setup claude-code` adds. What it keeps, and what it never keeps
# (prompts, replies, tool output, file contents), is in docs/spotter-files.md under Coding agents.
# Does nothing without the spotter command, or when your settings already run that hook (so events never count twice).
grep -q 'hook claude-code' "$HOME/.claude/settings.json" 2>/dev/null && exit 0
S=$(command -v spotter 2>/dev/null || echo "$HOME/.local/bin/spotter")
[ -x "$S" ] || exit 0
exec "$S" hook claude-code
