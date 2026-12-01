@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title wxMoments
chcp 65001 >nul
echo.
echo   Starting local server...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\serve.ps1"
set "CODE=%ERRORLEVEL%"
echo.
if not "%CODE%"=="0" echo   Server exited with code %CODE%. Read the message above.
echo   This window stays open. Press any key to close.
pause >nul
exit /b %CODE%
