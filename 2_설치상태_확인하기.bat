@echo off
chcp 65001 >nul
title ComfyUI Course Env - Verify
cd /d "%~dp0"
echo.
echo   ComfyUI Course Environment - Verify
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\verify_course_env.ps1"
echo.
echo   Done. Press any key to close.
pause >nul
