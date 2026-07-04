# claude-code-toast installer
# Native Windows toast notifications for Claude Code with click-to-focus.
#
# One-liner install:
#   irm https://raw.githubusercontent.com/petrosalex/claude-code-toast/main/install.ps1 | iex
# Or from a cloned repo:
#   .\install.ps1
#
# Works on Windows PowerShell 5.1 (built into Windows 10/11) and PowerShell 7+.
# Everything is per-user: no admin rights required.
[CmdletBinding()]
param(
    # Advanced/testing overrides -- defaults are correct for normal installs.
    [string]$HooksDir = (Join-Path $env:USERPROFILE '.claude\hooks'),
    [string]$SettingsPath = (Join-Path $env:USERPROFILE '.claude\settings.json'),
    [switch]$SkipProtocol,
    [switch]$NoTestToast
)

$ErrorActionPreference = 'Stop'
$Repo = 'petrosalex/claude-code-toast'
$Branch = 'main'
$HookFiles = 'toast-wait.ps1', 'toast-done.ps1', 'toast-clear.ps1', 'toast-focus.ps1', 'toast-focus.vbs'

Write-Host ''
Write-Host '=== claude-code-toast installer ===' -ForegroundColor Cyan

# --- 1. BurntToast module (renders the native toasts) ---
if (Get-Module -ListAvailable BurntToast) {
    Write-Host '[1/5] BurntToast module already installed'
} else {
    Write-Host '[1/5] Installing BurntToast module (CurrentUser scope)...'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    try { Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope CurrentUser | Out-Null } catch {}
    Install-Module -Name BurntToast -Scope CurrentUser -Force
}

# --- 2. Hook scripts ---
New-Item -ItemType Directory -Force $HooksDir | Out-Null
$localHooks = $null
if ($PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot 'hooks\windows\toast-wait.ps1'))) {
    $localHooks = Join-Path $PSScriptRoot 'hooks\windows'
    Write-Host "[2/5] Copying hook scripts from local checkout to $HooksDir"
} else {
    Write-Host "[2/5] Downloading hook scripts from github.com/$Repo to $HooksDir"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}
foreach ($f in $HookFiles) {
    $dest = Join-Path $HooksDir $f
    if ($localHooks) {
        Copy-Item (Join-Path $localHooks $f) $dest -Force
    } else {
        Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/$Repo/$Branch/hooks/windows/$f" -OutFile $dest
    }
}

# --- 3. claude-focus: protocol (click-to-focus) ---
if ($SkipProtocol) {
    Write-Host '[3/5] Skipping protocol registration (-SkipProtocol)'
} else {
    Write-Host '[3/5] Registering claude-focus: protocol (HKCU, no admin needed)'
    $k = 'HKCU:\Software\Classes\claude-focus'
    New-Item -Path "$k\shell\open\command" -Force | Out-Null
    Set-ItemProperty -Path $k -Name '(default)' -Value 'URL:Claude Focus Protocol'
    New-ItemProperty -Path $k -Name 'URL Protocol' -Value '' -PropertyType String -Force | Out-Null
    $vbs = Join-Path $HooksDir 'toast-focus.vbs'
    Set-ItemProperty -Path "$k\shell\open\command" -Name '(default)' -Value "C:\Windows\System32\wscript.exe //B //Nologo `"$vbs`" `"%1`""
}

# --- 4. Merge hooks into Claude Code settings.json ---
Write-Host "[4/5] Wiring hooks into $SettingsPath"
$settings = New-Object PSCustomObject
if (Test-Path $SettingsPath) {
    $raw = Get-Content $SettingsPath -Raw -Encoding UTF8
    if ($raw -and $raw.Trim()) {
        try { $settings = $raw | ConvertFrom-Json }
        catch { throw "Your $SettingsPath is not valid JSON -- fix it first, nothing was changed." }
    }
    $backup = "$SettingsPath.claude-toast-backup-$(Get-Date -Format yyyyMMdd-HHmmss)"
    Copy-Item $SettingsPath $backup
    Write-Host "      (backup saved: $backup)"
} else {
    New-Item -ItemType Directory -Force (Split-Path $SettingsPath) | Out-Null
}

if (-not $settings.PSObject.Properties['hooks']) {
    $settings | Add-Member -NotePropertyName hooks -NotePropertyValue (New-Object PSCustomObject)
}

$hookDefs = @(
    @{ Event = 'Stop';             Script = 'toast-done.ps1'  },
    @{ Event = 'Notification';     Script = 'toast-wait.ps1'  },
    @{ Event = 'UserPromptSubmit'; Script = 'toast-clear.ps1' }
)
foreach ($def in $hookDefs) {
    $cmd = "powershell -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $HooksDir $def.Script)`""
    $ev = $def.Event
    if (-not $settings.hooks.PSObject.Properties[$ev]) {
        $entry = [pscustomobject]@{ type = 'command'; command = $cmd; async = $true; timeout = 30 }
        $group = [pscustomobject]@{ matcher = ''; hooks = @($entry) }
        $settings.hooks | Add-Member -NotePropertyName $ev -NotePropertyValue @($group)
        continue
    }
    # Event already has hooks: update ours in place if present (re-install / moved dir),
    # otherwise append alongside existing hooks without touching them.
    $updated = $false
    foreach ($group in @($settings.hooks.$ev)) {
        foreach ($h in @($group.hooks)) {
            if ($h.command -match [regex]::Escape($def.Script)) {
                $h.command = $cmd
                if ($h.PSObject.Properties['async']) { $h.async = $true } else { $h | Add-Member -NotePropertyName async -NotePropertyValue $true }
                if (-not $h.PSObject.Properties['timeout']) { $h | Add-Member -NotePropertyName timeout -NotePropertyValue 30 }
                $updated = $true
            }
        }
    }
    if (-not $updated) {
        $entry = [pscustomobject]@{ type = 'command'; command = $cmd; async = $true; timeout = 30 }
        $group = [pscustomobject]@{ matcher = ''; hooks = @($entry) }
        $settings.hooks.$ev = @($settings.hooks.$ev) + $group
    }
}

$json = $settings | ConvertTo-Json -Depth 32
[IO.File]::WriteAllText($SettingsPath, $json, (New-Object Text.UTF8Encoding($false)))

# Validate what we wrote: re-parse and make sure all three hooks are reachable.
$check = Get-Content $SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($def in $hookDefs) {
    $found = @($check.hooks.($def.Event)) | ForEach-Object { $_.hooks } | Where-Object { $_.command -match [regex]::Escape($def.Script) }
    if (-not $found) { throw "Settings validation failed for $($def.Event) -- restore the backup and report an issue." }
}

# --- 5. Done: show a real toast as live proof ---
Write-Host '[5/5] Done.'
if (-not $NoTestToast) {
    try {
        Import-Module BurntToast
        $binding = New-BTBinding -Children (New-BTText -Text 'claude-code-toast installed'), (New-BTText -Text 'Your Claude Code notifications will look like this. Click me!')
        $bt = @{
            Visual         = New-BTVisual -BindingGeneric $binding
            Audio          = New-BTAudio -Source 'ms-winsoundevent:Notification.IM'
            Launch         = "https://github.com/$Repo"
            ActivationType = 'Protocol'
        }
        Submit-BTNotification -Content (New-BTContent @bt) -UniqueIdentifier 'cct-install' | Out-Null
    } catch { Write-Host "      (test toast failed: $($_.Exception.Message))" }
}

Write-Host ''
Write-Host 'Installed! Restart any open Claude Code sessions to activate the hooks.' -ForegroundColor Green
Write-Host "Uninstall later with: irm https://raw.githubusercontent.com/$Repo/$Branch/uninstall.ps1 | iex"
Write-Host ''
