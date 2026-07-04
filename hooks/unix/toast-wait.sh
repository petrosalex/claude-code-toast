#!/usr/bin/env bash
# Notification hook: Claude is waiting for your input (macOS & Linux).
# macOS: terminal-notifier when available (grouped per session, click activates your
#        terminal app), otherwise a plain osascript notification. Notification Center
#        has no looping sounds, so this plays a one-shot sound instead.
# Linux: notify-send with urgency=critical (stays on screen in most desktops); the
#        notification id is stored so toast-clear.sh can close it when you reply.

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

MSG=$(json_get message); [ -n "$MSG" ] || MSG="Claude is waiting for your input"
CWD=$(json_get cwd)
SID=$(json_get session_id | tr -cd 'A-Za-z0-9._-'); [ -n "$SID" ] || SID="manual"
PROJ=""; [ -n "$CWD" ] && PROJ=$(basename "$CWD")
TITLE="Claude needs you"; [ -n "$PROJ" ] && TITLE="Claude [$PROJ] needs you"

case "$(uname -s)" in
Darwin)
    if command -v terminal-notifier >/dev/null 2>&1; then
        ACTIVATE=""
        case "${TERM_PROGRAM:-}" in
            Apple_Terminal) ACTIVATE="com.apple.Terminal" ;;
            iTerm.app)      ACTIVATE="com.googlecode.iterm2" ;;
        esac
        terminal-notifier -title "$TITLE" -message "$MSG" -sound Sosumi \
            -group "claude-toast-cw-$SID" ${ACTIVATE:+-activate "$ACTIVATE"} >/dev/null 2>&1 || true
    else
        osascript - "$TITLE" "$MSG" >/dev/null 2>&1 <<'OSA' || true
on run argv
    display notification (item 2 of argv) with title (item 1 of argv) sound name "Sosumi"
end run
OSA
    fi
    ;;
Linux)
    RUN="${XDG_RUNTIME_DIR:-/tmp}"
    ID=$(notify-send --print-id --urgency=critical --app-name="Claude Code" "$TITLE" "$MSG" 2>/dev/null) || ID=""
    if [ -n "$ID" ]; then
        case "$ID" in *[!0-9]*) : ;; *) printf '%s' "$ID" > "$RUN/claude-toast-cw-$SID" 2>/dev/null || true ;; esac
    else
        # Older notify-send without --print-id: show the notification, skip id tracking.
        notify-send --urgency=critical --app-name="Claude Code" "$TITLE" "$MSG" >/dev/null 2>&1 || true
    fi
    if command -v paplay >/dev/null 2>&1 && [ -f /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga ]; then
        paplay /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga >/dev/null 2>&1 &
    fi
    ;;
esac
exit 0
