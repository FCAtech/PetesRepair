@echo off
setlocal
set "SCRIPT=%~dp0GenericRepair.ps1"
if not exist "%SCRIPT%" (
  echo GenericRepair.ps1 was not found next to this launcher.
  echo The repair script deletes itself after a completed run. Copy it back before running again.
  pause
  exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
