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
exit 0
