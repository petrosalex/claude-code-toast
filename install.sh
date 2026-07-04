#!/usr/bin/env bash
# claude-code-toast installer for macOS & Linux
#
# One-liner install:
#   curl -fsSL https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/install.sh | bash
# Or from a cloned repo:
#   ./install.sh
#
# Everything is per-user: no root/sudo required.
# Overrides (mostly for testing): CLAUDE_TOAST_HOOKS_DIR, CLAUDE_TOAST_SETTINGS,
# CLAUDE_TOAST_NO_TEST=1 (skip test notification), CLAUDE_TOAST_NO_BREW=1 (skip brew install).
set -u

REPO="petrosalex/claude-code-toast"
BRANCH="main"
HOOKS_DIR="${CLAUDE_TOAST_HOOKS_DIR:-$HOME/.claude/hooks}"
SETTINGS_PATH="${CLAUDE_TOAST_SETTINGS:-$HOME/.claude/settings.json}"
FILES="toast-wait.sh toast-done.sh toast-clear.sh"
OS="$(uname -s)"

echo ""
echo "=== claude-code-toast installer ($OS) ==="

# --- 1. Notifier availability ---
case "$OS" in
Darwin)
    if command -v terminal-notifier >/dev/null 2>&1; then
        echo "[1/4] terminal-notifier found"
    elif command -v brew >/dev/null 2>&1 && [ -z "${CLAUDE_TOAST_NO_BREW:-}" ]; then
        echo "[1/4] Installing terminal-notifier via Homebrew (grouped notifications + click-to-activate)..."
        brew install terminal-notifier || echo "      (brew install failed -- falling back to osascript notifications)"
    else
        echo "[1/4] terminal-notifier not found -- will fall back to basic osascript notifications."
        echo "      For grouped notifications and click-to-activate: brew install terminal-notifier"
    fi
    ;;
Linux)
    if command -v notify-send >/dev/null 2>&1; then
        echo "[1/4] notify-send found"
    else
        echo "[1/4] WARNING: notify-send not found. Install it first:"
        echo "      Debian/Ubuntu: sudo apt install libnotify-bin    Fedora: sudo dnf install libnotify"
    fi
    ;;
*)
    echo "Unsupported OS: $OS. On Windows use install.ps1 instead." >&2
    exit 1
    ;;
esac

python3 -c 'pass' >/dev/null 2>&1 || { echo "python3 is required (used to merge settings.json safely)" >&2; exit 1; }

# --- 2. Hook scripts ---
mkdir -p "$HOOKS_DIR"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
SRC=""
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/hooks/unix/toast-wait.sh" ]; then
    SRC="$SCRIPT_DIR/hooks/unix"
    echo "[2/4] Copying hook scripts from local checkout to $HOOKS_DIR"
else
    echo "[2/4] Downloading hook scripts from github.com/$REPO to $HOOKS_DIR"
fi
for f in $FILES; do
    if [ -n "$SRC" ]; then
        cp "$SRC/$f" "$HOOKS_DIR/$f"
    else
        curl -fsSL "https://raw.githubusercontent.com/$REPO/$BRANCH/hooks/unix/$f" -o "$HOOKS_DIR/$f"
    fi
    chmod +x "$HOOKS_DIR/$f"
done

# --- 3. Merge hooks into Claude Code settings.json ---
echo "[3/4] Wiring hooks into $SETTINGS_PATH"
python3 - "$SETTINGS_PATH" "$HOOKS_DIR" <<'PYEOF'
import json, os, shutil, sys, time

sp, hd = sys.argv[1], sys.argv[2]
defs = [("Stop", "toast-done.sh"), ("Notification", "toast-wait.sh"), ("UserPromptSubmit", "toast-clear.sh")]

settings = {}
if os.path.exists(sp):
    raw = open(sp, encoding="utf-8").read().strip()
    if raw:
        try:
            settings = json.loads(raw)
        except Exception:
            sys.exit("ERROR: %s is not valid JSON -- fix it first, nothing was changed." % sp)
    backup = sp + ".claude-toast-backup-" + time.strftime("%Y%m%d-%H%M%S")
    shutil.copyfile(sp, backup)
    print("      (backup saved: %s)" % backup)
else:
    os.makedirs(os.path.dirname(sp) or ".", exist_ok=True)

hooks = settings.setdefault("hooks", {})
home = os.path.expanduser("~")
for ev, script in defs:
    path = os.path.join(hd, script)
    if path.startswith(home + os.sep):
        cmd = 'bash "$HOME%s"' % path[len(home):]
    else:
        cmd = 'bash "%s"' % path
    entry = {"type": "command", "command": cmd, "async": True, "timeout": 30}
    groups = hooks.get(ev)
    if not isinstance(groups, list):
        groups = []
        hooks[ev] = groups
    updated = False
    for g in groups:
        for h in g.get("hooks", []):
            if isinstance(h, dict) and script in str(h.get("command", "")):
                h["command"] = cmd
                h["async"] = True
                h.setdefault("timeout", 30)
                updated = True
    if not updated:
        groups.append({"matcher": "", "hooks": [entry]})

with open(sp, "w", encoding="utf-8") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")

check = json.load(open(sp, encoding="utf-8"))
for ev, script in defs:
    found = any(script in str(h.get("command", ""))
                for g in check.get("hooks", {}).get(ev, [])
                for h in g.get("hooks", []))
    if not found:
        sys.exit("ERROR: settings validation failed for %s -- restore the backup and report an issue." % ev)
print("      settings validated")
PYEOF
[ $? -eq 0 ] || exit 1

# --- 4. Done: show a real notification as live proof ---
echo "[4/4] Done."
if [ -z "${CLAUDE_TOAST_NO_TEST:-}" ]; then
    printf '{"cwd":"%s","session_id":"install-test"}' "$PWD" | bash "$HOOKS_DIR/toast-done.sh" || true
fi

echo ""
echo "Installed! Restart any open Claude Code sessions to activate the hooks."
echo "Uninstall later with: curl -fsSL https://raw.githubusercontent.com/$REPO/$BRANCH/uninstall.sh | bash"
echo ""
