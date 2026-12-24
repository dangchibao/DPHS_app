@echo off
setlocal
cd /d "%~dp0"
echo Dang mo Web Dong phuc Ngoc Thanh...
pwsh.exe -NoLogo -NoProfile -File "%~dp0scripts\qa-web.ps1"
if errorlevel 1 (
  echo Khong the mo Web. Kiem tra thong bao o tren.
  if /i not "%~1"=="--check" pause
  exit /b 1
)
if /i not "%~1"=="--check" start "" "http://localhost:8080/"
exit /b 0
