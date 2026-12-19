# KSeF Invoice Viewer

Program dla Windows (WinForms, .NET Framework 4.8) do wizualizacji faktur ustrukturyzowanych KSeF
(obecnie w schemacie FA(3)[^1]) zapisanych w plikach `*.xml`. Wizualizację tworzy arkusz transformacji XSLT,
a wynik (HTML) wyświetla osadzona przeglądarka Edge (WebView2).

Program pracuje w dwóch trybach:

- **interaktywnym** – okno z listą dokumentów i dwoma panelami: po lewej oryginalny dokument (PDF),
  po prawej jego wizualizacja wygenerowana z XML. Służy do wizualnego porównania oryginałów z wynikiem
  konwersji (np. przez komponent FromPDF), zmiany statusu plików (`*.xml` / `*.invld` / `*.err`)
  oraz edycji wybranych pól faktury z weryfikacją według schematu XSD;
- **wsadowym** – bez interakcji z użytkownikiem tworzy wizualizacje PDF/HTML dla wskazanego zbioru
  plików `*.xml` (argument `toPDF`, `toHtml`, `transform`). Przeznaczony do wywoływania z innych programów
  (VBA, harmonogram zadań).

> [!NOTE]
>Ten plik jest przeznaczony dla programistów. Instrukcję dla użytkownika końcowego znajdziesz w 
> [Invoice Viewer.pdf](docs/Invoice%20Viewer.pdf).

## Wymagania dla kompilacji i uruchomienia

- Windows 10/11 (lub Windows Server z zainstalowanym WebView2 Runtime),
- Visual Studio 2022 z komponentem „.NET desktop development” (.NET Framework 4.8 Developer Pack),
- NuGet: `Microsoft.Web.WebView2` 1.0.4370.26 (odtwarzany automatycznie, por. `packages.config`),
- opcjonalnie: Microsoft Outlook (przycisk „Wyślij” – interop ładowany dynamicznie z GAC),
- opcjonalnie: `wkhtmltopdf.exe` (konwersja HTML→PDF w trybie wsadowym bez zalogowanego użytkownika, licencja LGPL-3.0).

## Kompilacja i pierwsze uruchomienie

1. Otwórz `KSeF-Viewer.sln` i wykonaj *Restore NuGet Packages* (folder `packages\` nie jest w repozytorium).
2. Skompiluj konfigurację *Debug* lub *Release* (AnyCPU).
3. Dostosuj ścieżki w `InvoiceViewer\Config.xml` (np. do danych testowych z folderu `tests\data\` – patrz niżej).
   Plik jest kopiowany do katalogu wynikowego przy kompilacji.
4. Ustaw argumenty uruchomienia w *Project → Properties → Debug*, np.:

   ```
   mode editor config "..\..\Config.xml" options "line-breaks"
   ```

   Program uruchomiony bez argumentów pokazuje tylko okno „O programie”.

## Struktura repozytorium

| Ścieżka | Zawartość |
|---|---|
| `InvoiceViewer\Program.cs` | punkt wejścia, analiza argumentów, ładowanie konfiguracji i arkuszy XSLT, „biblioteka” metod statycznych (XML→HTML, ścieżki, etykiety) |
| `InvoiceViewer\MainForm.cs` | okno główne: lista faktur, panele WebView2 (PDF/HTML), edycja, eksport (zapis, schowek, Outlook), druk do PDF |
| `InvoiceViewer\Invoice.cs` | pojedynczy dokument (`ListViewItem`): wczytanie XML, status pliku, edycja pól, walidacja XSD |
| `InvoiceViewer\SerializableSettings.cs` | ustawienia z `Config.xml` (read-only) i stan UI użytkownika (`%AppData%\InvoiceViewer\UserSettings.xml`) |
| `InvoiceViewer\Html2Pdf\` | wsadowa konwersja HTML→PDF bez okna programu (wkhtmltopdf, program zewnętrzny) |
| `InvoiceViewer\StepfileLogger.cs` | raportowanie postępu zadania wsadowego „krok po kroku” dla programu wywołującego |
| `InvoiceViewer\Config.xml` | przykładowa (domyślna) konfiguracja, z komentarzami |
| `InvoiceViewer\Labels.xml` | teksty interfejsu (pl, en) |
| `InvoiceViewer\Spis zmian.txt` | dziennik zmian programu (prowadzony ręcznie) |
| `XSD\` | schematy XSD faktur FA(2)/FA(3) |
| `XSLT\` | arkusze wizualizacji faktur (XML → HTML) |
| `tests\data\` | dane testowe: przykładowe faktury FA(3) z oficjalnego API (XML + PDF) |
| `tests\Config.Test.xml` | konfiguracja programu na danych testowych |
| `tests\Test-BatchToPdf.ps1` | test trybu wsadowego (XML → PDF) na danych z `tests\data\` |
| `tests\PDF-*.bat` | uruchomienie tego testu z wybranym konwerterem (np. `PDF-WebView2.bat`, `PDF-wkhtmltopdf.bat`) – do porównywania wyników w `tests\data\batch_results\` |
| `tests\HTML.bat` | to samo, ale tylko konwersja XML → HTML (bez plików PDF) |
| `publishing\` | skrypty publikacji: `TestBuild.bat` (próbny pakiet ZIP), `Publish.bat` (wydanie na GitHub) – opis w `Publish-Release.ps1` |
| `docs\TechnicalNotes.md` | szczegółowy opis techniczny |
| `docs\Invoice Viewer.pdf` | instrukcja użytkownika |

## Dane testowe

`tests\data\xmls` i `tests\data\pdfs` zawierają 25 przykładowych faktur FA(3)
(oficjalne przykłady Ministerstwa Finansów) oraz pliki do sprawdzenia przypadków szczególnych w trybie wsadowym
(`Wielkie_litery.XML`, `Uszkodzony.xml`, `CZYTAJ.txt` – opisuje je ten ostatni). `XSD\` (w folderze głównym) to schematy FA(2)/FA(3),
a `XSLT\` – arkusze wizualizacji: `Custom\IV*.xslt` (z obsługą edycji, wzorowany na
Aplikacji Podatnika) oraz `MF\` (oficjalny arkusz MF). `tests\Config.Test.xml` to konfiguracja
programu wskazująca na te dane i arkusze (ścieżki względne do `InvoiceViewer\bin\Debug` lub `\Release`). Foldery `tests\data\logs\` i `tests\data\batch_results\` są puste
(ich zawartość jest ignorowana przez git) – przeznaczone na wyniki trybu wsadowego: `logs\` – raporty „krok po kroku”,
`batch_results\` – pliki PDF.

## Test trybu wsadowego

Po kompilacji uruchom (z katalogu głównego rozwiązania):

```powershell
.\tests\Test-BatchToPdf.ps1                         # kompilacja Debug
.\tests\Test-BatchToPdf.ps1 -Configuration Release -WithHtml
```

Skrypt uruchamia program z argumentem `toPDF` dla faktur z `tests\data\xmls` i sprawdza, czy powstały
wszystkie pliki PDF oraz raporty „krok po kroku” (`*.done`/`*.fail`), czy pominięty został plik innego typu
i czy pliki źródłowe pozostały bez zmian. Z przełącznikiem `-WithHtml` uruchamia program drugi raz, z argumentem
`toHtml` – obok każdego pliku PDF pozostaje plik HTML, z którego ten PDF powstał. Wyniki zapisuje
w `tests\data\batch_results\` (PDF, HTML) i `tests\data\logs\test-<data-czas>[-html]\` (raporty),
usuwając przedtem wyniki poprzedniego przebiegu (chyba że podasz `-KeepOutput`). Inny folder na wyniki wskazuje
parametr `-UseRepository`. Konwerter wybiera program: `-HtmlToPdfCmd` (zewnętrzny), `wkhtmltopdf.exe` obok
programu, w pozostałych przypadkach WebView2.
Jeżeli program uruchomiony interaktywnie z `Config.xml` zastąpił `Uszkodzony.xml` parą `Uszkodzony.bad`, `Uszkodzony.err`
(por. element `<ImportErrorTemplate>`), skrypt przed testem przywraca `Uszkodzony.xml`. Przełącznik `-SkipBadFiles`
pozostawia takie pary bez zmian (test sprawdza wtedy, czy program je pominął).

## Najważniejsze argumenty wywołania

Argumenty występują w parach `klucz wartość`, w dowolnej kolejności:

```
InvoiceViewer.exe mode editor|viewer|about [config "Config.xml"] [lang pl|en] [open "plik"]
                  [toPDF|toHtml "*"|"maska"|@"lista.txt" [srcDir "..\\"] dstDir "..\\"]
                  [options "line-breaks;browserUI"] [htmlToPdfCmd "program.exe;args"] ...
```

Przykład wywołania wsadowego:

```
InvoiceViewer.exe mode viewer config "..\..\Config.xml" toPDF * srcDir "C:\Faktury\Xml\\" dstDir "C:\Faktury\Pdf\\"
```

Pełna lista argumentów, opis pliku konfiguracji i architektury: [docs/TechnicalNotes.md](docs/TechnicalNotes.md).

## Licencja

Program jest udostępniany na licencji [Mozilla Public License 2.0](LICENSE) (MPL-2.0) – tej samej,
co Mozilla Firefox. Copyright © 2023-2026 Witold Jaworski.

Arkusze wizualizacji `XSLT\Custom\IV*.xslt` są udostępniane na [licencji MIT](XSLT/Custom/LICENSE.txt). Ich początki pochodzą
z arkusza [asoio/ksef-xslt](https://github.com/asoio/ksef-xslt) (MIT, Copyright © 2023 asoio).

Komponenty zewnętrzne mają własne licencje: Microsoft WebView2 SDK (licencja typu BSD),
wkhtmltopdf (LGPL-3.0, nie jest częścią repozytorium). Przykładowe faktury, schematy XSD, arkusze z folderu `XSLT\MF\`,
słownik krajów i logo KSeF pochodzą z materiałów Ministerstwa Finansów. Szczegóły: [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt).

[^1]:Przełączenie na schemat innego dokumentu wymaga zmiany w pliku konfiguracji, wskazującego przestrzeń nazw oraz plik(i) XSLT. Opcjonalnie, także plik XSD (gdyby miała być możliwa edycja dokumentów w oknie programu). To może być coś zupełnie innego niż faktura, np. UPO. Instancje programu uruchomione z różnymi plikami konfiguracji mogą pokazywać różne rodzaje dokumentów.