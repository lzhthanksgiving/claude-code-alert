@echo off
set "PLUGIN_DIR=%~dp0"
powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -File "%PLUGIN_DIR%scripts\gui.ps1"
