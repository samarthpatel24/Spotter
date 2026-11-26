#!/bin/sh
# Spotter plugin hook for Claude Code (installed with /plugin, never written into your settings). Appends each event to events.jsonl. For a PermissionRequest it waits up to the seconds
# in ./wait (default 20) for Allow or Deny from the Spotter menu bar, then exits so Claude Code asks as usual.
D="$HOME/.config/spotter/claude"
mkdir -p "$D/answers"
: > "$D/seen"   # tells Spotter the plugin is installed
IN=$(tr '\n' ' ')
RID="$(date +%s)-$$"
printf '{"ts":%s,"rid":"%s","e":%s}\n' "$(date +%s)" "$RID" "$IN" >> "$D/events.jsonl"
case "$IN" in *'"hook_event_name":"PermissionRequest"'*|*'"hook_event_name": "PermissionRequest"'*) ;; *) exit 0 ;; esac
W=$(cat "$D/wait" 2>/dev/null || echo 20)
i=0
while [ "$i" -lt $((W * 2)) ]; do
  if [ -f "$D/answers/$RID" ]; then
    A=$(cat "$D/answers/$RID"); rm -f "$D/answers/$RID"
    if [ "$A" = allow ]; then printf '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}\n'
    else printf '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"Denied from the Spotter menu bar"}}}\n'; fi
    exit 0
  fi
  sleep 0.5; i=$((i + 1))
done
exit 0
