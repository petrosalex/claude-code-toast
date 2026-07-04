# Toast click handler (claude-focus: protocol).
# URI: claude-focus:?wt=<terminal pid>&title=<escaped tab title at toast time>
# Brings the process window to the foreground; in Windows Terminal additionally
# selects the matching tab via UI Automation.
param([string]$Uri)

if (-not $Uri) { exit 0 }

# --- parse URI ---
$q = @{}
$m = [regex]::Match($Uri, '\?(.+)$')
if ($m.Success) {
    foreach ($pair in $m.Groups[1].Value -split '&') {
        $kv = $pair -split '=', 2
        if ($kv.Count -eq 2) { $q[$kv[0]] = [Uri]::UnescapeDataString($kv[1]) }
    }
}
$wtPid = 0
[void][int]::TryParse($q['wt'], [ref]$wtPid)
if (-not $wtPid) { exit 0 }
$proc = Get-Process -Id $wtPid -ErrorAction SilentlyContinue
if (-not $proc) { exit 0 }   # window already closed -- exit quietly

# Stable part of a title: drop the elevation prefix ("Administrator:" plus the Russian
# localization, built from char codes to keep this file pure ASCII) and any leading
# spinner glyphs Claude Code animates in tab titles.
$adminRu = -join [char[]](0x0410,0x0434,0x043C,0x0438,0x043D,0x0438,0x0441,0x0442,0x0440,0x0430,0x0442,0x043E,0x0440)
function Normalize([string]$t) {
    if (-not $t) { return '' }
    $t = $t -replace "^(Administrator|$script:adminRu):\s*", ''
    $t = $t -replace '^[^\p{L}\p{N}]+', ''
    return $t.Trim()
}
$target = Normalize $q['title']

# --- WinAPI ---
Add-Type -Namespace Win -Name Native -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
[DllImport("user32.dll")] public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
'@

$hwnd = $proc.MainWindowHandle
if ($hwnd -eq [IntPtr]::Zero) { exit 0 }

if ([Win.Native]::IsIconic($hwnd)) { [Win.Native]::ShowWindowAsync($hwnd, 9) | Out-Null }  # SW_RESTORE
# The Alt tap lifts the foreground lock; without it SetForegroundWindow may only flash the taskbar.
[Win.Native]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero)
[Win.Native]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
[Win.Native]::SetForegroundWindow($hwnd) | Out-Null

# --- select the matching Windows Terminal tab via UI Automation ---
if ($proc.ProcessName -eq 'WindowsTerminal' -and $target) {
    try {
        Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
        $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
        $cond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
        $best = $null
        foreach ($tab in $tabs) {
            $name = Normalize $tab.Current.Name
            if ($name -eq $target) { $best = $tab; break }
            if (-not $best -and $name -and ($name.StartsWith($target) -or $target.StartsWith($name))) { $best = $tab }
        }
        if ($best) {
            $best.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
        }
    } catch {}
}
exit 0
