#!/usr/bin/env bash
# Stop hook: Claude finished responding (macOS & Linux).
# A regular notification with a one-shot sound. A newer response from the same
# session replaces the previous one (terminal-notifier -group / notify-send -r).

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

CWD=$(json_get cwd)
SID=$(json_get session_id | tr -cd 'A-Za-z0-9._-'); [ -n "$SID" ] || SID="manual"
PROJ=""; [ -n "$CWD" ] && PROJ=$(basename "$CWD")
TITLE="Claude"; [ -n "$PROJ" ] && TITLE="Claude [$PROJ]"

case "$(uname -s)" in
Darwin)
    if command -v terminal-notifier >/dev/null 2>&1; then
        ACTIVATE=""
        case "${TERM_PROGRAM:-}" in
            Apple_Terminal) ACTIVATE="com.apple.Terminal" ;;
            iTerm.app)      ACTIVATE="com.googlecode.iterm2" ;;
        esac
        terminal-notifier -title "$TITLE" -message "Response ready" -sound Glass \
            -group "claude-toast-done-$SID" ${ACTIVATE:+-activate "$ACTIVATE"} >/dev/null 2>&1 || true
    else
        osascript - "$TITLE" >/dev/null 2>&1 <<'OSA' || true
on run argv
    display notification "Response ready" with title (item 1 of argv) sound name "Glass"
end run
OSA
    fi
    ;;
Linux)
    RUN="${XDG_RUNTIME_DIR:-/tmp}"
    PREV=$(cat "$RUN/claude-toast-done-$SID" 2>/dev/null) || PREV=""
    case "$PREV" in *[!0-9]*|"") PREV="" ;; esac
    ID=$(notify-send --print-id ${PREV:+--replace-id="$PREV"} --app-name="Claude Code" "$TITLE" "Response ready" 2>/dev/null) || ID=""
    if [ -n "$ID" ]; then
        case "$ID" in *[!0-9]*) : ;; *) printf '%s' "$ID" > "$RUN/claude-toast-done-$SID" 2>/dev/null || true ;; esac
    else
        notify-send --app-name="Claude Code" "$TITLE" "Response ready" >/dev/null 2>&1 || true
    fi
    if command -v paplay >/dev/null 2>&1 && [ -f /usr/share/sounds/freedesktop/stereo/complete.oga ]; then
        paplay /usr/share/sounds/freedesktop/stereo/complete.oga >/dev/null 2>&1 &
    fi
    ;;
esac
exit 0
