@echo off
rem Publikacja wydania programu na GitHub (opis: Publish-Release.ps1). Argumenty, np. -DryRun, przekazywane do skryptu.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Publish-Release.ps1" %*
pause
