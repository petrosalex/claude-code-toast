# Notification hook: Claude is waiting for your input.
# Shows a native Windows toast (Reminder scenario) that stays on screen and plays a looping
# alarm until dismissed -- or until you reply in the chat (toast-clear.ps1 removes it on
# UserPromptSubmit). Clicking the toast jumps to the terminal window/tab of this session
# via the claude-focus: protocol (see toast-focus.ps1).
$reader = New-Object IO.StreamReader([Console]::OpenStandardInput(), [Text.Encoding]::UTF8)
$json = $reader.ReadToEnd()

$msg = 'Claude is waiting for your input'
$proj = ''
$sid = 'manual'
try {
    $data = $json | ConvertFrom-Json
    if ($data.message) { $msg = $data.message }
    if ($data.cwd) { $proj = Split-Path $data.cwd -Leaf }
    if ($data.session_id) { $sid = $data.session_id }
} catch {}

# Locate the ancestor terminal window and capture the tab title for click-to-focus.
# Hook processes inherit the tab's console, so [Console]::Title is the tab title.
$launch = ''
try {
    $tabTitle = [Console]::Title
    $termPid = 0; $winPid = 0
    $pp = Get-CimInstance Win32_Process -Filter "ProcessId=$PID"
    for ($i = 0; $i -lt 8 -and $pp; $i++) {
        $pp = Get-CimInstance Win32_Process -Filter "ProcessId=$($pp.ParentProcessId)" -ErrorAction SilentlyContinue
        if (-not $pp -or $pp.Name -in 'explorer.exe','services.exe','wininit.exe') { break }
        if ($pp.Name -eq 'WindowsTerminal.exe') { $termPid = $pp.ProcessId; break }
        if (-not $winPid) {
            $gp = Get-Process -Id $pp.ProcessId -ErrorAction SilentlyContinue
            if ($gp -and $gp.MainWindowHandle -ne [IntPtr]::Zero) { $winPid = $pp.ProcessId }
        }
    }
    if (-not $termPid) { $termPid = $winPid }
    if ($termPid) { $launch = "claude-focus:?wt=$termPid&title=" + [Uri]::EscapeDataString($tabTitle) }
} catch {}

Import-Module BurntToast -ErrorAction Stop

$title = if ($proj) { "Claude [$proj] needs you" } else { 'Claude needs you' }
$binding = New-BTBinding -Children (New-BTText -Text $title), (New-BTText -Text $msg)
$bt = @{
    Visual   = New-BTVisual -BindingGeneric $binding
    Audio    = New-BTAudio -Source 'ms-winsoundevent:Notification.Looping.Alarm2' -Loop
    Scenario = 'Reminder'
    Actions  = New-BTAction -SnoozeAndDismiss
}
if ($launch) { $bt.Launch = $launch; $bt.ActivationType = 'Protocol' }
$content = New-BTContent @bt
Submit-BTNotification -Content $content -UniqueIdentifier "cw-$sid" | Out-Null

# --- optional Telegram ping (config: ~/.claude/toast-telegram.json; absent = skipped) ---
try {
    $tgCfg = Join-Path $env:USERPROFILE '.claude\toast-telegram.json'
    if (Test-Path $tgCfg) {
        $tg = Get-Content $tgCfg -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($tg.bot_token -and $tg.chat_id -and $tg.send_wait -ne $false) {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $bell = [char]::ConvertFromUtf32(0x1F514)
            $text = if ($proj) { "$bell Claude [$proj] needs you" } else { "$bell Claude needs you" }
            $text = "$text`n$msg"
            if ($text.Length -gt 350) { $text = $text.Substring(0, 350) }
            $body = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -Compress @{ chat_id = $tg.chat_id; text = $text }))
            $resp = Invoke-RestMethod -Method Post -Uri "https://api.telegram.org/bot$($tg.bot_token)/sendMessage" `
                -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec 5
            if ($resp.ok) {
                [IO.File]::WriteAllText((Join-Path $env:TEMP "claude-toast-tg-cw-$sid"), [string]$resp.result.message_id)
            }
        }
    }
} catch {}
exit 0
