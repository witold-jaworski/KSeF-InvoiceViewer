# KSeF Invoice Viewer – notatki techniczne

Dokument dla programistów, uzupełniający [Readme.md](../Readme.md). Opisuje architekturę programu,
argumenty wywołania, plik konfiguracji, tryb wsadowy oraz znane problemy.

## Spis treści

- [Architektura](#architektura)
- [Przepływ danych](#przepływ-danych)
- [Edycja faktur](#edycja-faktur)
- [Argumenty wywołania](#argumenty-wywołania)
- [Plik konfiguracji (Config.xml)](#plik-konfiguracji-configxml)
- [Tryb wsadowy (HTML → PDF)](#tryb-wsadowy-html--pdf)
- [Pliki i foldery robocze](#pliki-i-foldery-robocze)
- [Wdrożenie (pliki wynikowe)](#wdrożenie-pliki-wynikowe)
- [Wywoływanie z VBA](#wywoływanie-z-vba)
- [Znane problemy](#znane-problemy)
- [Dokumentacja użytkownika](#dokumentacja-użytkownika)
- [Konwencje](#konwencje)

## Architektura

Projekt `InvoiceViewer` (WinForms, .NET Framework 4.8, `WinExe`). Główne klasy:

|  Klasa  |   Plik   | Do czego służy |
|----|----|----|
| `Program` | `Program.cs` | `Main()`: analiza argumentów (`Program.Args` – słownik par klucz/wartość), wczytanie `Labels.xml` i pliku konfiguracji, kompilacja arkuszy XSLT (`Program.Layout`), wybór trybu pracy. Zawiera też statyczną „bibliotekę” procedur: `XmlToHtml()`, `XmlToHtmlString()`, `ExportToHtml()`, `FullPath()`, `UserDataPath()`, `Label()`, `Cnf()`… |
| `Program.Layout` | `Program.cs` | Skompilowany arkusz transformacji (`XslCompiledTransform`). Dla arkusza wielojęzycznego przechowuje słownik wariantów wg kodu kraju nabywcy (klucz `"*"` = domyślny). |
| `VisualSettings` | `Program.cs` | Struktura z flagami wyglądu okna (lista widoczna, edycja włączona, `browserUI`, `printToPDF`…), ustalana na podstawie argumentów. |
| `MainForm` | `MainForm.cs` | Okno główne: lista faktur (`ListView`), dwa panele `WebView2` (PDF po lewej, HTML po prawej), pasek poleceń, menu kontekstowe listy, edycja, eksport (zapis, schowek, Outlook), druk do PDF przez `CoreWebView2.PrintToPdfAsync()`. |
| `Invoice` | `Invoice.cs` | Pojedynczy dokument – dziedziczy po `ListViewItem`. Wczytuje XML, wyznacza status z rozszerzenia (`*.xml`, `*.invld`, `*.err`), tworzy plik HTML przy pierwszym odczycie (`UrlHTML()`), obsługuje edycję (`Edit()`, `SetField()`, `Verify()`, `ApplyEdits()`, `CancelEdits()`) i zmianę statusu (`ToNormal()`, `ToInvld()`, `ToError()`). |
| `SerializableSettings` | `SerializableSettings.cs` | Ustawienia z pliku konfiguracji (read-only, wspólne dla wszystkich) + stan UI użytkownika (read-write, `%AppData%\InvoiceViewer\UserSettings.xml`, osobny element `<UI>` dla każdego użytego pliku konfiguracji). Przekłada sekcję `<Export>` na ustawienia druku WebView2 (`PdfApplyPrintSettings()`) i argumenty wkhtmltopdf (`WkHtmlToPdfPrintSettings()`). |
| `Html2Pdf.Converter` | `Html2Pdf\Converter.cs` | Wsadowa konwersja HTML→PDF bez okna programu. Dobiera „procesor” (`ExProcessor`). |
| `Html2Pdf.ExProcessor` | `Html2Pdf\ExProcessor.cs` | Abstrakcyjna klasa bazowa procesorów; raportuje wynik do `StepfileLogger`. Implementacje: `WkHtmlToPdf`, `External`, `None`. |
| `StepfileLogger` | `StepfileLogger.cs` | Raportowanie „krok po kroku” postępu zadania wsadowego (pliki w folderze `<stepfiles>`). Współpracuje z klasą `StepwiseBatch` w kodzie VBA programu Connector. |
| `AboutBox` | `AboutBox.cs` | Okno „O programie” – dane pobiera z atrybutów zestawu (`Properties\AssemblyInfo.cs`). |

Teksty interfejsu są w `Labels.xml` (element = klucz, elementy potomne `<pl>`, `<en>`), pobierane przez
`Program.Label("Klucz")`. Podpowiedzi kontrolek mają klucze `CtrlTooltip.<nazwaKontrolki>`.

## Przepływ danych

```
 <XMLdir>\*.xml|*.invld|*.err ──► Invoice ──XSLT (Program.Layout)──► <HTMLdir>\*.html ──► WebView2 (panel HTML)
 <PDFdir>\*.pdf  ───────────────────────────────────────────────────────────────────► WebView2 (panel PDF)
```

- Pliki w `<XMLdir>` i `<PDFdir>` są parowane po nazwie (bez rozszerzenia).
- Plik HTML jest tworzony przy pierwszym „zajrzeniu” do faktury (umożliwia zmianę arkusza w trakcie pracy).
- Parametry arkusza XSLT przekazuje `XsltArgumentList` (argument `toXslt`, element `<Logo>`, sekcja `<Export>`).
- Opcja `line-breaks` zamienia w `<body>` wynikowego HTML sekwencje CRLF na `<br/>`
  (`Program.XmlToHtmlString()`); przy edycji `Invoice.SetField()` zamienia `<br>` z powrotem na CRLF.
- Plik `*.err`/`*.invld` może zawierać element `Error` (bez przestrzeni nazw) z opisem błędu
  i `Error/XPath`. Program oznacza wskazany element atrybutem `tag="error"`, a arkusz `IV.xslt` go
  wyróżnia i przewija do niego widok. Błąd jest pokazywany na żółtym pasku nad panelem HTML.

## Edycja faktur

Edycja jest dostępna w trybie `mode editor`, gdy w konfiguracji są `<XSDfile>`, `<XSDns>`,
`<EditableFields>` oraz arkusz `<XSLfile editable="1">` (obecnie tylko `IV*.xslt`).

1. `Invoice.Edit()` nadaje edytowalnym elementom XML (z listy `<EditableFields>`, z wyłączeniem
   kontenerów z `<DoNotModify>`) unikalne atrybuty `tag` (1, 2, 3…).
2. Arkusz XSLT renderuje takie elementy jako `contenteditable="true"`. Skrypt w HTML wysyła zmiany
   przez `window.chrome.webview.postMessage("id:<tag>:<wartość>")`.
3. `MainForm.OnMessageReceived()` przekazuje je do `Invoice.SetField()`. Pola numeryczne (w konfiguracji
   poprzedzone `#`, np. `#P_13_1`) są parsowane z formatu `pl-PL` (przecinek dziesiętny, spacja tysięcy).
4. **Zapisz**: walidacja wg XSD (`Verify()`); poprawny dokument → `*.xml`, błędny → `*.invld`.
   To jedyna droga zmiany `*.invld` na `*.xml`.

Pliki `*.err` nie są edytowalne – użytkownik może je zmienić na `*.invld` menu kontekstowym listy.

## Argumenty wywołania

Argumenty występują w parach `klucz wartość`; kolejność par nie ma znaczenia. Wartości ze spacjami
ujmij w cudzysłów. **Uwaga:** ścieżka kończąca się `\` przed zamykającym cudzysłowem musi mieć
podwójny ukośnik (`"C:\Dane\\"`) – inaczej `\"` zostanie potraktowane jako literalny cudzysłów.

| Argument | Opis |
|---|---|
| `mode about\|editor\|viewer` | Tryb pracy. Brak argumentu = `about` (tylko okno „O programie”). `editor` pozwala na edycję. |
| `lang pl\|en` | Język interfejsu (domyślnie `pl`). |
| `config "path"` | Alternatywny plik konfiguracji (domyślnie `Config.xml` obok `*.exe`). Ścieżki względne – względem `*.exe`. |
| `open "filename"` | Tylko jeden dokument (nazwa bez ścieżki i rozszerzenia). Ukrywa listę; w `viewer` także dolny panel. |
| `toXslt "nazwa:wartość[;nazwa:wartość]"` | Parametry dla arkusza XSLT, np. `toXslt "numer-KSeF:7781464139-20231018-9155AA090E22-97"`. |
| `options "opcja[;opcja]"` | Flagi: `line-breaks` (CRLF → `<br/>`), `browserUI` (włącza skróty i menu kontekstowe przeglądarki). |
| `reset settings` | Ignoruje zapisany stan UI użytkownika (domyślny rozmiar okna z pliku konfiguracji). |
| `transform "path"` | Tworzy plik HTML dla wskazanego XML (do `<HTMLdir>`) i kończy działanie. Narzędzie do pracy nad XSLT. |
| `toPDF "maska"` / `toPDF @"plik"` | Tryb wsadowy: tworzy PDF dla plików z `<XMLdir>` (maska, `*` = wszystkie `*.xml`) lub z listy nazw w pliku tekstowym (`@`). Wymaga `mode viewer`. |
| `srcDir "path"` | Tylko z `toPDF`: nadpisuje `<XMLdir>`. |
| `dstDir "path"` | Tylko z `toPDF`: nadpisuje `<HTMLdir>` (folder wynikowy). |
| `sid "id"` | Identyfikator sesji dla raportowania „krok po kroku” (`StepfileLogger`). |
| `htmlToPdfCmd "exe[;[args] ['*html*'] ['*pdf*']]"` | Zewnętrzny konwerter HTML→PDF. Znaczniki `'*html*'`, `'*pdf*'` są dopisywane automatycznie, jeżeli ich brak; apostrofy zamieniane na cudzysłowy. |
| `localUserDataFolder "path"` | Folder danych WebView2 (domyślnie `%LocalAppData%`; program tworzy w nim `InvoiceViewer\`). |
| `userSettingsFolder "path"` | Folder stanu UI (domyślnie `%AppData%`; program tworzy w nim `InvoiceViewer\`). |

Przykłady:

```
:: tryb interaktywny (z edycją)
InvoiceViewer.exe mode editor config "..\..\Config.xml" options "line-breaks"

:: tryb wsadowy z zewnętrznym konwerterem
InvoiceViewer.exe mode viewer config "..\..\Config.xml" options "line-breaks" srcDir "C:\Faktury\Xml\\" dstDir "C:\Faktury\Pdf\\" toPDF * htmlToPdfCmd "C:\Program Files\wkhtmltox\bin\wkhtmltopdf.exe"
```

Nowe argumenty obsługuj w `Program.Main()`; nowe opcje – w `switch` dla `options`.

## Plik konfiguracji (Config.xml)

Przykład z komentarzami: `InvoiceViewer\Config.xml`. Główne elementy (wszystkie w `<config>`):

| Element | Opis |
|---|---|
| `<XMLdir>` | Folder z dokumentami `*.xml`/`*.invld`/`*.err`. Zakończ `\`. |
| `<PDFdir>` | Folder z oryginałami PDF (te same nazwy plików). Zakończ `\`. |
| `<HTMLdir>` | Folder na tymczasowe pliki HTML/PDF (tworzony, jeżeli nie istnieje). Dozwolone `%zmienne%`. |
| `<StampedDir>` | Opcjonalny: PDF-y „ostemplowane” kodami QR; jeżeli istnieje plik bieżącej faktury, eksport używa go zamiast generować PDF. |
| `<XSLfile name="…" editable="0\|1">` | Arkusz transformacji (może wystąpić wiele razy – lista wyboru nad panelem HTML). Wariant wielojęzyczny: elementy potomne `<Base>` i `<Country variant="en">default</Country>`, `<Country variant="pl">PL</Country>`… |
| `<XSDfile>`, `<XSDns>` | Schemat (tylko główny plik) i przestrzeń nazw – do walidacji przy edycji. |
| `<EditableFields>` | Lokalne nazwy edytowalnych pól, rozdzielane `;` (także po ostatnim!). Pola liczbowe z prefiksem `#`. |
| `<DoNotModify>` | Kontenery wyłączone z edycji: nazwy lokalne lub XPath (zaczynające się od `//`, prefiks `ksf:` = `<XSDns>`). Zakończ `;`. |
| `<Logo>` | Alternatywne logo (plik HTML jak `images\logo.html`), ścieżka względem `*.exe`. |
| `<stepfiles>`, `<filesEncode>` | Folder raportów „krok po kroku” i kodowanie plików tekstowych (domyślnie `utf-8`). |
| `<UI>` | `listWidth`, `noHTML`/`noPDF` (atrybut `reversible`), `allowDeleteCommand`, `btnSave`/`btnCopy`/`btnSend` (atrybuty `pdf`, `to`), `btnPrint`, oraz domyślna geometria okna (`width`, `height`, `left`, `top`, `zoomPDF`, `zoomHTML`, `splitter`). |
| `<Export>` | Ustawienia „wydruku” do PDF (wymiary w calach): `HeaderExtraSpace`, `HeaderAndFooter`, `Landscape`, `Margin*`, `ScaleFactor`, `PageWidth`/`PageHeight`; podsekcja `<CLI>` – `Timeout/IdleSeconds`, `Timeout/CheckMiliseconds`, `<WkHtmlToPdf>` (`Zoom`, `PageSize`, `Header`, `Footer`, `OtherArguments`). |

Uwagi:
- `HeaderExtraSpace` jest mnożony przez `ScaleFactor`; używa go także eksport do HTML – ustaw 0, gdy nie używasz PDF.
- `Config.xml` w repozytorium zawiera ścieżki z komputera autora. Do testów wskaż foldery z `TestData\`
  (np. przez alternatywny plik konfiguracji i argument `config`).

## Tryb wsadowy (HTML → PDF)

Przy `toPDF` program wybiera metodę konwersji (`Html2Pdf.Converter`):

1. `htmlToPdfCmd` podany w argumentach → `External` (dowolny program zewnętrzny);
2. w przeciwnym razie, gdy obok `InvoiceViewer.exe` leży `wkhtmltopdf.exe` → `WkHtmlToPdf`;
3. w przeciwnym razie – ukryte okno `MainForm` i `WebView2.PrintToPdfAsync()`.

WebView2 nie działa w sesji bez zalogowanego użytkownika (konto SYSTEM, harmonogram zadań –
`Program.runningAsSystemUser`, `SessionId == 0`). W takim środowisku użyj wkhtmltopdf lub `htmlToPdfCmd`.
Komunikaty błędów w tej sesji trafiają na standardowe wyjście zamiast do `MessageBox`.

`WkHtmlToPdf` uruchamia proces z przekierowanym tylko wejściem – **nie przekierowuj** stdout/stderr
(przy `--log-level info` program „zacina się” co kilka plików). Zawieszenie wykrywane jest po
`IdleSeconds` bez aktywności.

## Pliki i foldery robocze

- `%LocalAppData%\InvoiceViewer\` – dane WebView2 (`EBWebView`, ~13–40 MB). Można usunąć – zostaną odtworzone.
- `%AppData%\InvoiceViewer\UserSettings.xml` – geometria okna, osobno dla każdego pliku konfiguracji.
- `<HTMLdir>` – tymczasowe HTML/PDF. Przy budowaniu listy faktur program usuwa z niego poprzednie
  wersje plików dla przetwarzanych dokumentów, a przy zmianie arkusza XSLT – wszystkie pliki.

## Wdrożenie (pliki wynikowe)

Program jest „portable” – wystarczy skopiować do folderu:

- `InvoiceViewer.exe`, opcjonalnie `InvoiceViewer.exe.config`,
- `Microsoft.Web.WebView2.Core.dll`, `Microsoft.Web.WebView2.WinForms.dll`, folder `runtimes\`,
- `Labels.xml`, `Config.xml` (lub inny plik wskazywany argumentem `config`),
- opcjonalnie `wkhtmltopdf.exe`.

Z wyniku kompilacji można pominąć `Microsoft.Web.WebView2.Wpf.*`, `Microsoft.Web.WebView2.*.xml`.
`Microsoft.Office.Interop.Outlook.dll` jest ładowany z GAC przy pierwszym użyciu przycisku „Wyślij”.

Arkusz `IV.xslt` wymaga plików pomocniczych (ścieżki względne w parametrach arkusza):
`slownik\KodyKrajow.xsd` (parametr `schema-krajow`) i `images\logo.html` (parametr `plik-logo`).
Warianty językowe `IV-<kod>.xslt` są generowane narzędziem IVTranslator.accdb (poza repozytorium);
przy wariantach należy też utworzyć `IV-pl.xslt`.

## Wywoływanie z VBA

```vba
Set wsh = New WshShell
wsh.Run """C:\Program\InvoiceViewer.exe"" mode editor", 4, True   ' 4 = normalne okno, True = czekaj na zakończenie
```

## Znane problemy

- **Tylko w debugerze VS:** wielokrotne (~13×) przesuwanie myszy nad przyciskiem *Cancel* w oknie
  „Zapisz jako” zamyka program z kodem `0x4000001f` (`STATUS_WX86_BREAKPOINT`). Przyczyna: reentrancja
  pętli komunikatów w zdarzeniu WebView2 (zob. dokumentację *WebView2 threading model – re-entrancy*).
  Z włączonym *Native Code Debugging* program zatrzymuje się na wyjątku, ale po *Continue* działa dalej.
- Ustawienie `UseShellExecute=false` + przekierowanie wyjścia wkhtmltopdf powoduje zawieszenia (patrz wyżej).

## Dokumentacja użytkownika

Instrukcja użytkownika („KSeF Invoice Viewer.doc”) jest utrzymywana przez autora poza repozytorium.
Procedura wprowadzania zmian (także przez asystentów AI):

1. Jeżeli obok oryginalnego `*.doc` istnieje `update.docm` – skopiuj go do katalogu głównego projektu
   jako `Invoice Viewer.docm`. W przeciwnym razie zapisz `*.doc` jako `Invoice Viewer.docm`
   (Word, z zachowaniem zgodności z poprzednimi wersjami – tryb zgodności dokumentu bez zmian).
2. Zmiany wprowadzaj w `Invoice Viewer.docm` w trybie recenzji (śledzenie zmian).
3. Przy commicie skopiuj `Invoice Viewer.docm` jako `update.docm` obok oryginalnego `*.doc` (nadpisz) –
   tylko wtedy, gdy `Invoice Viewer.docm` uległ zmianie (różni się od istniejącego `update.docm`).
   Autor przegląda `update.docm` i sam zapisuje finalny `*.doc` (kontrola układu stron i ilustracji).
4. Przy każdym push wyeksportuj oryginalny `*.doc` do `Invoice Viewer.pdf` w katalogu głównym
   (Word, `ExportAsFixedFormat`) i zatwierdź go, jeżeli się zmienił. Ten PDF jest w repozytorium
   jako publikowana wersja instrukcji.

`Invoice Viewer.docm` i skrót `*.doc.lnk` są wykluczone z repozytorium (`.gitignore`).

## Konwencje

- Każdy plik `*.cs` zaczyna się nagłówkiem licencji MPL-2.0 (wzór w dowolnym istniejącym pliku `*.cs`).
  Wyjątek: pliki generowane automatycznie (`Properties\*.Designer.cs`). Pliki `*.xml` i `*.xslt` nie mają
  nagłówka – użytkownicy mogą je swobodnie dostosowywać.
- Arkusz `TestData\XSLT\Custom\IV*.xslt` jest kopią – jego projekt jest prowadzony osobno.
- Komentarze w kodzie i komunikaty – po polsku; teksty interfejsu wyłącznie w `Labels.xml` (pl i en).
- Każdą zmianę funkcjonalną opisz w `InvoiceViewer\Spis zmian.txt` (data, wersja, zmienione moduły, szczegóły)
  i podnieś `AssemblyVersion`/`AssemblyFileVersion` w `Properties\AssemblyInfo.cs`.
- Nowe ustawienia konfiguracji dodawaj z komentarzem do przykładowego `Config.xml` i opisz w instrukcji użytkownika.
