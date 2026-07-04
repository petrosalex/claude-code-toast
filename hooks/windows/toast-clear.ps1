# UserPromptSubmit hook: the user replied -- remove this session's toasts
# (the looping "needs you" alarm and the "response ready" toast).
# IMPORTANT: no stdout here -- for UserPromptSubmit, stdout is injected into model context.
$reader = New-Object IO.StreamReader([Console]::OpenStandardInput(), [Text.Encoding]::UTF8)
$json = $reader.ReadToEnd()

$sid = 'manual'
try {
    $data = $json | ConvertFrom-Json
    if ($data.session_id) { $sid = $data.session_id }
} catch {}

Import-Module BurntToast -ErrorAction Stop
Remove-BTNotification -UniqueIdentifier "cw-$sid" | Out-Null
Remove-BTNotification -UniqueIdentifier "done-$sid" | Out-Null

# --- optional Telegram cleanup: the user replied, delete this session's bot messages ---
try {
    $tgCfg = Join-Path $env:USERPROFILE '.claude\toast-telegram.json'
    if (Test-Path $tgCfg) {
        $tg = Get-Content $tgCfg -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($tg.bot_token -and $tg.chat_id -and $tg.delete_on_reply -ne $false) {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            foreach ($kind in 'cw', 'done') {
                $idFile = Join-Path $env:TEMP "claude-toast-tg-$kind-$sid"
                if (Test-Path $idFile) {
                    $old = (Get-Content $idFile -Raw).Trim()
                    if ($old -match '^\d+$') {
                        $db = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -Compress @{ chat_id = $tg.chat_id; message_id = [long]$old }))
                        try { Invoke-RestMethod -Method Post -Uri "https://api.telegram.org/bot$($tg.bot_token)/deleteMessage" -ContentType 'application/json; charset=utf-8' -Body $db -TimeoutSec 5 | Out-Null } catch {}
                    }
                    Remove-Item $idFile -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }
} catch {}
exit 0
