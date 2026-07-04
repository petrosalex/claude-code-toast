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
exit 0
