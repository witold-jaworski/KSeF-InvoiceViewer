# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Copyright (c) 2023-2026 Witold Jaworski

<#
.SYNOPSIS
    Szybki test wsadowej konwersji faktur XML -> PDF (tryb toPDF programu InvoiceViewer.exe), opcjonalnie także XML -> HTML (toHtml).

.DESCRIPTION
    Sprawdza, czy skompilowany program w trybie wsadowym, na przykładowych fakturach z tests\data\xmls:
      - kończy działanie (w zadanym czasie) z kodem wyjścia 0,
      - tworzy plik PDF dla każdej poprawnej faktury (także dla rozszerzenia pisanego wielkimi literami: Wielkie_litery.XML),
      - zapisuje raport "krok po kroku": *.done dla każdej poprawnej faktury, *.fail dla pliku uszkodzonego (Uszkodzony.xml),
      - pomija pliki innych typów (CZYTAJ.txt; z przełącznikiem SkipBadFiles - także pary *.bad, *.err),
      - nie zostawia tymczasowych plików *.html,
      - nie zmienia plików źródłowych.
    Z przełącznikiem WithHtml uruchamia program drugi raz, z argumentem toHtml, i sprawdza to samo dla plików *.html
    (oraz to, że pliki PDF z pierwszego przebiegu pozostały).
    Z przełącznikiem HtmlOnly uruchamia program tylko raz, z argumentem toHtml (bez konwersji do PDF).
    Pliki szczególne opisuje tests\data\xmls\CZYTAJ.txt.

    Używa konfiguracji tests\Config.Test.xml (jej kopii z podmienionym folderem raportów <stepfiles>).
    Wyniki trafiają do folderu z parametru UseRepository: pliki PDF (i HTML) do podfolderu batch_results\, raporty do logs\<sid>\
    (sid = test-yyyyMMdd-HHmmss, dla toHtml: test-yyyyMMdd-HHmmss-html). Przed testem skrypt usuwa z tych podfolderów
    wyniki poprzednich przebiegów.
    Ustawienia użytkownika (UserSettings.xml) program zapisuje w folderze tymczasowym (argument userSettingsFolder), aby nie
    zależały od nich wyniki testu. Dane WebView2 - w domyślnym folderze (%LocalAppData%\InvoiceViewer), wspólnym ze zwykłymi
    uruchomieniami programu. Folder tymczasowy (%TEMP%\InvoiceViewer.test-...) skrypt zawsze usuwa po teście.

    Konwerter HTML -> PDF wybiera program (por. Html2Pdf\Converter.cs):
      -HtmlToPdfCmd podany          -> zewnętrzny program (np. Html2Pdf.exe),
      wkhtmltopdf.exe obok programu -> wkhtmltopdf,
      w pozostałych przypadkach     -> WebView2 (ukryte okno programu).

.PARAMETER Configuration
    Która kompilacja ma być sprawdzona: Debug (domyślnie) lub Release (InvoiceViewer\bin\<Configuration>\InvoiceViewer.exe).

.PARAMETER UseRepository
    Folder na wyniki testu (podfoldery batch_results\ i logs\ są tworzone, jeżeli ich nie ma). Domyślnie: tests\data
    w folderze projektu - wyniki można wtedy przejrzeć bezpośrednio w projekcie. Ścieżka względna jest liczona od folderu bieżącego.
    Faktury są zawsze czytane z tests\data\xmls.

.PARAMETER WithHtml
    Po przebiegu toPDF uruchom program także z argumentem toHtml (do tego samego folderu batch_results\). Obok każdego pliku PDF
    pozostanie plik HTML, z którego ten PDF powstał.

.PARAMETER HtmlOnly
    Pomiń przebieg toPDF: uruchom program tylko z argumentem toHtml. Wynikiem są same pliki HTML (przełącznik WithHtml
    i parametr HtmlToPdfCmd nie mają wtedy znaczenia).

.PARAMETER HtmlToPdfCmd
    Opcjonalna linia poleceń zewnętrznego konwertera HTML -> PDF (wartość argumentu htmlToPdfCmd programu).

.PARAMETER TimeoutSeconds
    Maksymalny czas działania programu (domyślnie 300 s). Po jego przekroczeniu program jest zamykany, a test - nieudany.

.PARAMETER KeepOutput
    Nie usuwaj przed testem wyników poprzednich przebiegów (z batch_results\ i logs\).

.PARAMETER SkipBadFiles
    Nie przywracaj uszkodzonych plików. Domyślnie skrypt przed testem, dla każdej pary (X.bad, X.err) w tests\data\xmls
    (tak program w trybie interaktywnym zastępuje uszkodzony plik X.xml, gdy konfiguracja ma element <ImportErrorTemplate>),
    usuwa X.err i zmienia nazwę X.bad na X.xml. Z tym przełącznikiem pary pozostają bez zmian, a test sprawdza, czy program
    je pominął (tryb wsadowy z maską "*" przetwarza tylko pliki *.xml): bez raportu i bez pliku wynikowego.

.EXAMPLE
    .\tests\Test-BatchToPdf.ps1
.EXAMPLE
    .\tests\Test-BatchToPdf.ps1 -Configuration Release -WithHtml
.EXAMPLE
    .\tests\Test-BatchToPdf.ps1 -HtmlOnly
.EXAMPLE
    .\tests\Test-BatchToPdf.ps1 -UseRepository $env:TEMP\InvoiceViewer.wyniki
#>
[CmdletBinding()]
param(
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Debug",
    [string]$UseRepository = "",
    [switch]$WithHtml,
    [switch]$HtmlOnly,
    [string]$HtmlToPdfCmd = "",
    [int]$TimeoutSeconds = 300,
    [switch]$KeepOutput,
    [switch]$SkipBadFiles
)

$ErrorActionPreference = "Stop"
$repo   = Split-Path -Parent $PSScriptRoot
$exeDir = Join-Path $repo "InvoiceViewer\bin\$Configuration"
$exe    = Join-Path $exeDir "InvoiceViewer.exe"
$config = Join-Path $repo "tests\Config.Test.xml"
$xmls   = Join-Path $repo "tests\data\xmls"

if (-not (Test-Path $exe)) { throw "Brak programu '$exe' - najpierw skompiluj rozwiązanie (konfiguracja $Configuration)." }

# Folder na wyniki (ścieżka względna - od folderu bieżącego)
if ($UseRepository) { $outRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($UseRepository) }
else                { $outRoot = Join-Path $repo "tests\data" }

# Który konwerter zostanie użyty (tylko do informacji w raporcie):
if ($HtmlOnly)                                           { $converter = "(nieużywany - tylko HTML)" }
elseif ($HtmlToPdfCmd)                                   { $converter = "zewnętrzny: $HtmlToPdfCmd" }
elseif (Test-Path (Join-Path $exeDir "wkhtmltopdf.exe")) { $converter = "wkhtmltopdf.exe" }
else                                                     { $converter = "WebView2" }

# Pary (*.bad, *.err), które program w trybie interaktywnym tworzy z uszkodzonych plików *.xml (por. <ImportErrorTemplate>
# w Config.xml): przywróć oryginalne pliki *.xml, aby test sprawdzał obsługę uszkodzonego pliku (chyba że podano SkipBadFiles)
if (-not $SkipBadFiles) {
    foreach ($bad in @(Get-ChildItem $xmls -File -Filter *.bad)) {
        $err = Join-Path $xmls "$($bad.BaseName).err"
        $xml = Join-Path $xmls "$($bad.BaseName).xml"
        if (-not (Test-Path $err)) { continue }   # nie jest to para utworzona przez program
        if (Test-Path $xml) { throw "Nie można przywrócić '$($bad.Name)': w '$xmls' jest już plik $($bad.BaseName).xml." }
        Remove-Item $err -Force
        Rename-Item $bad.FullName "$($bad.BaseName).xml"
        Write-Host "Przywrócono: $($bad.BaseName).xml (z pary $($bad.Name), $($bad.BaseName).err)"
    }
}

# Dane: przykładowe faktury + pliki szczególne (por. tests\data\xmls\CZYTAJ.txt)
foreach ($name in "Wielkie_litery.XML", "CZYTAJ.txt") {
    if (-not (Test-Path (Join-Path $xmls $name))) { throw "Brak pliku testowego '$xmls\$name'." }
}
if (-not (Test-Path (Join-Path $xmls "Uszkodzony.xml")) -and
    -not ($SkipBadFiles -and (Test-Path (Join-Path $xmls "Uszkodzony.err")))) {
    throw "Brak pliku testowego '$xmls\Uszkodzony.xml'."
}
$inputs       = @(Get-ChildItem $xmls -File)
# Uszkodzony.xml ma dać raport *.fail. Gdy go zastąpiła para (Uszkodzony.bad, Uszkodzony.err) - program ma ją pominąć
# (tryb wsadowy z maską "*" przetwarza tylko pliki *.xml): bez raportu i bez pliku wynikowego
$expectedFail = @($inputs | Where-Object { $_.Name -eq "Uszkodzony.xml" } | ForEach-Object { $_.BaseName })
$expectedOk   = @($inputs | Where-Object { $_.Extension -eq ".xml" -and $expectedFail -notcontains $_.BaseName } | ForEach-Object { $_.BaseName })
$expectedSkip = @($inputs | Where-Object { $_.Extension -eq ".bad" } | ForEach-Object { $_.BaseName })
$snapshot     = ($inputs | ForEach-Object { "$($_.Name)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }) -join "`n"

# Foldery wynikowe: usunięcie wyników poprzednich przebiegów (tylko pliki tych typów, które tworzy program i ten test)
$sid   = "test-" + (Get-Date -Format "yyyyMMdd-HHmmss")
$dst   = Join-Path $outRoot "batch_results"
$logs  = Join-Path $outRoot "logs"
New-Item -ItemType Directory -Force $dst, $logs | Out-Null
if (-not $KeepOutput) {
    try {
        Get-ChildItem $dst -File | Where-Object { ".pdf", ".html" -contains $_.Extension } | Remove-Item -Force
        Get-ChildItem $logs -Directory -Filter "test-*" | Remove-Item -Recurse -Force
        Get-ChildItem $logs -File | Where-Object { ".done", ".fail" -contains $_.Extension } | Remove-Item -Force
    } catch {
        throw "Nie udało się usunąć wyników poprzedniego przebiegu z '$outRoot' (czy jakiś plik jest otwarty?): $($_.Exception.Message)"
    }
}

# Folder tymczasowy: kopia konfiguracji (z <stepfiles> = nasz folder logs\) i ustawienia użytkownika.
# Ścieżki względne w konfiguracji program liczy od swojego folderu, więc w kopii pozostają poprawne.
# (Danych WebView2 tu nie umieszczamy: zostawałoby po każdym przebiegu kilkadziesiąt MB, a procesy msedgewebview2.exe
# blokują ten folder jeszcze przez chwilę po zakończeniu programu)
$work = Join-Path ([IO.Path]::GetTempPath()) "InvoiceViewer.$sid"
New-Item -ItemType Directory -Force (Join-Path $work "user") | Out-Null

# Usuwa folder tymczasowy; gdy coś go jeszcze blokuje - ponawia próbę przez kilka sekund, a na koniec ostrzega
function Remove-WorkFolder {
    for ($i = 0; $i -lt 20 -and (Test-Path $work); $i++) {
        try { Remove-Item $work -Recurse -Force -ErrorAction Stop }
        catch { Start-Sleep -Milliseconds 500 }
    }
    if (Test-Path $work) { Write-Warning "Nie udało się usunąć folderu tymczasowego $work" }
}
$cfg = New-Object Xml.XmlDocument
$cfg.PreserveWhitespace = $true
$cfg.Load($config)
$cfg.SelectSingleNode("/config/stepfiles").InnerText = "$logs\"
$workConfig = Join-Path $work "Config.Test.xml"
$cfg.Save($workConfig)


# Uruchamia program w trybie wsadowym (toPDF albo toHtml) i sprawdza wyniki.
# Argumenty:
#   verb:     "toPDF" lub "toHtml"
#   runSid:   identyfikator przebiegu (= nazwa podfolderu w logs\ na raporty "krok po kroku")
# Zwraca listę błędów (pustą, gdy wszystko jest w porządku)
function Invoke-Batch([string]$verb, [string]$runSid) {
    $ext   = if ($verb -eq "toHtml") { "html" } else { "pdf" }
    $steps = Join-Path $logs $runSid
    New-Item -ItemType Directory -Force $steps | Out-Null

    $arguments = @("mode", "viewer", "config", $workConfig, "sid", $runSid, "srcDir", "$xmls\", "dstDir", "$dst\",
                   "userSettingsFolder", (Join-Path $work "user"))
    if ($HtmlToPdfCmd -and $verb -eq "toPDF") { $arguments += @("htmlToPdfCmd", $HtmlToPdfCmd) }
    $arguments += @($verb, "*")
    $quoted = ($arguments | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join " "

    $watch = [Diagnostics.Stopwatch]::StartNew()
    $proc = Start-Process -FilePath $exe -ArgumentList $quoted -PassThru
    $finished = $proc.WaitForExit($TimeoutSeconds * 1000)
    $watch.Stop()

    $errors = New-Object Collections.Generic.List[string]
    if (-not $finished) {
        $proc.Kill()
        $errors.Add("${verb}: program nie zakończył działania w ciągu $TimeoutSeconds s (zamknięty przez test).")
    } elseif ($proc.ExitCode -ne 0) {
        $errors.Add("${verb}: kod wyjścia programu $($proc.ExitCode) (oczekiwany: 0)")
    }

    foreach ($name in $expectedOk) {
        $file = Join-Path $dst "$name.$ext"
        if (-not (Test-Path $file)) { $errors.Add("Brak pliku $name.$ext") }
        elseif ($ext -eq "pdf") {
            $bytes = [IO.File]::ReadAllBytes($file)
            $tail = [Text.Encoding]::ASCII.GetString($bytes, [Math]::Max(0, $bytes.Length - 1024), [Math]::Min(1024, $bytes.Length))
            if ($bytes.Length -lt 1024 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 5) -ne "%PDF-" -or -not $tail.Contains("%%EOF")) {
                $errors.Add("Plik $name.pdf nie jest poprawnym PDF ($($bytes.Length) B)")
            }
        }
        elseif ((Get-Item $file).Length -lt 1024) { $errors.Add("Plik $name.html jest za krótki ($((Get-Item $file).Length) B)") }
        if (-not (Test-Path (Join-Path $steps "$name.done"))) { $errors.Add("${verb}: brak raportu $name.done") }
    }
    foreach ($name in $expectedFail) {
        if (-not (Test-Path (Join-Path $steps "$name.fail"))) { $errors.Add("${verb}: brak raportu $name.fail") }
        if (Test-Path (Join-Path $dst "$name.$ext"))           { $errors.Add("Niepotrzebny plik $name.$ext (faktura jest uszkodzona)") }
    }
    foreach ($f in @(Get-ChildItem $steps -Filter *.fail | Where-Object { $expectedFail -notcontains $_.BaseName })) {
        $errors.Add("${verb}: nieoczekiwany raport $($f.Name): " + ((Get-Content $f.FullName -Encoding Default) -join " "))
    }
    foreach ($name in $expectedSkip) {
        if (Get-ChildItem $steps -Filter "$name.*") { $errors.Add("${verb}: para $name.bad, $name.err nie została pominięta (jest raport)") }
        if (Test-Path (Join-Path $dst "$name.$ext")) { $errors.Add("${verb}: para $name.bad, $name.err nie została pominięta (powstał $name.$ext)") }
    }
    if (Get-ChildItem $steps -Filter "CZYTAJ.*")   { $errors.Add("${verb}: plik CZYTAJ.txt nie został pominięty") }
    if (Test-Path (Join-Path $dst "CZYTAJ.$ext"))  { $errors.Add("${verb}: plik CZYTAJ.txt nie został pominięty (powstał CZYTAJ.$ext)") }
    if ($verb -eq "toPDF") {
        $html = @(Get-ChildItem $dst -Filter *.html)
        if ($html.Count -gt 0) { $errors.Add("Pozostały tymczasowe pliki HTML: $($html.Count)") }
    }

    Write-Host ("{0,-7}    {1:N1} s, kod wyjścia: {2}; {3} *.{4}, {5} *.done, {6} *.fail" -f $verb, $watch.Elapsed.TotalSeconds,
                $(if ($finished) { $proc.ExitCode } else { "-" }), @(Get-ChildItem $dst -Filter "*.$ext").Count, $ext,
                @(Get-ChildItem $steps -Filter *.done).Count, @(Get-ChildItem $steps -Filter *.fail).Count)
    Write-Host "           raporty: $steps"
    return ,$errors
}

Write-Host "Program:   $exe"
Write-Host "Konwerter: $converter"
Write-Host "Faktury:   $($expectedOk.Count) poprawnych (w tym Wielkie_litery.XML), $($expectedFail.Count) uszkodzonych (Uszkodzony.xml) + CZYTAJ.txt"
Write-Host "Wyniki:    $dst"

$errors = New-Object Collections.Generic.List[string]
try {
    if ($HtmlOnly) {
        $errors.AddRange((Invoke-Batch "toHtml" "$sid-html"))
    } else {
        $errors.AddRange((Invoke-Batch "toPDF" $sid))
    }
    if ($WithHtml -and -not $HtmlOnly) {
        # Drugi przebieg do tego samego folderu: toHtml usuwa tam tylko poprzednie pliki *.html, więc pliki PDF pozostają
        $errors.AddRange((Invoke-Batch "toHtml" "$sid-html"))
        foreach ($name in $expectedOk) {
            if (-not (Test-Path (Join-Path $dst "$name.pdf"))) { $errors.Add("toHtml: usunięty plik $name.pdf (z przebiegu toPDF)") }
        }
    }
    $after = (Get-ChildItem $xmls -File | ForEach-Object { "$($_.Name)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }) -join "`n"
    if ($after -ne $snapshot) { $errors.Add("Program zmienił zawartość folderu źródłowego $xmls") }
} finally {
    Remove-WorkFolder   # także wtedy, gdy test został przerwany (Ctrl+C) lub wystąpił nieoczekiwany błąd
}

if ($errors.Count -eq 0) {
    Write-Host "TEST UDANY" -ForegroundColor Green
    exit 0
} else {
    $errors | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    Write-Host "TEST NIEUDANY ($($errors.Count) błędów)" -ForegroundColor Red
    exit 1
}
