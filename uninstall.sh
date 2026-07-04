#!/usr/bin/env bash
# claude-code-toast uninstaller for macOS & Linux
# Removes the hook entries from Claude Code settings and deletes the hook scripts.
# Other hooks and settings are preserved.
#
# One-liner:
#   curl -fsSL https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/uninstall.sh | bash
set -u

HOOKS_DIR="${CLAUDE_TOAST_HOOKS_DIR:-$HOME/.claude/hooks}"
SETTINGS_PATH="${CLAUDE_TOAST_SETTINGS:-$HOME/.claude/settings.json}"
FILES="toast-wait.sh toast-done.sh toast-clear.sh"

echo ""
echo "=== claude-code-toast uninstaller ==="

# --- 1. Remove our hook entries from settings.json ---
if [ -f "$SETTINGS_PATH" ]; then
    python3 -c 'pass' >/dev/null 2>&1 || { echo "python3 is required" >&2; exit 1; }
    echo "[1/2] Removing hook entries from $SETTINGS_PATH"
    python3 - "$SETTINGS_PATH" <<'PYEOF'
import json, os, re, shutil, sys, time

sp = sys.argv[1]
ours = re.compile(r"toast-(wait|done|clear)\.sh")

raw = open(sp, encoding="utf-8").read().strip()
if not raw:
    sys.exit(0)
try:
    settings = json.loads(raw)
except Exception:
    sys.exit("ERROR: %s is not valid JSON -- nothing was changed." % sp)

hooks = settings.get("hooks")
if isinstance(hooks, dict):
    backup = sp + ".claude-toast-backup-" + time.strftime("%Y%m%d-%H%M%S")
    shutil.copyfile(sp, backup)
    print("      (backup saved: %s)" % backup)
    for ev in list(hooks.keys()):
        groups = hooks[ev]
        if not isinstance(groups, list):
            continue
        kept_groups = []
        for g in groups:
            kept = [h for h in g.get("hooks", []) if not ours.search(str(h.get("command", "")))]
            if kept:
                g["hooks"] = kept
                kept_groups.append(g)
        if kept_groups:
            hooks[ev] = kept_groups
        else:
            del hooks[ev]
    with open(sp, "w", encoding="utf-8") as f:
        json.dump(settings, f, indent=2)
        f.write("\n")
PYEOF
else
    echo "[1/2] settings.json not found -- nothing to remove"
fi

# --- 2. Delete hook scripts ---
echo "[2/2] Deleting hook scripts from $HOOKS_DIR"
for f in $FILES; do
    rm -f "$HOOKS_DIR/$f" 2>/dev/null || true
done

echo ""
echo "Uninstalled. Restart any open Claude Code sessions to fully release the hooks."
echo ""
