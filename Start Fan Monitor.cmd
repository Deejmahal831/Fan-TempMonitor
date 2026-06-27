@echo off
REM Launches the Fan Monitor app. It will prompt for Administrator rights (needed to read sensors).
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0FanMonitor.ps1"
