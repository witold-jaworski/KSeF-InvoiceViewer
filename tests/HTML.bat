@echo off
rem Wsadowa konwersja faktur z tests\data\xmls tylko do HTML (argument toHtml programu), bez plikow PDF.
rem Argumenty tego pliku (np. -Configuration Release, -KeepOutput) sa przekazywane do Test-BatchToPdf.ps1.
rem Wyniki: tests\data\batch_results\ (HTML), tests\data\logs\ (raporty); wyniki poprzedniego przebiegu (takze PDF) sa usuwane,
rem chyba ze podano -KeepOutput.
rem Ustawienia konwersji: tests\Config.Test.xml.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-BatchToPdf.ps1" -HtmlOnly %*
pause
