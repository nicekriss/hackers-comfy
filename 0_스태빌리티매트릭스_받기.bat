@echo off
chcp 65001 >nul
title ComfyUI Course Env - Stability Matrix
cd /d "%~dp0"
echo.
echo   Stability Matrix Course Version Installer
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install_stability_matrix.ps1"
echo.
echo   Done. This window stays open. Press any key to close.
pause >nul

