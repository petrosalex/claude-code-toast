# claude-code-toast — Design

Date: 2026-07-04. Status: approved by owner (chat), implemented same day.

## Goal

Publish the locally-proven Claude Code toast notification hooks as a public GitHub repo
(`claude-code-toast`) installable on any Windows machine with a single PowerShell command.

## Decisions

- **Name**: `claude-code-toast` (owner's pick).
- **Language**: English only — toast texts, comments, README. Source files pure ASCII
  (the Russian "Administrator" localization prefix in toast-focus.ps1 is built from char codes).
- **License**: MIT.
- **Distribution**: `irm <raw-url>/install.ps1 | iex` one-liner; the same installer also works
  from a git clone (local `hooks/` dir detected via `$PSScriptRoot`). No GitHub Releases in v1.

## Components

- `hooks/toast-wait.ps1` — Notification hook. Reminder-scenario toast, looping alarm
  (`ms-winsoundevent:Notification.Looping.Alarm2`), Snooze/Dismiss, tag `cw-<session_id>`.
- `hooks/toast-done.ps1` — Stop hook. Regular toast, single IM sound, tag `done-<session_id>`
  (newer response replaces older toast of the same session).
- `hooks/toast-clear.ps1` — UserPromptSubmit hook. Removes both toasts of the session.
  Emits nothing to stdout (UserPromptSubmit stdout is injected into model context).
- `hooks/toast-focus.ps1` + `hooks/toast-focus.vbs` — click handler for the `claude-focus:`
  protocol: raises the terminal window (SetForegroundWindow + Alt-tap against the foreground
  lock, SW_RESTORE when minimized) and selects the matching Windows Terminal tab via
  UI Automation. The vbs shim prevents a console flash and resolves its own directory,
  so nothing is hardcoded.
- `install.ps1` — see below. `uninstall.ps1` — exact inverse, preserves foreign hooks.

## Installer behavior

1. Install BurntToast (CurrentUser) if missing (TLS12 + NuGet provider bootstrap for PS 5.1).
2. Copy (clone mode) or download (web mode) the 5 hook files to `%USERPROFILE%\.claude\hooks\`.
3. Register `claude-focus:` in `HKCU:\Software\Classes` pointing at the installed vbs path.
4. Merge three hook entries into `~/.claude/settings.json`:
   - timestamped backup first; abort on invalid existing JSON;
   - existing foreign hooks preserved; our entries matched by script filename and updated
     in place (idempotent re-install), otherwise appended;
   - entries are `async: true, timeout: 30`;
   - write UTF-8 no BOM; re-parse and validate all three entries after writing.
5. Show a live test toast (click opens the repo). `-NoTestToast` to skip.

Advanced params for testing: `-HooksDir`, `-SettingsPath`, `-SkipProtocol`.

## Key portability facts (validated locally on 2026-07-04)

- Hook processes inherit the tab's console → `[Console]::Title` = tab title at toast time.
- Terminal PID found by walking `Win32_Process.ParentProcessId` (WindowsTerminal.exe preferred,
  else first ancestor owning a window; explorer/services terminate the walk).
- Tab titles carry animated spinner glyphs and an elevation prefix; comparisons use a
  normalized "stable tail" (strip `Administrator:`/localized prefix + leading non-letter glyphs).
- BurntToast 1.1.0 imports fine on Windows PowerShell 5.1.
- Toasts from powershell.exe appear under the "Windows PowerShell" app identity, which must be
  allowed in Windows notification settings (documented in README limitations).

## Testing

- `PSParser::Tokenize` syntax check on all ps1.
- Sandbox install test: `-HooksDir <scratch> -SettingsPath <scratch> -SkipProtocol -NoTestToast`
  against (a) no settings file, (b) settings with foreign hooks; assert merge, idempotency
  (second run produces identical JSON), and validation pass.
- Sandbox uninstall test: foreign hooks survive, ours removed, files deleted.
- Post-push: `irm` the raw install.ps1 and one hook file, compare with local content.

## Out of scope (v1)

- Locale-aware toast texts, GitHub Releases/versioning, screenshots/GIF in README,
  phone push (ntfy) — possible follow-ups.

## v1.1 addendum (2026-07-05): macOS & Linux support

- Layout: platform dirs — `hooks/windows/` (5 original files) and `hooks/unix/`
  (3 bash scripts shared by macOS/Linux with a `uname` switch inside).
- macOS: terminal-notifier preferred (`-group` per session for replace/remove,
  `-activate` focuses the terminal app detected from `TERM_PROGRAM`); plain
  `osascript display notification` fallback (argv-based to avoid escaping bugs).
  No looping sounds in Notification Center — one-shot `Sosumi`/`Glass`.
- Linux: `notify-send` with `--print-id`; ids stored in `$XDG_RUNTIME_DIR` per
  session tag, cleared via `gdbus CloseNotification`; `urgency=critical` for the
  "waiting" alert; optional freedesktop theme sounds via `paplay`. Fallback for old
  notify-send without `--print-id` (notification still shows, no auto-clear).
- JSON parsing in bash hooks: `jq` → `python3` → `sed` fallback chain.
- `install.sh`/`uninstall.sh`: same non-destructive settings merge implemented in
  embedded python3 (backup, filename-match update, append, post-write validation);
  local-checkout vs web (`curl | bash`) mode detection; env-var overrides for tests.
  Commands are written as `bash "$HOME/..."` so settings stay user-portable.
- `.gitattributes` pins `*.sh` to LF (repo is authored on Windows).
- Validation constraint: authored and logic-tested on Windows (bash -n via Git Bash,
  python merge exercised for fresh/foreign/idempotent/uninstall cases); notifier
  behavior on real macOS/Linux is community-tested — README says so explicitly.
- LICENSE attribution: "Paradox (github.com/petrosalex)" — owner's nickname by request;
  history rewritten (root-commit amend + force push) to remove the earlier real-name
  attribution from public history.

## v1.2 addendum (2026-07-05): optional Telegram notifications

- Opt-in via `~/.claude/toast-telegram.json` (flat schema: bot_token, chat_id as quoted
  string, send_wait / send_done / delete_on_reply booleans defaulting to true). Absent
  file = feature off; all API calls are best-effort with 5s timeouts and silent failures.
- wait → Bot API sendMessage "(bell) Claude [proj] needs you\n<message>" (truncated to
  350 chars); done → "(check) response ready", deleting the previous done-message of the
  session first (message_id stored in %TEMP% / $XDG_RUNTIME_DIR); UserPromptSubmit →
  deleteMessage for both stored ids (delete_on_reply).
- PS 5.1: JSON body sent as UTF-8 bytes with charset content-type (Invoke-RestMethod
  hashtable form-encoding mangles non-ASCII); emoji built via [char]::ConvertFromUtf32
  to keep sources ASCII. Bash: curl --data-urlencode; emoji via octal printf (macOS
  bash 3.2 lacks \u escapes); message_id extracted with sed (response is compact JSON);
  json_get generalized to parse an optional second argument (the config file).
- Flat config schema chosen deliberately: the sed fallback parser can only extract
  quoted scalar strings, so no nested objects/arrays in the config.
