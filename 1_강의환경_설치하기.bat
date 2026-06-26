@echo off
chcp 65001 >nul
title ComfyUI Course Env - Install
cd /d "%~dp0"
echo.
echo   ComfyUI Course Environment - Custom Node Installer
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install_course_custom_nodes.ps1"
echo.
echo   Done. This window stays open. Press any key to close.
pause >nul
