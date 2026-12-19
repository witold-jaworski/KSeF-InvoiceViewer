# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Copyright (c) 2023-2026 Witold Jaworski

<#
.SYNOPSIS
	Buduje wersję Release programu InvoiceViewer, pakuje ją do pliku ZIP i publikuje jako wydanie (Release) na GitHub.

.DESCRIPTION
	Kroki:
	1. Kontrola: gałąź main, brak niezatwierdzonych zmian, main zgodny z origin/main, brak znacznika (tag) dla tej wersji,
	   dostępny i zalogowany GitHub CLI (gh). Numer wersji z AssemblyFileVersion, opis zmian z "InvoiceViewer/Spis zmian.txt"
	   (tylko pierwsze wydanie ma stały, jednozdaniowy opis).
	2. Instrukcja użytkownika: w folderze dokumentu Word ($ManualDoc) nie może być pliku update.docm (zmian czekających na przegląd),
	   a dokument nie może być otwarty ani zawierać niezatwierdzonych zmian z trybu recenzji. Eksport *.doc do docs/Invoice Viewer.pdf
	   (z nadpisaniem). Eksport jest pomijany, gdy *.doc nie zmienił się od ostatniego commitu tego pliku PDF.
	3. Kompilacja Release do folderu InvoiceViewer/bin/Release, usuwanego przed kompilacją (aby nie zabrać starych plików).
	4. Podpis cyfrowy pliku InvoiceViewer.exe skryptem $SignScript (z jednym argumentem: ścieżką pliku) i kontrola podpisu.
	5. Plik publishing/Builds/KSeF-InvoiceViewer-<wersja>.zip (istniejący jest zastępowany), gotowy do użycia po rozpakowaniu:
	     Program\  - program, Labels.xml, Config.xml (ze ścieżkami dostosowanymi do tego układu folderów), WkhtmlFix.css
	     XSLT\, XSD\ - arkusze wizualizacji i schematy
	     Dane\     - 25 przykładowych faktur FA(3) (xmls\, pdfs\) i pusty folder logs\
	     Invoice Viewer.bat - otwiera program z przykładowymi fakturami (kopia z publishing/package)
	     Invoice Viewer.pdf, Spis zmian.txt, LICENSE.txt, THIRD-PARTY-NOTICES.txt, WebView2-NOTICE.txt
	6. Po potwierdzeniu: commit i push docs/Invoice Viewer.pdf (gdy się zmienił), przeniesienie pliku ZIP do publishing/Releases,
	   znacznik v<wersja> (wysłany do origin) i wydanie na GitHub z plikiem ZIP.
	W folderze Releases zostają tylko opublikowane pliki ZIP, jako archiwum. Folder Builds zawiera wyniki -DryRun (TestBuild.bat),
	a także opis wydania (notes.md), gdy nie powiodło się jego utworzenie. Oba foldery są pomijane przez Git (.gitignore).
	Skrypt leży w podfolderze publishing repozytorium i może być uruchamiany z dowolnego folderu.

.PARAMETER DryRun
	Tylko kroki 1-5 (bez kontroli gh i publikacji). Pozwala sprawdzić wynik przed publikacją.
	Niespełnione warunki z kroków 1 i 2 (i brak skryptu podpisu) są wtedy tylko ostrzeżeniami. Instrukcja jest eksportowana
	do folderu Builds (docs/Invoice Viewer.pdf się nie zmienia). Plik ZIP pozostaje w folderze Builds.

.PARAMETER NoSign
	Pomiń podpis InvoiceViewer.exe (krok 4). Dozwolone tylko razem z -DryRun.

.PARAMETER Yes
	Nie pytaj o potwierdzenie przed publikacją (krok 6).

.EXAMPLE
	.\Publish-Release.ps1 -DryRun
	.\Publish-Release.ps1 -DryRun -NoSign
	.\Publish-Release.ps1
#>
[CmdletBinding()]
param(
	[switch]$DryRun,
	[switch]$NoSign,
	[switch]$Yes
)

$ErrorActionPreference = 'Stop'
#Skrypt podpisu pliku *.exe (argument: ścieżka pliku). Dysk U: jest utworzony poleceniem subst.
$SignScript = 'U:\Documents\ZigZak\Inne\Code Signing\DigiCert\sign.bat'
#Źródłowy dokument Word z instrukcją użytkownika
$ManualDoc = 'U:\Documents\ZigZak\KSeF\Invoice Viewer\KSeF Invoice Viewer.doc'
#Limit czasu eksportu instrukcji do PDF (s); zwykle trwa kilka sekund
$ManualTimeout = 120
$manualRepoPath = 'docs/Invoice Viewer.pdf'
$repoRoot = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $PSScriptRoot 'Releases'
$workDir = Join-Path $PSScriptRoot 'Builds'
$packageDir = Join-Path $workDir 'package'
$notesFile = Join-Path $workDir 'notes.md'
Set-Location -LiteralPath $repoRoot

#Usuwa plik lub folder (z zawartością), jeżeli istnieje
#Argumenty:
#	path: pełna ścieżka
function Remove-IfExists([string]$path) {
	if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
}

#Przerywa skrypt z komunikatem błędu
#Argumenty:
#	message: opis błędu
function Stop-Release([string]$message) {
	Write-Host "BŁĄD: $message" -ForegroundColor Red
	exit 1
}

#Zgłasza niespełniony warunek publikacji: w trybie -DryRun jako ostrzeżenie, w przeciwnym razie jako błąd (Stop-Release)
#Argumenty:
#	message: opis niespełnionego warunku
function Stop-OrWarn([string]$message) {
	if ($DryRun) { Write-Host "UWAGA: $message" -ForegroundColor Yellow }
	else { Stop-Release $message }
}

#Wypisuje nagłówek kolejnego kroku
#Argumenty:
#	text: nazwa kroku
function Write-Step([string]$text) {
	Write-Host ""
	Write-Host "== $text" -ForegroundColor Cyan
}

#Uruchamia git i zwraca jego wynik; przerywa skrypt, gdy git zgłosi błąd
#Argumenty:
#	gitArgs: argumenty polecenia git
function Invoke-Git([string[]]$gitArgs) {
	$out = & git @gitArgs
	if ($LASTEXITCODE -ne 0) { Stop-Release "polecenie 'git $($gitArgs -join ' ')' zakończyło się błędem." }
	return $out
}

#Zwraca ścieżkę do MSBuild.exe (przez vswhere, a gdy go brak: domyślna ścieżka VS 2022 Community)
function Get-MSBuild {
	$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
	if (Test-Path -LiteralPath $vswhere) {
		$path = & $vswhere -latest -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
		if ($path) { return $path }
	}
	$path = 'C:\Program Files\Microsoft Visual Studio\2022\Community\MSBuild\Current\Bin\MSBuild.exe'
	if (Test-Path -LiteralPath $path) { return $path }
	Stop-Release 'nie znaleziono MSBuild.exe (Visual Studio 2022).'
}

#Zwraca numer wersji z AssemblyFileVersion (AssemblyVersion ma numer kompilacji "*")
function Get-Version {
	$text = Get-Content -LiteralPath 'InvoiceViewer\Properties\AssemblyInfo.cs' -Raw -Encoding UTF8
	$m = [regex]::Match($text, '(?m)^\[assembly:\s*AssemblyFileVersion\("(\d+\.\d+\.\d+)"\)\]')
	if (-not $m.Success) { Stop-Release 'nie znaleziono AssemblyFileVersion (w postaci "x.y.z") w InvoiceViewer\Properties\AssemblyInfo.cs.' }
	return $m.Groups[1].Value
}

#Zwraca opis wersji z pliku "Spis zmian.txt": linie po "wersja programu: <wersja>" do następnego wpisu
#Argumenty:
#	version: numer wersji
function Get-ReleaseNotes([string]$version) {
	$lines = [IO.File]::ReadAllLines((Join-Path $repoRoot 'InvoiceViewer\Spis zmian.txt'), [Text.Encoding]::UTF8)
	$header = '^wersja programu:?\s*' + [regex]::Escape($version) + '\s*$'
	$start = -1
	for ($i = 0; $i -lt $lines.Length; $i++) { if ($lines[$i] -match $header) { $start = $i; break } }
	if ($start -lt 0) { Stop-Release "w pliku 'Spis zmian.txt' nie ma wpisu 'wersja programu: $version'." }
	$notes = New-Object System.Collections.Generic.List[string]
	for ($i = $start + 1; $i -lt $lines.Length; $i++) {
		#Następny wpis zaczyna się od daty (rrrr-mm-dd) po pustej linii
		if ($lines[$i] -match '^\d{4}-\d{2}-\d{2}:?\s*$' -and $lines[$i - 1].Trim() -eq '') { break }
		$notes.Add($lines[$i])
	}
	$text = ($notes -join "`n").Trim()
	if ($text -eq '') { Stop-Release "wpis wersji $version w pliku 'Spis zmian.txt' jest pusty." }
	return $text
}

#Zwraca treść opisu wydania na GitHub (Markdown)
#Argumenty:
#	notes: opis wersji ze "Spis zmian.txt" (por. Get-ReleaseNotes)
#	isFirst: $true dla pierwszego wydania: nie ma poprzedniej wersji, więc opis zmian nic by użytkownikowi nie mówił
function Get-ReleaseBody([string]$notes, [bool]$isFirst) {
	if ($isFirst) { return 'Pierwsza wersja udostępniona publicznie.' }
	#Znaki specjalne Markdown są poprzedzane "\" (inaczej np. nazwy elementów <Arguments> zniknęłyby z opisu jako znaczniki HTML)
	return "**Aktualizacja:** pakiet zawiera przykładowy plik ``Program\Config.xml``. Nie nadpisuj nim własnej konfiguracji.`n`n" +
		[regex]::Replace($notes, '[\\*_<>\[\]`~]', '\$0')
}

#Eksportuje dokument Word do PDF (zakładki z nagłówków, jakość do druku). Word pracuje w osobnym procesie (Start-Job)
#z limitem czasu $ManualTimeout: ukryty Word, który się zawiesił, zatrzymałby skrypt na zawsze.
#Argumenty:
#	docPath: pełna ścieżka dokumentu
#	pdfPath: pełna ścieżka wynikowego pliku PDF (istniejący zostanie zastąpiony)
function Export-Manual([string]$docPath, [string]$pdfPath) {
	$tmp = Join-Path $workDir 'manual.tmp.pdf'
	$pidFile = Join-Path $workDir 'word.pid'
	Remove-IfExists $tmp
	Remove-IfExists $pidFile
	$job = Start-Job -ArgumentList $docPath, $tmp, $pidFile -ScriptBlock {
		param($docPath, $tmp, $pidFile)
		$ErrorActionPreference = 'Stop'
		$doc = $null
		$before = @(Get-Process WINWORD -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
		$word = New-Object -ComObject Word.Application
		try {
			#Numer własnego procesu Worda - do zamknięcia po przekroczeniu limitu czasu
			Get-Process WINWORD | Where-Object { $before -notcontains $_.Id } | ForEach-Object { $_.Id } | Set-Content -LiteralPath $pidFile
			$word.Visible = $false
			$word.DisplayAlerts = 0 #wdAlertsNone
			$word.AutomationSecurity = 3 #msoAutomationSecurityForceDisable (bez makr)
			$doc = $word.Documents.Open($docPath, $false, $true, $false) #tylko do odczytu
			#17 = PDF; 0 = do druku; 0 = cały dokument; 0 = bez znaczników recenzji; 1 = zakładki z nagłówków
			$doc.ExportAsFixedFormat($tmp, 17, $false, 0, 0, 1, 1, 0, $true, $true, 1, $true, $true, $false)
			$doc.Revisions.Count
		}
		finally {
			#Bez argumentów: zależnie od sposobu dostępu do COM musiałyby być typu [ref]. Saved - aby Word nie pytał o zapis.
			if ($doc) { $doc.Saved = $true; $doc.Close() }
			$word.Quit()
		}
	}
	if (-not (Wait-Job $job -Timeout $ManualTimeout)) {
		#Zamykany jest tylko Word uruchomiony przez ten skrypt (przez COM, stąd "-Embedding" w jego linii poleceń)
		if (Test-Path -LiteralPath $pidFile) {
			foreach ($id in Get-Content -LiteralPath $pidFile) {
				$process = Get-CimInstance Win32_Process -Filter "ProcessId=$id and Name='WINWORD.EXE'"
				if ($process -and $process.CommandLine -like '*-Embedding*') { Stop-Process -Id $id -Force }
			}
		}
		Remove-Job $job -Force
		Stop-Release "Word nie zakończył eksportu instrukcji w ciągu $ManualTimeout s i został zamknięty. Uruchom skrypt ponownie."
	}
	try { $revisions = [int](Receive-Job $job -ErrorAction Stop | Select-Object -Last 1) }
	catch { Stop-Release "eksport instrukcji do PDF nie powiódł się: $($_.Exception.Message)" }
	finally { Remove-Job $job -Force; Remove-IfExists $pidFile }
	if (-not (Test-Path -LiteralPath $tmp) -or (Get-Item -LiteralPath $tmp).Length -eq 0) { Stop-Release 'Word nie utworzył pliku PDF z instrukcją.' }
	if ($revisions -gt 0) { Stop-OrWarn "dokument '$docPath' zawiera niezatwierdzone zmiany z trybu recenzji ($revisions)." }
	Move-Item -LiteralPath $tmp -Destination $pdfPath -Force
}

#Sprawdza, czy ścieżka z Config.xml pakietu istnieje (ścieżki względne są liczone od folderu Program)
#Argumenty:
#	path: ścieżka z pliku konfiguracji
function Test-ConfigPath([string]$path) {
	if (-not (Test-Path -LiteralPath (Join-Path $packageDir (Join-Path 'Program' $path.Trim())))) {
		Stop-Release "Config.xml w pakiecie wskazuje na nieistniejącą ścieżkę: $path"
	}
}

#--- 1. Kontrola stanu repozytorium ---
if ($NoSign -and -not $DryRun) { Stop-Release 'opcja -NoSign jest dozwolona tylko razem z -DryRun.' }
Write-Step 'Kontrola repozytorium'
$branch = "$(Invoke-Git @('rev-parse', '--abbrev-ref', 'HEAD'))".Trim()
if ($branch -ne 'main') { Stop-OrWarn "bieżąca gałąź to '$branch', a powinna być 'main'." }

#Dopuszczalne zmiany: instrukcja PDF (zatwierdzana w kroku 6) i Uszkodzony.xml (program zamienia go w trybie interaktywnym na *.bad i *.err)
$dirty = @(Invoke-Git @('status', '--porcelain', '--untracked-files=no')) |
	Where-Object { $_ -and $_.Substring(3).Trim('"') -ne $manualRepoPath -and $_.Substring(3) -ne 'tests/data/xmls/Uszkodzony.xml' }
if ($dirty) { Stop-OrWarn ("niezatwierdzone zmiany:`n" + ($dirty -join "`n")) }
#Foldery XSLT i XSD trafiają do pakietu w całości, więc nie może w nich być plików spoza repozytorium
$extra = @(Invoke-Git @('ls-files', '--others', '--', 'XSLT', 'XSD'))
if ($extra) { Stop-OrWarn ("pliki spoza repozytorium w folderach XSLT, XSD:`n" + ($extra -join "`n")) }

Invoke-Git @('fetch', '--quiet', 'origin') | Out-Null
$head = "$(Invoke-Git @('rev-parse', 'HEAD'))".Trim()
$remote = "$(Invoke-Git @('for-each-ref', '--format=%(objectname)', 'refs/remotes/origin/main'))".Trim()
if ($head -ne $remote) { Stop-OrWarn 'main różni się od origin/main (wyślij lub pobierz zmiany).' }

$version = Get-Version
$tag = "v$version"
$notes = Get-ReleaseNotes $version
#Pierwsze wydanie: na GitHub nie ma jeszcze żadnego znacznika wersji
$isFirst = @(Invoke-Git @('ls-remote', '--tags', 'origin', 'refs/tags/v*')).Count -eq 0
$body = Get-ReleaseBody $notes $isFirst
Write-Host "Wersja: $version (znacznik $tag, commit $($head.Substring(0, 7)))"

if (@(Invoke-Git @('tag', '--list', $tag)).Count -gt 0) { Stop-OrWarn "znacznik $tag już istnieje lokalnie." }
if (@(Invoke-Git @('ls-remote', '--tags', 'origin', "refs/tags/$tag")).Count -gt 0) { Stop-OrWarn "znacznik $tag już istnieje na GitHub." }

if (-not $DryRun) {
	if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Stop-Release 'brak GitHub CLI (gh). Instalacja: winget install GitHub.cli' }
	& gh auth status *> $null
	if ($LASTEXITCODE -ne 0) { Stop-Release 'GitHub CLI nie jest zalogowany. Uruchom: gh auth login' }
}

$doSign = -not $NoSign
if ($doSign -and -not (Test-Path -LiteralPath $SignScript)) {
	Stop-OrWarn "nie znaleziono skryptu podpisu $SignScript (czy istnieje dysk U:?). InvoiceViewer.exe nie zostanie podpisany."
	$doSign = $false
}

New-Item -ItemType Directory -Path $workDir -Force | Out-Null
Remove-IfExists $notesFile
Remove-IfExists $packageDir

#--- 2. Instrukcja użytkownika ---
Write-Step 'Instrukcja użytkownika (PDF)'
$manualPdf = Join-Path $repoRoot 'docs\Invoice Viewer.pdf'
if (-not (Test-Path -LiteralPath $ManualDoc)) {
	Stop-OrWarn "nie znaleziono dokumentu $ManualDoc (czy istnieje dysk U:?). Do pakietu trafi dotychczasowy plik PDF."
}
else {
	$manualDir = Split-Path -Parent $ManualDoc
	if (Test-Path -LiteralPath (Join-Path $manualDir 'update.docm')) {
		Stop-OrWarn "w folderze $manualDir jest plik update.docm. Przejrzyj zawarte w nim zmiany, zapisz je w *.doc i usuń update.docm."
	}
	#Otwarty dokument ma obok siebie ukryty plik blokady "~$...", a jego ostatnie zmiany mogą nie być zapisane
	if (Get-ChildItem -LiteralPath $manualDir -Force -Filter '~$*.doc') { Stop-OrWarn 'dokument z instrukcją jest otwarty w programie Word. Zapisz go i zamknij.' }

	#Porównanie z datą commitu (a nie pliku PDF), bo daty plików w repozytorium ustala git
	$pdfCommitTime = "$(Invoke-Git @('log', '-1', '--format=%ct', '--', $manualRepoPath))".Trim()
	$pdfChanged = @(Invoke-Git @('status', '--porcelain', '--', $manualRepoPath)).Count -gt 0
	$docTime = ([DateTimeOffset](Get-Item -LiteralPath $ManualDoc).LastWriteTimeUtc).ToUnixTimeSeconds()
	if ($pdfCommitTime -and -not $pdfChanged -and $docTime -le [long]$pdfCommitTime) {
		Write-Host "$manualRepoPath jest aktualny (dokument Word nie zmienił się od ostatniego commitu pliku PDF)."
	}
	else {
		if ($DryRun) { $manualPdf = Join-Path $workDir 'Invoice Viewer.pdf' }
		Export-Manual $ManualDoc $manualPdf
		Write-Host ("Utworzony plik: {0} ({1:N0} KB)" -f $manualPdf, ((Get-Item -LiteralPath $manualPdf).Length / 1KB))
	}
}

#--- 3. Kompilacja ---
Write-Step 'Kompilacja Release'
$buildDir = Join-Path $repoRoot 'InvoiceViewer\bin\Release'
#Folder bin/Release jest usuwany w całości, aby do pakietu nie trafiły pliki z wcześniejszych kompilacji
Remove-IfExists $buildDir

$msbuild = Get-MSBuild
& $msbuild KSeF-Viewer.sln /t:Restore /p:RestorePackagesConfig=true /v:minimal /nologo
if ($LASTEXITCODE -ne 0) { Stop-Release 'przywracanie pakietów NuGet nie powiodło się.' }
& $msbuild KSeF-Viewer.sln /t:Rebuild /p:Configuration=Release /v:minimal /nologo
if ($LASTEXITCODE -ne 0) { Stop-Release 'kompilacja nie powiodła się.' }

$exe = Join-Path $buildDir 'InvoiceViewer.exe'
if (-not (Test-Path -LiteralPath $exe)) { Stop-Release "brak pliku $exe po kompilacji." }
$fileVersion = (Get-Item -LiteralPath $exe).VersionInfo.FileVersion
if ($fileVersion -ne $version) { Stop-Release "InvoiceViewer.exe ma wersję $fileVersion, a oczekiwano $version." }

#--- 4. Podpis cyfrowy ---
if ($doSign) {
	Write-Step 'Podpis InvoiceViewer.exe'
	& $SignScript $exe
	if ($LASTEXITCODE -ne 0) { Stop-Release "podpis nie powiódł się (skrypt $SignScript zwrócił kod $LASTEXITCODE)." }
	$signature = Get-AuthenticodeSignature -LiteralPath $exe
	if ($signature.Status -ne 'Valid') { Stop-Release "InvoiceViewer.exe nie ma poprawnego podpisu (stan: $($signature.Status), $($signature.StatusMessage))." }
	if (-not $signature.TimeStamperCertificate) { Stop-Release 'podpis InvoiceViewer.exe nie ma znacznika czasu.' }
	Write-Host ("Podpis poprawny: {0}, znacznik czasu: {1}" -f `
		$signature.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false), `
		$signature.TimeStamperCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)) -ForegroundColor Green
}
else {
	Write-Host ""
	Write-Host 'UWAGA: InvoiceViewer.exe nie jest podpisany.' -ForegroundColor Yellow
}

#--- 5. Plik ZIP ---
Write-Step 'Pakowanie'
$programDir = Join-Path $packageDir 'Program'
New-Item -ItemType Directory -Path $packageDir -Force | Out-Null
Copy-Item -LiteralPath $buildDir -Destination $programDir -Recurse
Copy-Item -LiteralPath (Join-Path $repoRoot 'tests\WkhtmlFix.css') -Destination $programDir
Copy-Item -LiteralPath (Join-Path $repoRoot 'XSLT') -Destination $packageDir -Recurse
Copy-Item -LiteralPath (Join-Path $repoRoot 'XSD') -Destination $packageDir -Recurse

#Tylko oficjalne przykłady (w tests\data mogą leżeć także inne pliki)
foreach ($kind in @(@('xmls', 'xml'), @('pdfs', 'pdf'))) {
	$target = Join-Path $packageDir "Dane\$($kind[0])"
	New-Item -ItemType Directory -Path $target -Force | Out-Null
	$samples = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot "tests\data\$($kind[0])") -Filter "FA_3_Przykład_*.$($kind[1])")
	if ($samples.Count -ne 25) { Stop-Release "w tests\data\$($kind[0]) jest $($samples.Count) przykładowych faktur, a powinno być 25." }
	$samples | Copy-Item -Destination $target
}
New-Item -ItemType Directory -Path (Join-Path $packageDir 'Dane\logs') -Force | Out-Null

Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'package\Invoice Viewer.bat') -Destination $packageDir
Copy-Item -LiteralPath $manualPdf -Destination (Join-Path $packageDir 'Invoice Viewer.pdf')
Copy-Item -LiteralPath (Join-Path $repoRoot 'InvoiceViewer\Spis zmian.txt') -Destination $packageDir
Copy-Item -LiteralPath (Join-Path $repoRoot 'LICENSE') -Destination (Join-Path $packageDir 'LICENSE.txt')
Copy-Item -LiteralPath (Join-Path $repoRoot 'THIRD-PARTY-NOTICES.txt') -Destination $packageDir
$webViewVersion = ([xml](Get-Content -LiteralPath 'InvoiceViewer\packages.config' -Raw -Encoding UTF8)).SelectSingleNode("//package[@id='Microsoft.Web.WebView2']").version
Copy-Item -LiteralPath (Join-Path $repoRoot "packages\Microsoft.Web.WebView2.$webViewVersion\NOTICE.txt") -Destination (Join-Path $packageDir 'WebView2-NOTICE.txt')

#Config.xml w repozytorium ma ścieżki względem InvoiceViewer\bin\Release; w pakiecie - względem folderu Program
$configFile = Join-Path $programDir 'Config.xml'
$config = [IO.File]::ReadAllText($configFile, [Text.Encoding]::UTF8)
$config = $config.Replace('..\..\..\tests\data\', '..\Dane\').Replace('..\..\..\tests\WkhtmlFix.css', 'WkhtmlFix.css').Replace('..\..\..\', '..\')
if ($config.Contains('..\..\') -or $config.Contains('tests\')) { Stop-Release 'Config.xml w pakiecie nadal zawiera ścieżki do folderów repozytorium.' }
[IO.File]::WriteAllText($configFile, $config, (New-Object Text.UTF8Encoding $true))
$configXml = [xml]$config
foreach ($name in 'XMLdir', 'PDFdir', 'stepfiles', 'XSDfile') { Test-ConfigPath $configXml.SelectSingleNode("/config/$name").InnerText }
foreach ($node in $configXml.SelectNodes('/config/XSLfile')) {
	$base = $node.SelectSingleNode('Base')
	if ($base) { Test-ConfigPath $base.InnerText } else { Test-ConfigPath $node.InnerText }
}

#Plik ZIP powstaje w folderze Builds; do archiwum w Releases trafia dopiero przy publikacji
$zip = Join-Path $workDir "KSeF-InvoiceViewer-$version.zip"
Remove-IfExists $zip
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
#Wpisy są dodawane pojedynczo, bo CreateFromDirectory w Windows PowerShell może zapisać ścieżki z "\" zamiast "/"
$archive = [IO.Compression.ZipFile]::Open($zip, [IO.Compression.ZipArchiveMode]::Create)
try {
	foreach ($item in Get-ChildItem -LiteralPath $packageDir -Recurse) {
		$entryName = $item.FullName.Substring($packageDir.Length + 1).Replace('\', '/')
		if ($item.PSIsContainer) {
			if (-not (Get-ChildItem -LiteralPath $item.FullName -Force)) { $archive.CreateEntry("$entryName/") | Out-Null }
		}
		else { [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $item.FullName, $entryName, [IO.Compression.CompressionLevel]::Optimal) | Out-Null }
	}
}
finally { $archive.Dispose() }
Remove-IfExists $packageDir
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try { $archive.Entries | Where-Object { $_.FullName -notlike 'Dane/*s/FA_*' } | Select-Object FullName, Length | Format-Table -AutoSize | Out-String | Write-Host }
finally { $archive.Dispose() }
Write-Host ("Utworzony plik: {0} ({1:N0} KB)" -f $zip, ((Get-Item -LiteralPath $zip).Length / 1KB))

Write-Host ""
Write-Host "Opis wydania:" -ForegroundColor Cyan
Write-Host $body

if ($DryRun) {
	Write-Host ""
	Write-Host "Tryb -DryRun: bez commitu, znacznika i publikacji na GitHub. Wyniki pozostają w folderze $workDir." -ForegroundColor Yellow
	exit 0
}

#--- 6. Publikacja ---
if (-not $Yes) {
	$answer = Read-Host "Utworzyć znacznik $tag i opublikować wydanie na GitHub? (t/n)"
	if ($answer -notmatch '^[tTyY]') { Write-Host "Przerwane. Nic nie zostało opublikowane. Plik ZIP pozostaje w folderze $workDir."; exit 0 }
}

if (@(Invoke-Git @('status', '--porcelain', '--', $manualRepoPath)).Count -gt 0) {
	Write-Step "Commit i push: $manualRepoPath"
	Invoke-Git @('add', '--', $manualRepoPath) | Out-Null
	Invoke-Git @('commit', '--quiet', '-m', "Instrukcja użytkownika w PDF (wydanie $version)", '--', $manualRepoPath) | Out-Null
	Invoke-Git @('push', '--quiet', 'origin', 'main') | Out-Null
}

#Przeniesienie pliku ZIP do Releases (przed znacznikiem, aby błąd nie przerwał publikacji w połowie)
Write-Step 'Przeniesienie pliku ZIP do Releases'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null
$releaseZip = Join-Path $outDir (Split-Path -Leaf $zip)
Move-Item -LiteralPath $zip -Destination $releaseZip -Force
$zip = $releaseZip
Write-Host "Plik: $zip"

Write-Step "Znacznik $tag"
Invoke-Git @('tag', '-a', $tag, '-m', "Wersja $version") | Out-Null
Invoke-Git @('push', '--quiet', 'origin', $tag) | Out-Null

Write-Step 'Wydanie na GitHub'
[IO.File]::WriteAllText($notesFile, $body, (New-Object Text.UTF8Encoding $false))
& gh release create $tag $zip --verify-tag --title "KSeF Invoice Viewer $version" --notes-file $notesFile
if ($LASTEXITCODE -ne 0) {
	Stop-Release "utworzenie wydania nie powiodło się. Znacznik $tag jest już na GitHub; po usunięciu przyczyny uruchom: gh release create $tag `"$zip`" --verify-tag --title `"KSeF Invoice Viewer $version`" --notes-file `"$notesFile`""
}
Remove-IfExists $notesFile
Write-Host ""
Write-Host "Gotowe: wydanie $tag opublikowane." -ForegroundColor Green
