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
exit 0
