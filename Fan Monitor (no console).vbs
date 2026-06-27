' Launches Fan Monitor with NO PowerShell/console window.
' Only the app window appears (plus the one-time Administrator prompt).
Option Explicit
Dim sh, fso, dir
Set sh  = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\FanMonitor.ps1""", 0, False
