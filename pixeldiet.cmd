@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0pixeldiet.ps1" %*
if "%~1"=="" pause
