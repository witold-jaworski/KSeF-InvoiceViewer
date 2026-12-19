@echo off
rem Otwiera program z przykladowymi fakturami z folderu Dane (konfiguracja: Program\Config.xml).
rem "start" nie czeka na zamkniecie programu, wiec okno konsoli od razu znika.
start "" "%~dp0Program\InvoiceViewer.exe" mode editor
