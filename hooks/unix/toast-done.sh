#!/usr/bin/env bash
# Stop hook: Claude finished responding (macOS & Linux).
# A regular notification with a one-shot sound. A newer response from the same
# session replaces the previous one (terminal-notifier -group / notify-send -r).

INPUT=$(cat)

json_get() {
    SRC="${2:-$INPUT}"
    if command -v jq >/dev/null 2>&1; then
        printf '%s' "$SRC" | jq -r --arg k "$1" '.[$k] // empty' 2>/dev/null
    elif python3 -c 'pass' >/dev/null 2>&1; then
        printf '%s' "$SRC" | python3 -c 'import sys,json
try:
    d = json.load(sys.stdin)
except Exception:
    d = {}
v = d.get(sys.argv[1], "")
sys.stdout.write(v if isinstance(v, str) else "")' "$1" 2>/dev/null
    else
        printf '%s' "$SRC" | sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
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

# --- optional Telegram ping (config: ~/.claude/toast-telegram.json; absent = skipped) ---
# A newer "response ready" message deletes the previous one of the same session.
TGC="$HOME/.claude/toast-telegram.json"
if [ -f "$TGC" ] && command -v curl >/dev/null 2>&1; then
    CFG=$(cat "$TGC" 2>/dev/null)
    TG_TOKEN=$(json_get bot_token "$CFG")
    TG_CHAT=$(json_get chat_id "$CFG")
    if [ -n "$TG_TOKEN" ] && [ -n "$TG_CHAT" ] && \
       ! printf '%s' "$CFG" | grep -q '"send_done"[[:space:]]*:[[:space:]]*false'; then
        RUN="${XDG_RUNTIME_DIR:-/tmp}"
        API="https://api.telegram.org/bot$TG_TOKEN"
        IDF="$RUN/claude-toast-tg-done-$SID"
        OLD=$(cat "$IDF" 2>/dev/null) || OLD=""
        case "$OLD" in *[!0-9]*|"") OLD="" ;; esac
        if [ -n "$OLD" ]; then
            curl -s -m 5 "$API/deleteMessage" -d "chat_id=$TG_CHAT" -d "message_id=$OLD" >/dev/null 2>&1 || true
        fi
        CHECK=$(printf '\342\234\205')
        TG_TEXT="$CHECK Claude: response ready"; [ -n "$PROJ" ] && TG_TEXT="$CHECK Claude [$PROJ]: response ready"
        RESP=$(curl -s -m 5 "$API/sendMessage" \
            -d "chat_id=$TG_CHAT" --data-urlencode "text=$TG_TEXT" 2>/dev/null) || RESP=""
        MID=$(printf '%s' "$RESP" | sed -n 's/.*"message_id":[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -n 1)
        if [ -n "$MID" ]; then printf '%s' "$MID" > "$IDF" 2>/dev/null || true; fi
    fi
fi
exit 0
