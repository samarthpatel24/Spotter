#!/bin/sh
# Spotter plugin hook for Claude Code (installed with /plugin, never written into your settings). Appends a reduced copy of
# each event to events.jsonl: never your prompts, Claude's replies, tool output or file contents; a command's first 160
# characters. Private to you (umask 077), and cut to its newest 800 lines once it passes 2 MB.
# For a PermissionRequest it waits up to the seconds in ./wait (default 20) for Allow or Deny from the Spotter menu bar,
# then exits so Claude Code asks as usual.
umask 077
D="$HOME/.config/spotter/claude"
L="$D/events.jsonl"
mkdir -p "$D/answers"
: > "$D/seen"   # tells Spotter the plugin is installed
# what the menu bar shows, and nothing else
R='{session_id,cwd,hook_event_name,model,tool_name,notification_type,message,tool_input}
 | .tool_input |= (objects | {command,file_path,pattern,description,url,query,todos}
   | .command |= (if type == "string" then .[0:160] else . end)
   | .todos |= (if type == "array" then map({content,activeForm,status}) else . end)
   | with_entries(select(.value != null)))
 | with_entries(select(.value != null))'
# once: logs written by earlier versions held whole events; keep their newest 800 lines, reduced the same way
if mkdir "$D/.reduced" 2>/dev/null; then
  chmod 700 "$D" "$D/answers"
  [ -f "$L" ] && tail -n 800 "$L" | /usr/bin/jq -cR "fromjson? | .e |= ($R)" > "$L.tmp" && mv -f "$L.tmp" "$L"
fi
IN=$(cat)
RID="$(date +%s)-$$"
printf '%s' "$IN" | /usr/bin/jq -c --argjson ts "$(date +%s)" --arg rid "$RID" "{ts: \$ts, rid: \$rid, e: ($R)}" >> "$L" 2>/dev/null
# ponytail: an event appended between tail and mv is lost; fine for a status view
[ "$(wc -c < "$L")" -gt 2000000 ] && tail -n 800 "$L" > "$L.tmp" && mv -f "$L.tmp" "$L"
case "$IN" in *'"hook_event_name":"PermissionRequest"'*|*'"hook_event_name": "PermissionRequest"'*) ;; *) exit 0 ;; esac
W=$(cat "$D/wait" 2>/dev/null || echo 20)
i=0
while [ "$i" -lt $((W * 2)) ]; do
  # claim the answer with a rename: Spotter takes it back the same way once it stops waiting, so only one side wins
  if mv "$D/answers/$RID" "$D/answers/$RID.taken" 2>/dev/null; then
    A=$(cat "$D/answers/$RID.taken"); rm -f "$D/answers/$RID.taken"
    if [ "$A" = allow ]; then printf '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}\n'
    else printf '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"Denied from the Spotter menu bar"}}}\n'; fi
    exit 0
  fi
  sleep 0.5; i=$((i + 1))
done
exit 0
