@echo off
rem One command for Fashion Search on Windows: double-click this file, or run start.cmd.
rem It runs start.ps1 without needing PowerShell's script policy changed; options are passed on,
rem for example: start.cmd -NoTryOn   or   start.cmd -Port 9000
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" %*
rem Keep the window open on errors when it was started by double-clicking.
if errorlevel 1 pause
