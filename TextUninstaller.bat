@echo off
chcp 65001 >nul
set PYTHONUTF8=1
cd /d "%~dp0"
"%~dp0Runtime\python.exe" -B "%~dp0text_patch.py" restore
pause
