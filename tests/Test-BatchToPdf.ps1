# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Copyright (c) 2023-2026 Witold Jaworski

<#
.SYNOPSIS
    Szybki test wsadowej konwersji faktur XML -> PDF (tryb toPDF programu InvoiceViewer.exe).

.DESCRIPTION
    Sprawdza, czy skompilowany program w trybie wsadowym, na przykładowych fakturach z TestData\invoices\xmls:
      - kończy działanie (w zadanym czasie),
      - tworzy plik PDF dla każdej poprawnej faktury (także dla rozszerzenia pisanego wielkimi literami: *.XML),
      - zapisuje raport "krok po kroku": *.done dla każdej poprawnej faktury, *.fail dla pliku uszkodzonego,
      - pomija pliki innych typów (Thumbs.db),
      - nie zostawia tymczasowych plików *.html.
    Używa konfiguracji TestData\Config.Test.xml. Faktury są kopiowane do folderu tymczasowego (argument srcDir),
    a pliki PDF powstają w innym folderze tymczasowym (dstDir). Program nie zapisuje niczego w profilu użytkownika
    (argumenty userSettingsFolder i localUserDataFolder też wskazują na folder tymczasowy).

    Konwerter HTML -> PDF wybiera program (por. Html2Pdf\Converter.cs):
      -HtmlToPdfCmd podany          -> zewnętrzny program (np. Html2Pdf.exe),
      wkhtmltopdf.exe obok programu -> wkhtmltopdf,
      w pozostałych przypadkach     -> WebView2 (ukryte okno programu).

.PARAMETER Configuration
    Która kompilacja ma być sprawdzona: Debug (domyślnie) lub Release (InvoiceViewer\bin\<Configuration>\InvoiceViewer.exe).

.PARAMETER HtmlToPdfCmd
    Opcjonalna linia poleceń zewnętrznego konwertera HTML -> PDF (wartość argumentu htmlToPdfCmd programu).

.PARAMETER TimeoutSeconds
    Maksymalny czas działania programu (domyślnie 300 s). Po jego przekroczeniu program jest zamykany, a test - nieudany.

.PARAMETER KeepOutput
    Nie usuwaj folderu tymczasowego z wynikami (do obejrzenia plików PDF i raportów).

.EXAMPLE
    .\tests\Test-BatchToPdf.ps1
.EXAMPLE
    .\tests\Test-BatchToPdf.ps1 -Configuration Release -KeepOutput
#>
[CmdletBinding()]
param(
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Debug",
    [string]$HtmlToPdfCmd = "",
    [int]$TimeoutSeconds = 300,
    [switch]$KeepOutput
)

$ErrorActionPreference = "Stop"
$repo     = Split-Path -Parent $PSScriptRoot
$exeDir   = Join-Path $repo "InvoiceViewer\bin\$Configuration"
$exe      = Join-Path $exeDir "InvoiceViewer.exe"
$config   = Join-Path $repo "TestData\Config.Test.xml"
$xmls     = Join-Path $repo "TestData\invoices\xmls"
$stepRoot = Join-Path $repo "TestData\invoices\logs"   # = <stepfiles> z Config.Test.xml

if (-not (Test-Path $exe)) { throw "Brak programu '$exe' - najpierw skompiluj rozwiązanie (konfiguracja $Configuration)." }

# Który konwerter zostanie użyty (tylko do informacji w raporcie):
if ($HtmlToPdfCmd)                                  { $converter = "zewnętrzny: $HtmlToPdfCmd" }
elseif (Test-Path (Join-Path $exeDir "wkhtmltopdf.exe")) { $converter = "wkhtmltopdf.exe" }
else                                                { $converter = "WebView2" }

# Przygotowanie folderów tymczasowych
$sid  = "test-" + (Get-Date -Format "yyyyMMdd-HHmmss")
$work = Join-Path ([IO.Path]::GetTempPath()) "InvoiceViewer.$sid"
$src  = Join-Path $work "xmls"
$dst  = Join-Path $work "pdfs"
$steps = Join-Path $stepRoot $sid
New-Item -ItemType Directory -Force $src, $dst, (Join-Path $work "user"), (Join-Path $work "webview2"), $steps | Out-Null

# Dane: przykładowe faktury + przypadki szczególne
$invoices = @(Get-ChildItem $xmls -Filter *.xml)
$invoices | Copy-Item -Destination $src
Copy-Item $invoices[0].FullName (Join-Path $src "Wielkie_litery.XML")               # rozszerzenie wielkimi literami: ma być przetworzone
Set-Content (Join-Path $src "Uszkodzony.xml") '<?xml version="1.0"?><Faktura><Brak' # błąd składni XML: ma być *.fail
Set-Content (Join-Path $src "Thumbs.db") "x"                                        # inny typ pliku: ma być pominięty
$expectedOk   = @($invoices | ForEach-Object { $_.BaseName }) + "Wielkie_litery"
$expectedFail = @("Uszkodzony")

# Uruchomienie programu
$arguments = @("mode", "viewer", "config", $config, "sid", $sid, "srcDir", "$src\", "dstDir", "$dst\",
               "userSettingsFolder", (Join-Path $work "user"), "localUserDataFolder", (Join-Path $work "webview2"))
if ($HtmlToPdfCmd) { $arguments += @("htmlToPdfCmd", $HtmlToPdfCmd) }
$arguments += @("toPDF", "*")
$quoted = ($arguments | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join " "

Write-Host "Program:   $exe"
Write-Host "Konwerter: $converter"
Write-Host "Faktury:   $($invoices.Count) + przypadki szczególne (Wielkie_litery.XML, Uszkodzony.xml, Thumbs.db)"

$watch = [Diagnostics.Stopwatch]::StartNew()
$proc = Start-Process -FilePath $exe -ArgumentList $quoted -PassThru
$finished = $proc.WaitForExit($TimeoutSeconds * 1000)
$watch.Stop()

# Sprawdzenie wyników
$errors = New-Object Collections.Generic.List[string]
if (-not $finished) {
    $proc.Kill()
    $errors.Add("Program nie zakończył działania w ciągu $TimeoutSeconds s (zamknięty przez test).")
}

foreach ($name in $expectedOk) {
    $pdf = Join-Path $dst "$name.pdf"
    if (-not (Test-Path $pdf)) { $errors.Add("Brak pliku $name.pdf"); continue }
    $bytes = [IO.File]::ReadAllBytes($pdf)
    $tail = [Text.Encoding]::ASCII.GetString($bytes, [Math]::Max(0, $bytes.Length - 1024), [Math]::Min(1024, $bytes.Length))
    if ($bytes.Length -lt 1024 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 5) -ne "%PDF-" -or -not $tail.Contains("%%EOF")) {
        $errors.Add("Plik $name.pdf nie jest poprawnym PDF ($($bytes.Length) B)")
    }
    if (-not (Test-Path (Join-Path $steps "$name.done"))) { $errors.Add("Brak raportu $name.done") }
}
foreach ($name in $expectedFail) {
    if (-not (Test-Path (Join-Path $steps "$name.fail"))) { $errors.Add("Brak raportu $name.fail") }
    if (Test-Path (Join-Path $dst "$name.pdf"))           { $errors.Add("Niepotrzebny plik $name.pdf (faktura jest uszkodzona)") }
}
$unexpected = @(Get-ChildItem $steps -Filter *.fail | Where-Object { $expectedFail -notcontains $_.BaseName })
foreach ($f in $unexpected) {
    $errors.Add("Nieoczekiwany raport $($f.Name): " + ((Get-Content $f.FullName -Encoding Default) -join " "))
}
if (Get-ChildItem $steps -Filter "Thumbs.*") { $errors.Add("Plik Thumbs.db nie został pominięty") }
$html = @(Get-ChildItem $dst -Filter *.html)
if ($html.Count -gt 0) { $errors.Add("Pozostały tymczasowe pliki HTML: $($html.Count)") }

# Raport
$pdfCount = @(Get-ChildItem $dst -Filter *.pdf).Count
Write-Host ("Czas:      {0:N1} s, kod wyjścia: {1}" -f $watch.Elapsed.TotalSeconds, $(if ($finished) { $proc.ExitCode } else { "-" }))
Write-Host "Wynik:     $pdfCount PDF, $(@(Get-ChildItem $steps -Filter *.done).Count) *.done, $(@(Get-ChildItem $steps -Filter *.fail).Count) *.fail"

if ($KeepOutput) {
    Write-Host "Pliki PDF: $dst"
    Write-Host "Raporty:   $steps"
} else {
    Remove-Item $work, $steps -Recurse -Force -ErrorAction SilentlyContinue
}

if ($errors.Count -eq 0) {
    Write-Host "TEST UDANY" -ForegroundColor Green
    exit 0
} else {
    $errors | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    Write-Host "TEST NIEUDANY ($($errors.Count) błędów)" -ForegroundColor Red
    exit 1
}
