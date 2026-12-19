@echo off
rem Kompilacja testowa: Publish-Release.ps1 -DryRun (instrukcja PDF, kompilacja, podpis, plik ZIP w folderze Builds, bez publikacji na GitHub).
rem Dodatkowe argumenty, np. -NoSign, przekazywane do skryptu.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Publish-Release.ps1" -DryRun %*
pause
