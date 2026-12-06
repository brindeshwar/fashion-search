@echo off
rem Launch Fashion Search: double-click this file, or run start.cmd. It never downloads or updates
rem anything; for that, run setup.cmd. Options are passed on, for example: start.cmd -Port 9000
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" %*
rem Keep the window open on errors when it was started by double-clicking.
if errorlevel 1 pause
