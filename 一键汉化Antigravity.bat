@echo off
chcp 65001 >nul
setlocal
title Google Antigravity 一键更新并汉化工具

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%update-and-patch.ps1"

if not exist "%PS_SCRIPT%" (
    echo [错误] 未找到核心脚本: "%PS_SCRIPT%"
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
set "EXIT_CODE=%ERRORLEVEL%"

set "NO_PAUSE=0"
for %%A in (%*) do (
    if /I "%%~A"=="-NoPause" set "NO_PAUSE=1"
)

echo.
if "%NO_PAUSE%"=="0" (
    pause
)
exit /b %EXIT_CODE%
