' Shim: runs toast-focus.ps1 hidden (no console window flash) when a toast is clicked.
' Resolves the script path from its own location, so no paths are hardcoded.
If WScript.Arguments.Count > 0 Then
    uri = WScript.Arguments(0)
    dir = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
    Set sh = CreateObject("WScript.Shell")
    sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\toast-focus.ps1"" """ & uri & """", 0, False
End If
