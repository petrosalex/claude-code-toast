# Stop hook: Claude finished responding. Shows a regular toast with a single sound.
# A newer response from the same session replaces the previous toast (same identifier).
# Clicking the toast jumps to the terminal window/tab of this session.
$reader = New-Object IO.StreamReader([Console]::OpenStandardInput(), [Text.Encoding]::UTF8)
$json = $reader.ReadToEnd()

$proj = ''
$sid = 'manual'
try {
    $data = $json | ConvertFrom-Json
    if ($data.cwd) { $proj = Split-Path $data.cwd -Leaf }
    if ($data.session_id) { $sid = $data.session_id }
} catch {}

# Locate the ancestor terminal window and capture the tab title for click-to-focus.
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

$title = if ($proj) { "Claude [$proj]" } else { 'Claude' }
$binding = New-BTBinding -Children (New-BTText -Text $title), (New-BTText -Text 'Response ready')
$bt = @{
    Visual = New-BTVisual -BindingGeneric $binding
    Audio  = New-BTAudio -Source 'ms-winsoundevent:Notification.IM'
}
if ($launch) { $bt.Launch = $launch; $bt.ActivationType = 'Protocol' }
$content = New-BTContent @bt
Submit-BTNotification -Content $content -UniqueIdentifier "done-$sid" | Out-Null

# --- optional Telegram ping (config: ~/.claude/toast-telegram.json; absent = skipped) ---
# A newer "response ready" message deletes the previous one of the same session.
try {
    $tgCfg = Join-Path $env:USERPROFILE '.claude\toast-telegram.json'
    if (Test-Path $tgCfg) {
        $tg = Get-Content $tgCfg -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($tg.bot_token -and $tg.chat_id -and $tg.send_done -ne $false) {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $api = "https://api.telegram.org/bot$($tg.bot_token)"
            $idFile = Join-Path $env:TEMP "claude-toast-tg-done-$sid"
            if (Test-Path $idFile) {
                $old = (Get-Content $idFile -Raw).Trim()
                if ($old -match '^\d+$') {
                    $db = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -Compress @{ chat_id = $tg.chat_id; message_id = [long]$old }))
                    try { Invoke-RestMethod -Method Post -Uri "$api/deleteMessage" -ContentType 'application/json; charset=utf-8' -Body $db -TimeoutSec 5 | Out-Null } catch {}
                }
            }
            $check = [char]::ConvertFromUtf32(0x2705)
            $text = if ($proj) { "$check Claude [$proj]: response ready" } else { "$check Claude: response ready" }
            $body = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -Compress @{ chat_id = $tg.chat_id; text = $text }))
            $resp = Invoke-RestMethod -Method Post -Uri "$api/sendMessage" -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec 5
            if ($resp.ok) {
                [IO.File]::WriteAllText($idFile, [string]$resp.result.message_id)
            }
        }
    }
} catch {}
exit 0
