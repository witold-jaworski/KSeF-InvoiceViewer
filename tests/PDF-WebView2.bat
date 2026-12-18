@echo off
rem Wsadowa konwersja faktur z tests\data\xmls do PDF za pomoca wbudowanego WebView2 (kompilacja Debug).
rem Argumenty tego pliku (np. -WithHtml, -Configuration Release) sa przekazywane do Test-BatchToPdf.ps1.
rem Wyniki: tests\data\batch_results\ (PDF), tests\data\logs\ (raporty); wyniki poprzedniego przebiegu sa usuwane.
rem Ustawienia konwersji: tests\Config.Test.xml (sekcja <Export>).
rem WebView2 jest uzywany, gdy nie podano htmlToPdfCmd i obok InvoiceViewer.exe nie ma pliku wkhtmltopdf.exe.
setlocal
set "BIN=%~dp0..\InvoiceViewer\bin\Debug"
echo %* | find /i "Release" >nul && set "BIN=%~dp0..\InvoiceViewer\bin\Release"
if exist "%BIN%\wkhtmltopdf.exe" (
    echo BLAD: w folderze %BIN% jest wkhtmltopdf.exe - program uzylby go zamiast WebView2.
    echo Zmien jego nazwe ^(np. na wkhtmltopdfx.exe^) i uruchom ten plik ponownie.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-BatchToPdf.ps1" %*
pause