# claude-code-toast

Native desktop notifications for [Claude Code](https://claude.com/claude-code) on **Windows, macOS and Linux** — an alarm that won't let you miss Claude waiting for your input, and (on Windows) **click-to-focus** that jumps straight to the right terminal window and tab.

No custom GUI, no background processes: just three tiny hook scripts driving your OS notification system the way it was meant to be used.

## What you get

| Event | What happens |
|---|---|
| Claude **needs your input** (permission prompt, idle) | A hard-to-miss notification. Windows: persistent toast that **rings on a loop until dismissed**, with Snooze/Dismiss. macOS/Linux: alert with sound (`urgency=critical` on Linux keeps it on screen). |
| Claude **finished responding** | A regular notification with a single sound. A newer response from the same session replaces the older one. |
| **You reply** in the chat | That session's notifications are removed automatically — no stale alarms after you already answered. |
| **You click a notification** | Windows: the exact Windows Terminal window comes to the foreground and the matching tab is selected. macOS: your terminal app is activated (with terminal-notifier). |

Notification history lives in your OS notification center. Do Not Disturb / Focus Assist is respected.

## Install

**Windows** (PowerShell):

```powershell
irm https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/install.ps1 | iex
```

**macOS / Linux**:

```bash
curl -fsSL https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/install.sh | bash
```

Prefer to read before you run (good habit!) — or install from a clone:

```bash
git clone https://github.com/petrosalex/claude-code-toast.git
cd claude-code-toast
./install.sh        # macOS/Linux
.\install.ps1       # Windows
```

The installer copies 3 hook scripts to `~/.claude/hooks/` and **merges** them into `~/.claude/settings.json` — existing hooks are preserved, re-running is idempotent, and a timestamped backup is saved first. It finishes with a live test notification.

Per platform it also sets up:
- **Windows**: installs the [BurntToast](https://github.com/Windos/BurntToast) module (CurrentUser) if missing, registers the `claude-focus:` protocol (HKCU) for click-to-focus. Requires Windows 10/11; Windows Terminal recommended (exact-tab focus), other terminals still get window focus. No admin rights needed.
- **macOS**: installs [terminal-notifier](https://github.com/julienXX/terminal-notifier) via Homebrew when available (grouped notifications, click activates your terminal). Without it, falls back to plain `osascript` notifications.
- **Linux**: uses `notify-send` (libnotify — preinstalled on most desktops) and the freedesktop sound theme via `paplay` when present.

Then **restart any open Claude Code sessions** (hooks are read at startup).

## Uninstall

```powershell
# Windows
irm https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/uninstall.ps1 | iex
```

```bash
# macOS / Linux
curl -fsSL https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/uninstall.sh | bash
```

Removes the hook entries (only ours), the scripts, and (Windows) the protocol registration. Your other hooks and settings are untouched.

## How it works

- Claude Code [hooks](https://code.claude.com/docs/en/hooks) pipe event JSON to the scripts: `Stop` → `toast-done`, `Notification` → `toast-wait`, `UserPromptSubmit` → `toast-clear` (`.ps1` on Windows, `.sh` on macOS/Linux). All hooks run `async`, so they never slow Claude down.
- Notifications are tagged per session (`cw-<session_id>` / `done-<session_id>`), which is what makes replace-and-clear work (Windows toast tags, terminal-notifier groups, notify-send ids stored in `$XDG_RUNTIME_DIR`).
- On Windows the "waiting" toast uses the `Reminder` scenario with a looping alarm sound — it stays on screen and keeps ringing until acted on. That behavior comes from Windows itself, not from a polling process.
- Click-to-focus (Windows): hook processes inherit the console of their terminal tab, so at toast time the script captures the tab title (`[Console]::Title`) and finds the terminal window by walking up the process tree. That state is packed into a `claude-focus:?wt=<pid>&title=<title>` URI on the toast. Clicking runs `toast-focus.ps1` (via an invisible `.vbs` shim so no console window flashes), which raises the window and selects the matching Windows Terminal tab via UI Automation.

## Customization

Edit the scripts in `~/.claude/hooks/` — they are small on purpose:

- **Sounds (Windows)**: change the `ms-winsoundevent:` URI in `toast-wait.ps1` / `toast-done.ps1`. Looping options: `Notification.Looping.Alarm` … `Alarm10`, `Notification.Looping.Call` … `Call10`. One-shot options: `Notification.Default`, `.IM`, `.Mail`, `.Reminder`, `.SMS`.
- **Sounds (macOS)**: change the `-sound` names (`Sosumi`, `Glass`, … — anything from `/System/Library/Sounds`).
- **Quiet "response ready"**: Windows — add `-Silent` to `New-BTAudio` in `toast-done.ps1`; macOS — drop the `-sound` flag.
- **Only alarm on permission prompts**: set the `Notification` hook matcher in `settings.json` (e.g. `"matcher": "permission_prompt|idle_prompt"`).

## Telegram notifications (optional)

Get the same pings in Telegram — handy when you are away from the desk. Create `~/.claude/toast-telegram.json` (see `toast-telegram.example.json`):

```json
{
  "bot_token": "123456789:AAxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx",
  "chat_id": "-1001234567890",
  "send_wait": true,
  "send_done": true,
  "delete_on_reply": true
}
```

- `bot_token`: create a bot with [@BotFather](https://t.me/BotFather) (`/newbot`).
- `chat_id`: your user id or a group id (keep it quoted). Message the bot (or add it to a group and post something), then open `https://api.telegram.org/bot<TOKEN>/getUpdates` and take `chat.id` from the response.
- Behavior mirrors the toasts: 🔔 "needs you" includes what Claude is asking; ✅ "response ready" replaces the previous one from the same session; when you reply in Claude Code, the bot deletes that session's messages (`delete_on_reply`).
- No config file = feature off. Network/token failures are silently ignored — hooks never break your session.
- Keep the file private — the token lets anyone send messages as your bot. It never leaves your machine.

## Limitations

- Windows: if notifications are disabled for "Windows PowerShell" (Settings → System → Notifications), no toasts will show. Tab matching is best-effort: if Claude Code renamed the tab between the toast and your click, the right window is still focused, but the tab may not switch.
- macOS: Notification Center has no looping sounds — the "waiting" alert plays once. Click activates the terminal app (not the exact tab) and requires terminal-notifier.
- Linux: no click-to-focus yet; auto-clear needs `notify-send --print-id` (libnotify ≥ 0.7.9) and `gdbus`. Behavior of `urgency=critical` varies by desktop environment.
- macOS/Linux support is newer than the Windows path and has seen less real-world testing — [issues](https://github.com/petrosalex/claude-code-toast/issues) and PRs welcome.

## Credits

Built on the excellent [BurntToast](https://github.com/Windos/BurntToast) by Windos and [terminal-notifier](https://github.com/julienXX/terminal-notifier) by Julien Blanchard.

## License

[MIT](LICENSE)
