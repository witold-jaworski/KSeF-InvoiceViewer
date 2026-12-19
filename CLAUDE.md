# CLAUDE.md – KSeF Invoice Viewer

Szybka ściąga dla Claude. Szczegóły: [Readme.md](Readme.md), [docs/TechnicalNotes.md](docs/TechnicalNotes.md).
Z użytkownikiem rozmawiaj po polsku.

## Co to jest

WinForms, .NET Framework 4.8, C# (`InvoiceViewer\InvoiceViewer.csproj`, solucja `KSeF-Viewer.sln`).
Wizualizacja faktur KSeF (XML FA(2)/FA(3)) przez XSLT → HTML w WebView2. Tryb interaktywny
(porównanie PDF ↔ wizualizacja, zmiana statusu `*.xml`/`*.invld`/`*.err`, edycja pól z walidacją XSD)
i wsadowy (`toPDF`, `toHtml`, `transform`: XML → HTML/PDF, wywoływany z VBA/harmonogramu).
Wersja programu: `InvoiceViewer\Properties\AssemblyInfo.cs` (obecnie 1.3.11).

## Kontekst użycia (kto wywołuje program)

- **Connector** – program autora: plik Access `*.accdb` z kodem VBA (bez tabel operacyjnych; jego publiczne procedury
  wywołują aplikacje Accessa pełniące rolę front-endu). Uruchamia InvoiceViewer w trybie wsadowym (`toPDF`/`toHtml`) – zawsze
  z `srcDir` i `dstDir`, często z `sid` (+ `<stepfiles>`); kod wyjścia 1 = błąd. Działa u autora i u Klientów od ok. roku –
  nazwy argumentów i elementów konfiguracji to kontrakt z Connectorem: nie zmieniaj ich (najwyżej dodaj alias), zmiany zachowania
  oznaczaj w `Spis zmian.txt` jako „UWAGA”. Kodowanie plików: element `<filesEncode>` (`<stepfilesEncode>` to tylko alias).
- **Harmonogram zadań** z opcją „uruchom niezależnie od tego, czy użytkownik jest zalogowany” – zadanie działa na innym
  (systemowym) koncie: inna sesja Windows, inny `%temp%` (sprawdzone u autora i u Klientów).
- **Użytkownicy** – tryb interaktywny (`mode editor|viewer`), każdy z własnym `<HTMLdir>` (zalecany podfolder `%temp%`).
  Sesja interaktywna, gdy jest jedyną instancją w swojej sesji Windows, usuwa z `<HTMLdir>` pliki `*.html`.
- **Praca nad arkuszem `IV.xslt`** (osobny projekt w Eclipse) – narzędzie zewnętrzne wywołuje np.:
  `transform "${selected_resource_name}" config "...\Classic.config.xml" toXslt "opisy-na-dole:1" options line-breaks`
  (warianty różnią się językiem lub wartościami `toXslt`). `transform` ma działać jak dotąd: wynik w `<HTMLdir>` tej konfiguracji,
  bez `dstDir` i bez sprzątania folderu.

## Mapa kodu

- `Program.cs` – `Main()` (argumenty w parach `klucz wartość`, klasa `Program.Args`), konfiguracja, `Program.Layout` (XSLT), metody statyczne (`XmlToHtmlString`, `FullPath`, `Label`, `Cnf`, `UserDataPath`).
- `MainForm.cs` – okno, 2× WebView2, edycja (`OnMessageReceived` ← `postMessage("id:<tag>:<wartość>")`), eksport, `PrintToPdfAsync`.
- `Invoice.cs` – dokument (`ListViewItem`): status, edycja (`Edit/SetField/Verify/ApplyEdits`), błędy (`Error/XPath` → `tag="error"`).
- `SerializableSettings.cs` – `Config.xml` (read-only) + `%AppData%\InvoiceViewer\UserSettings.xml`; ustawienia druku.
- `Html2Pdf\` – wsadowe HTML→PDF: `Converter` wybiera `External` (`htmlToPdfCmd`) › `WkHtmlToPdf` (exe obok programu) › WebView2.
- `StepfileLogger.cs` – raport „krok po kroku” (argument `sid`, `<stepfiles>`).
- `SingleInstance.cs` – tryb interaktywny: drugie uruchomienie z identycznymi argumentami tylko wysuwa okno pierwszej instancji (podwójne kliknięcie w front-endzie).
- `Labels.xml` – wszystkie teksty UI (`<pl>`, `<en>`); `Config.xml` – przykładowa konfiguracja z komentarzami.
- `XSD\`, `XSLT\` – schematy i arkusze (`XSLT\Custom\IV*.xslt` = nasz arkusz z edycją; `XSLT\MF\` = arkusz MF).
- `tests\data\` – 25 przykładowych faktur FA(3) z oficjalnego API (xmls + pdfs) + pliki przypadków szczególnych trybu wsadowego (`xmls\CZYTAJ.txt`); `logs\`, `batch_results\` – wyniki (ignorowane). Celowo nie ma go w Solution Explorer.
- `publishing\` – `Publish-Release.ps1` (por. „Publikacja”), `Publish.bat`, `TestBuild.bat`; `Builds\`, `Releases\` – pliki ZIP (ignorowane).
- `docs\` – `TechnicalNotes.md`, `Invoice Viewer.pdf` (instrukcja); prywatne/ignorowane: `Uwagi.txt`, `*.lnk`, `Invoice Viewer.docm`.

## Build / uruchomienie

```
"C:\Program Files\Microsoft Visual Studio\2022\Community\MSBuild\Current\Bin\MSBuild.exe" KSeF-Viewer.sln -p:Configuration=Debug -v:minimal
```
Wynik: `InvoiceViewer\bin\Debug\InvoiceViewer.exe`. Bez argumentów pokazuje tylko „O programie”.
Argumenty debugowania – w `InvoiceViewer.csproj.user` (nie w repo). Test trybu wsadowego: `tests\Test-BatchToPdf.ps1`
(`-Configuration Debug|Release`; Debug używa wkhtmltopdf, Release – WebView2; konfiguracja `tests\Config.Test.xml`);
skróty z wybranym konwerterem: `tests\PDF-WebView2.bat`, `PDF-wkhtmltopdf.bat`, `PDF-html2pdf.bat`, tylko pliki HTML (`-HtmlOnly`): `HTML.bat` (argumenty przekazują do skryptu, na końcu `pause`);
we własnych testach podawaj `-UseRepository` z folderem w `%TEMP%` (domyślnie wyniki trafiają do `tests\data\`
i nadpisałyby wyniki autora) i usuwaj go po teście;
szybki test arkusza: `XslCompiledTransform` (z `XsltSettings(true,true)`) na `tests\data\xmls\*.xml` (bez `Uszkodzony.xml`).
`Config.xml` (w repo) wskazuje na dane testowe; lokalna konfiguracja autora to `InvoiceViewer\Config.local.xml` (ignorowana, używana przez argument `config` w `csproj.user`) – nie zmieniaj jej bez prośby i nie przenoś jej ścieżek do `Config.xml`.

## Zasady

- **Nagłówek MPL-2.0** na początku każdego pliku `*.cs` (także nowego). Pomijaj pliki auto-generowane
  (`Properties\*.Designer.cs`). **Nie** dodawaj go do `*.xml` ani `*.xslt` – użytkownicy mogą je swobodnie zmieniać.
  ```
  // This Source Code Form is subject to the terms of the Mozilla Public
  // License, v. 2.0. If a copy of the MPL was not distributed with this
  // file, You can obtain one at https://mozilla.org/MPL/2.0/.
  // Copyright (c) 2023-2026 Witold Jaworski
  ```
  Zachowuj BOM i CRLF plików.
- `XSLT\Custom\IV*.xslt` to tylko kopia – arkusz jest rozwijany w osobnym projekcie; nie modyfikuj go tutaj bez prośby.
  Oryginały: `U:\Documents\ZigZak\KSeF\XSL\Custom\` (są tam też prawdziwe faktury – nie kopiuj ich do repozytorium).
  Licencja arkuszy: MIT (`XSLT\Custom\LICENSE.txt`, z notą o `asoio/ksef-xslt`); zmieniaj oba miejsca jednocześnie.
- Komentarze w kodzie po polsku; teksty UI tylko przez `Labels.xml` (oba języki).
- Zmiana funkcjonalna → wpis w `InvoiceViewer\Spis zmian.txt` (data, wersja, zmienione moduły, szczegóły)
  + podniesienie `AssemblyVersion`/`AssemblyFileVersion`.
- Nowe ustawienie konfiguracji → komentarz w `Config.xml` + opis w `docs/TechnicalNotes.md` i w instrukcji użytkownika.
- Nie commituj: `docs\Uwagi.txt` (prywatne notatki autora – można czytać), `*.lnk`, `docs\Invoice Viewer.docm`, `bin/`, `obj/`, `packages/`.
- Repozytorium jest przeznaczone do publikacji: nie commituj prawdziwych faktur, nazw klientów ani lokalnych ścieżek (`C:\Users\...`).
- Git: gałąź `main`, `origin` = https://github.com/witold-jaworski/KSeF-InvoiceViewer, autor commitów „Witold Jaworski”, stopka `Co-Authored-By` Claude.

## Instrukcja użytkownika (Word)

Oryginał: `U:\Documents\ZigZak\KSeF\Invoice Viewer\KSeF Invoice Viewer.doc` (`U:` to dysk `subst` autora)
(skrót `docs\KSeF Invoice Viewer.doc.lnk`).

1. Jeżeli obok `*.doc` jest `update.docm` → skopiuj go do `docs\` jako `Invoice Viewer.docm`.
   Inaczej: Word COM, `SaveAs2` `*.doc` → `docs\Invoice Viewer.docm` (format 13, `CompatibilityMode` = dotychczasowy, czyli 11).
2. Zmiany w `docs\Invoice Viewer.docm` tylko w trybie recenzji (`TrackRevisions = true`) i tylko gdy potrzebne.
3. Przy commicie kopiuj `docs\Invoice Viewer.docm` → `update.docm` obok `*.doc` (nadpisz), **tylko gdy `Invoice Viewer.docm` się zmienił**
   (porównaj zawartość, np. `cmp`; brak `update.docm` = zmiana).
   Autor sam przegląda `update.docm` i zapisuje finalny `*.doc`.
4. `docs\Invoice Viewer.pdf` (w repozytorium, link w `Readme.md`) tworzy z oryginalnego `*.doc` (nie `.docm`!) skrypt publikacji,
   a nie zwykły push. `update.docm` obok `*.doc` blokuje publikację, dopóki autor go nie przejrzy i nie usunie.

## Publikacja

`publishing\Publish-Release.ps1` (uruchamia go `Publish.bat`; pełny opis w nagłówku skryptu): kontrola repozytorium → instrukcja PDF →
kompilacja Release → podpis `InvoiceViewer.exe` (`sign.bat` na dysku `U:`) → `Builds\KSeF-InvoiceViewer-<wersja>.zip` → po potwierdzeniu:
commit i push PDF, ZIP do `Releases\`, znacznik `v<wersja>`, wydanie na GitHub z opisem ze `Spis zmian.txt` (pierwsze: jedno stałe zdanie).
- `TestBuild.bat` = `-DryRun`: nic nie publikuje i nie zmienia `docs\`. `-NoSign` (tylko z `-DryRun`) pomija podpis.
- Podpis i właściwą publikację uruchamia autor; Claude – najwyżej `-DryRun -NoSign`.
- `publishing\package\Invoice Viewer.bat` trafia do głównego folderu pakietu (otwiera program z fakturami z `Dane\`); działa tylko tam.
- Pakiet ma własny układ folderów (`Program\`, `XSLT\`, `XSD\`, `Dane\`): skrypt zamienia w kopii `Config.xml` ścieżki `..\..\..\`.
  Po dodaniu do `Config.xml` nowej ścieżki sprawdź tę zamianę.
