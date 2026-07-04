#!/usr/bin/env bash
# UserPromptSubmit hook: the user replied -- remove this session's notifications.
# IMPORTANT: no stdout here -- for UserPromptSubmit, stdout is injected into model context.

INPUT=$(cat)

json_get() {
    if command -v jq >/dev/null 2>&1; then
        printf '%s' "$INPUT" | jq -r --arg k "$1" '.[$k] // empty' 2>/dev/null
    elif python3 -c 'pass' >/dev/null 2>&1; then
        printf '%s' "$INPUT" | python3 -c 'import sys,json
try:
    d = json.load(sys.stdin)
except Exception:
    d = {}
v = d.get(sys.argv[1], "")
sys.stdout.write(v if isinstance(v, str) else "")' "$1" 2>/dev/null
    else
        printf '%s' "$INPUT" | sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
    fi
}

SID=$(json_get session_id | tr -cd 'A-Za-z0-9._-'); [ -n "$SID" ] || SID="manual"

case "$(uname -s)" in
Darwin)
    if command -v terminal-notifier >/dev/null 2>&1; then
        terminal-notifier -remove "claude-toast-cw-$SID" >/dev/null 2>&1 || true
        terminal-notifier -remove "claude-toast-done-$SID" >/dev/null 2>&1 || true
    fi
    ;;
Linux)
    RUN="${XDG_RUNTIME_DIR:-/tmp}"
    for kind in cw done; do
        F="$RUN/claude-toast-$kind-$SID"
        ID=$(cat "$F" 2>/dev/null) || ID=""
        case "$ID" in *[!0-9]*|"") ID="" ;; esac
        if [ -n "$ID" ] && command -v gdbus >/dev/null 2>&1; then
            gdbus call --session --dest org.freedesktop.Notifications \
                --object-path /org/freedesktop/Notifications \
                --method org.freedesktop.Notifications.CloseNotification "$ID" >/dev/null 2>&1 || true
        fi
        rm -f "$F" 2>/dev/null || true
    done
    ;;
esac
exit 0
