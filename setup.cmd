@echo off
rem Install or update Fashion Search (first install, or after a git pull). start.cmd only launches.
rem Options are passed on, for example: setup.cmd -NoTryOn
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" -Setup %*
rem Keep the window open so the result can be read when it was started by double-clicking.
pause
