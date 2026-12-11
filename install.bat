@echo off
chcp 65001 >nul
echo ======================================================
echo   Apex Auditor v2.3.0 — 一键全平台 Agent 安装器
echo ======================================================
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
echo.
pause
