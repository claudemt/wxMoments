@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title wxMoments Setup
chcp 65001 >nul
echo.
echo   Installing dependencies...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\bootstrap.ps1" -Install
if errorlevel 1 (
  echo.
  echo   Installation failed. Read the message above.
  echo.
  pause
  exit /b 1
)
echo.
echo   Done. Double-click start.bat to launch.
echo.
timeout /t 4 >nul
exit /b 0
