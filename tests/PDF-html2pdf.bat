@echo off
rem Wsadowa konwersja faktur z tests\data\xmls do PDF za pomoca html2pdf.exe, w trybie responsywnym stdin.
rem Argumenty tego pliku (np. -WithHtml, -Configuration Release) sa przekazywane do Test-BatchToPdf.ps1.
rem Wyniki: tests\data\batch_results\ (PDF), tests\data\logs\ (raporty); wyniki poprzedniego przebiegu sa usuwane.
rem Ustawienia konwersji: tests\Config.Test.xml (sekcja <Export>).
rem Ustawienia konwertera: kontener <html2pdf> w Config.Test.xml (oraz plik Config.xml w folderze html2pdf.exe).
rem Sciezke do programu mozna zmienic ponizej:
setlocal
set "CONVERTER=%USERPROFILE%\source\repos\Html2Pdf\Html2Pdf\bin\Release\Html2Pdf.exe"
if not exist "%CONVERTER%" (
    echo BLAD: nie ma programu %CONVERTER%
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-BatchToPdf.ps1" -HtmlToPdfCmd "%CONVERTER%" %*
pause