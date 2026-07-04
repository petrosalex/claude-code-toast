# claude-code-toast uninstaller
# Removes the hook entries from Claude Code settings, the hook scripts, and the
# claude-focus: protocol registration. The BurntToast module is left installed
# (it is a general-purpose module other tools may use).
#
# One-liner:
#   irm https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/uninstall.ps1 | iex
[CmdletBinding()]
param(
    [string]$HooksDir = (Join-Path $env:USERPROFILE '.claude\hooks'),
    [string]$SettingsPath = (Join-Path $env:USERPROFILE '.claude\settings.json'),
    [switch]$SkipProtocol
)

$ErrorActionPreference = 'Stop'
$HookFiles = 'toast-wait.ps1', 'toast-done.ps1', 'toast-clear.ps1', 'toast-focus.ps1', 'toast-focus.vbs'
$OursPattern = 'toast-wait\.ps1|toast-done\.ps1|toast-clear\.ps1'

Write-Host ''
Write-Host '=== claude-code-toast uninstaller ===' -ForegroundColor Cyan

# --- 1. Remove our hook entries from settings.json (other hooks are preserved) ---
if (Test-Path $SettingsPath) {
    $raw = Get-Content $SettingsPath -Raw -Encoding UTF8
    if ($raw -and $raw.Trim()) {
        $settings = $raw | ConvertFrom-Json
        if ($settings.PSObject.Properties['hooks']) {
            $backup = "$SettingsPath.claude-toast-backup-$(Get-Date -Format yyyyMMdd-HHmmss)"
            Copy-Item $SettingsPath $backup
            Write-Host "[1/3] Removing hook entries from settings.json (backup: $backup)"
            foreach ($ev in @($settings.hooks.PSObject.Properties.Name)) {
                $keptGroups = @()
                foreach ($group in @($settings.hooks.$ev)) {
                    $keptHooks = @(@($group.hooks) | Where-Object { -not ($_.command -match $OursPattern) })
                    if ($keptHooks.Count -gt 0) {
                        $group.hooks = $keptHooks
                        $keptGroups += $group
                    }
                }
                if ($keptGroups.Count -gt 0) {
                    $settings.hooks.$ev = $keptGroups
                } else {
                    $settings.hooks.PSObject.Properties.Remove($ev)
                }
            }
            $json = $settings | ConvertTo-Json -Depth 32
            [IO.File]::WriteAllText($SettingsPath, $json, (New-Object Text.UTF8Encoding($false)))
        } else {
            Write-Host '[1/3] No hooks section in settings.json -- nothing to remove'
        }
    } else {
        Write-Host '[1/3] settings.json is empty -- nothing to remove'
    }
} else {
    Write-Host '[1/3] settings.json not found -- nothing to remove'
}

# --- 2. Delete hook scripts ---
Write-Host "[2/3] Deleting hook scripts from $HooksDir"
foreach ($f in $HookFiles) {
    $p = Join-Path $HooksDir $f
    if (Test-Path $p) { Remove-Item $p -Force }
}

# --- 3. Unregister the claude-focus: protocol ---
if ($SkipProtocol) {
    Write-Host '[3/3] Skipping protocol removal (-SkipProtocol)'
} elseif (Test-Path 'HKCU:\Software\Classes\claude-focus') {
    Write-Host '[3/3] Removing claude-focus: protocol registration'
    Remove-Item 'HKCU:\Software\Classes\claude-focus' -Recurse -Force
} else {
    Write-Host '[3/3] Protocol registration not found -- nothing to remove'
}

Write-Host ''
Write-Host 'Uninstalled. Restart any open Claude Code sessions to fully release the hooks.' -ForegroundColor Green
Write-Host 'The BurntToast PowerShell module was kept (remove with: Uninstall-Module BurntToast)'
Write-Host ''
