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
| `Program` | `Program.cs` | `Main()`: analiza argumentów (`Program.Args` – słownik par klucz/wartość), wczytanie `Labels.xml` i pliku konfiguracji, kompilacja arkuszy XSLT (`Program.Layout`), wybór trybu pracy. Zawiera też pomocnicze statyczne metody, wykorzystywane przez inne klasy: `XmlToHtml()`, `XmlToHtmlString()`, `ExportToHtml()`, `FullPath()`, `UserDataPath()`, `Label()`, `Cnf()`… |
| `Program.Layout` | `Program.cs` | Skompilowany arkusz transformacji (`XslCompiledTransform`). Dla arkusza wielojęzycznego przechowuje słownik wariantów wg kodu kraju nabywcy (klucz `"*"` = domyślny). |
| `VisualSettings` | `Program.cs` | Struktura z flagami wyglądu okna (lista widoczna, edycja włączona, `browserUI`, `printToPDF`…), ustalana na podstawie argumentów. |
| `MainForm` | `MainForm.cs` | Okno główne: lista faktur (`ListView`), dwa panele `WebView2` (PDF po lewej, HTML po prawej), pasek poleceń, menu kontekstowe listy, edycja, eksport (zapis, schowek, Outlook), druk do PDF przez `CoreWebView2.PrintToPdfAsync()`. |
| `Invoice` | `Invoice.cs` | Pojedynczy dokument – dziedziczy po `ListViewItem`. Wczytuje XML, wyznacza status z rozszerzenia (`*.xml`, `*.invld`, `*.err`), tworzy plik HTML przy pierwszym odczycie (`UrlHTML()`), obsługuje edycję (`Edit()`, `SetField()`, `Verify()`, `ApplyEdits()`, `CancelEdits()`) i zmianę statusu (`ToNormal()`, `ToInvld()`, `ToError()`). |
| `SerializableSettings` | `SerializableSettings.cs` | Ustawienia z pliku konfiguracji (read-only, wspólne dla wszystkich) + stan UI użytkownika (read-write, `%AppData%\InvoiceViewer\UserSettings.xml`, osobny element `<UI>` dla każdego użytego pliku konfiguracji). Przekłada sekcję `<Export>` na ustawienia druku WebView2 (`PdfApplyPrintSettings()`); `Element()` udostępnia elementy konfiguracji (np. `Export/CLI` dla `Html2Pdf.ConverterProfile`). |
| `Html2Pdf.Converter` | `Html2Pdf\Converter.cs` | Wsadowa konwersja HTML→PDF bez okna programu. Dobiera „procesor” (`ExProcessor`). |
| `Html2Pdf.ExProcessor` | `Html2Pdf\ExProcessor.cs` | Abstrakcyjna klasa bazowa procesorów; raportuje wynik do `StepfileLogger`. Implementacje: `External` (konwerter uruchamiany osobno dla każdego pliku), `ExternalSession` (konwerter w trybie responsywnym stdin: jeden proces, sesja poleceń przez standardowe wejście), `HtmlOnly` (argument `toHtml`: wynikiem jest sam plik HTML), `None` (tylko zgłasza błąd dla każdego pliku). |
| `Html2Pdf.ConverterProfile` | `Html2Pdf\ConverterProfile.cs` | Ustawienia zewnętrznego konwertera z `Export/CLI` i jego kontenera (`<wkhtmltopdf>` itp.): argumenty po wypełnieniu pól, `<SessionMode>` (kodowanie, wzorce komunikatów), limit bezczynności, interwał sprawdzania. Zawiera wbudowane ustawienia wkhtmltopdf. |
| `Html2Pdf.PageFormat` | `Html2Pdf\PageFormat.cs` | Rozmiar strony z `<Export>`, wspólny dla wszystkich konwerterów: nazwa formatu (`<PageSize>`, domyślnie A4) przełożona na wymiary w calach (WebView2 ma tylko `PageWidth`/`PageHeight`, domyślnie Letter) albo format niestandardowy (`<PageWidth>` + `<PageHeight>`). |
| `StepfileLogger` | `StepfileLogger.cs` | Raportowanie „krok po kroku” postępu zadania wsadowego (pliki w folderze `<stepfiles>`). Współpracuje z klasą `StepwiseBatch` w kodzie VBA programu Connector. |
| `SingleInstance` | `SingleInstance.cs` | Tryb interaktywny: ponowne uruchomienie z identycznymi argumentami w tej samej sesji Windows (nazwany `Mutex` `Local\InvoiceViewer-<skrót ścieżki programu i argumentów>`) tylko wysuwa na wierzch okno pierwszej instancji (nazwane zdarzenie `…-activate`) i kończy działanie. |
| `AboutBox` | `AboutBox.cs` | Okno „O programie” – dane pobiera z atrybutów zestawu (`Properties\AssemblyInfo.cs`). |

Teksty interfejsu są w `Labels.xml` (element = klucz, elementy potomne `<pl>`, `<en>`), pobierane przez
`Program.Label("Klucz")`. Podpowiedzi kontrolek mają klucze `CtrlTooltip.<nazwaKontrolki>`.

## Przepływ danych

```
 <XMLdir>\*.xml|*.invld|*.err ──► Invoice ──XSLT (Program.Layout)──► <HTMLdir>\*.html ──► WebView2 (panel HTML)
 <PDFdir>\*.pdf  ───────────────────────────────────────────────────────────────────► WebView2 (panel PDF)
```

- Pliki w `<XMLdir>` i `<PDFdir>` są parowane po nazwie (bez rozszerzenia).
- Plik HTML jest tworzony przy pierwszym „zajrzeniu” do faktury (to umożliwia zmianę arkusza transformacji w trakcie pracy).
- Parametry arkusza XSLT przekazuje `XsltArgumentList` (argument `toXslt`, element `<Logo>`, sekcja `<Export>`).
- Opcja `line-breaks` zamienia w `<body>` wynikowego HTML sekwencje CRLF na `<br/>`
  (`Program.XmlToHtmlString()`); przy edycji `Invoice.SetField()` zamienia `<br>` z powrotem na CRLF.
- Plik `*.err`/`*.invld` może zawierać element `Error` (bez przestrzeni nazw) z opisem błędu
  i `Error/XPath`. Program oznacza wskazany element atrybutem `tag="error"`, a arkusz `IV.xslt` go
  wyróżnia i przewija do niego widok. Błąd jest pokazywany na żółtym pasku nad panelem HTML
  (pasek ma miejsce na dwa wiersze i sam zawija tekst; ewentualne linie `Description` są łączone w jedną, rozdzielone spacją).
- Uszkodzony plik `X.xml` (błąd składni XML) w trybie interaktywnym: gdy konfiguracja ma element `<ImportErrorTemplate>`,
  program zmienia jego rozszerzenie na `X.bad` i zapisuje obok `X.err` utworzony wg tego szablonu
  (`Program.ReplaceWithErrorFile()`). Gdy elementu nie ma, gdy `X.bad` lub `X.err` już istnieje albo gdy błąd jest innego
  typu (np. brak pliku z listy `@plik`) – plik jest pomijany i wymieniony w ostrzeżeniu przy starcie. Polecenie „Usuń”
  usuwa także `X.bad`. Tryb wsadowy pozostaje bez zmian (raport `*.fail`).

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
ujmij w cudzysłów. 
>[!IMPORTANT]
>Wszystkie ścieżki względne w argumentach programu są względem katalogu, w którym znajduje się `InvoiceViewer.exe` (a nie względem bieżącej ścieżki wywołującego).

>[!NOTE] 
>Ścieżka kończąca się `\` przed zamykającym cudzysłowem musi mieć
podwójny ukośnik (`"C:\Dane\\"`) – inaczej `\"` zostanie potraktowane jako literalny cudzysłów.

| Argument | Opis |
|---|---|
| `mode about\|editor\|viewer` | Tryb pracy. Brak argumentu = `about` (tylko okno „O programie”). `editor` pozwala na edycję. |
| `lang pl\|en` | Język interfejsu (domyślnie `pl`). |
| `config "path"` | Alternatywny plik konfiguracji (domyślnie `Config.xml` obok `*.exe`). Ścieżki względne – względem `*.exe`. |
| `open "filename"` | Tylko jeden dokument (nazwa bez ścieżki i rozszerzenia). Ukrywa listę; w `viewer` także dolny panel. |
| `toXslt "nazwa:wartość[;nazwa:wartość]"` | Parametry dla arkusza XSLT, np. `toXslt "numer-KSeF:7781464139-20231018-9155AA090E22-97"`. Nazwę od wartości oddziela pierwszy dwukropek (wartość może zawierać dwukropki, ale nie średniki). |
| `options "opcja[;opcja]"` | Flagi: `line-breaks` (CRLF → `<br/>`), `browserUI` (włącza skróty i menu kontekstowe przeglądarki). |
| `reset settings` | Ignoruje zapisany stan UI użytkownika (domyślny rozmiar okna z pliku konfiguracji). |
| `transform "path"` | Tworzy plik HTML dla wskazanego XML (do `<HTMLdir>`) i kończy działanie. Narzędzie do pracy nad XSLT: HTML taki jak w oknie programu (ze skryptem edycji, bez ustawień `<Export>`). |
| `toPDF "maska"` / `toPDF @"plik"` | Tryb wsadowy: tworzy PDF dla plików z `<XMLdir>` (maska, `*` = wszystkie `*.xml`) lub z listy nazw w pliku tekstowym (`@`). Wymaga `mode viewer`. |
| `toHtml "maska"` / `toHtml @"plik"` | Jak `toPDF`, ale bez konwersji na PDF: w folderze wynikowym pozostają pliki HTML – te same, z których `toPDF` tworzy PDF (z ustawieniami `<Export>`, bez skryptów). Nie potrzebuje WebView2. Z folderu wynikowego usuwa tylko poprzednie `<nazwa>.html` (`toPDF` usuwa `<nazwa>.*`), więc po `toPDF` można je zapisać obok plików PDF. Nie można go podać razem z `toPDF`. |
| `srcDir "path"` | Tylko z `toPDF`/`toHtml`: nadpisuje `<XMLdir>`. |
| `dstDir "path"` | Obowiązkowy z `toPDF`/`toHtml` (folder wynikowy; zastępuje `<HTMLdir>`, który jest folderem na pliki tymczasowe sesji interaktywnych). Brak: błąd, kod wyjścia 1. |
| `sid "id"` | Identyfikator sesji dla raportowania „krok po kroku” (`StepfileLogger`). |
| `htmlToPdfCmd "exe[;[args] ['*html*'] ['*pdf*']]"` | Zewnętrzny konwerter HTML→PDF (ustawienia – w kontenerze `Export/CLI/<nazwa exe>`, por. [Tryb wsadowy](#tryb-wsadowy-html--pdf)). Argumenty `args` są umieszczane **za** argumentami z konfiguracji (`<ArgsPrefix>`, `<Arguments>`), więc mogą je nadpisać. Znaczniki `'*html*'`, `'*pdf*'` są dopisywane automatycznie, jeżeli ich brak (w trybie responsywnym stdin są pomijane – ścieżki idą przez stdin); apostrofy zamieniane na cudzysłowy. |
| `localUserDataFolder "path"` | Folder danych WebView2 (domyślnie `%LocalAppData%`; program tworzy w nim `InvoiceViewer\`). |
| `userSettingsFolder "path"` | Folder stanu UI (domyślnie `%AppData%`; program tworzy w nim `InvoiceViewer\`). |

Przykłady (uruchamiane w folderze programu, np. `InvoiceViewer\bin\Debug`):

```
:: tryb interaktywny (z edycją)
InvoiceViewer.exe mode editor config "..\..\Config.xml" options "line-breaks"

:: tryb wsadowy (natywna konwersja za pomocą ukrytego okna z WebView2)
InvoiceViewer.exe mode viewer config "..\..\Config.xml" options "line-breaks" srcDir "..\..\..\tests\data\xmls\\" dstDir "..\..\..\tests\data\batch_results\\" toPDF *

:: tryb wsadowy z zewnętrznym konwerterem
InvoiceViewer.exe mode viewer config "..\..\Config.xml" options "line-breaks" srcDir "..\..\..\tests\data\xmls\\" dstDir "..\..\..\tests\data\batch_results\\" toPDF * htmlToPdfCmd "C:\Program Files\wkhtmltox\bin\wkhtmltopdf.exe"
```

Nowe argumenty obsługuj w `Program.Main()`; nowe opcje – w `switch` dla `options`.

## Plik konfiguracji (Config.xml)

Przykład z komentarzami: `InvoiceViewer\Config.xml`.  
>[!NOTE]
>Wszystkie ścieżki względne w pliku konfiguracji są względem katalogu, w którym znajduje się `InvoiceViewer.exe` (a nie względem pliku konfiguracji).

Główne elementy (wszystkie z kontenera `<config>`):

| Element | Opis |
|---|---|
| `<XMLdir>` | Folder z dokumentami `*.xml`/`*.invld`/`*.err`. Zakończ `\`. |
| `<PDFdir>` | Folder z oryginałami PDF (te same nazwy plików). Zakończ `\`. |
| `<HTMLdir>` | Folder na tymczasowe pliki HTML (tworzony, jeżeli nie istnieje). Dozwolone `%zmienne%`. Lokalny folder wyłącznie na pliki tymczasowe programu, najlepiej podfolder `%temp%` (program usuwa z niego pliki `*.html` – por. [Pliki i foldery robocze](#pliki-i-foldery-robocze)). |
| `<StampedDir>` | Opcjonalny: PDF-y „ostemplowane” kodami QR; jeżeli istnieje plik bieżącej faktury, eksport używa go zamiast generować PDF. |
| `<XSLfile name="…" editable="0\|1">` | Arkusz transformacji (może wystąpić wiele razy – lista wyboru nad panelem HTML). Wariant wielojęzyczny: elementy potomne `<Base>` i `<Country variant="en">default</Country>`, `<Country variant="pl">PL</Country>`… |
| `<XSDfile>`, `<XSDns>` | Schemat (tylko główny plik) i przestrzeń nazw – do walidacji przy edycji. |
| `<EditableFields>` | Lokalne nazwy edytowalnych pól, rozdzielane `;` (także po ostatnim!). Pola liczbowe z prefiksem `#`. |
| `<DoNotModify>` | Kontenery wyłączone z edycji: nazwy lokalne lub XPath (zaczynające się od `//`, prefiks `ksf:` = `<XSDns>`). Zakończ `;`. |
| `<Logo>` | Alternatywne logo (plik HTML jak `images\logo.html`), ścieżka względem `*.exe`. |
| `<stepfiles>`, `<filesEncode>` | Folder raportów „krok po kroku” i kodowanie plików tekstowych: listy faktur dla `toPDF @plik` i raportów (domyślnie `utf-8`; akceptowana jest też nazwa `<stepfilesEncode>`). |
| `<ImportErrorTemplate>` | Opcjonalny: szablon pliku `*.err`, zastępującego w trybie interaktywnym uszkodzony plik `*.xml` (por. [Przepływ danych](#przepływ-danych)). Zawiera tekst XML jednego elementu (np. `<Faktura xmlns="{XSDns}">` z `<Error>`), ujęty w obowiązkową sekcję `<![CDATA[`…`]]>` (plik konfiguracji pozostaje czytelny w przeglądarce, a szablon jest wczytywany jako XML dopiero po wypełnieniu pól – np. `xmlns="{XSDns}"`; bez CDATA program zgłasza błąd konfiguracji). Pola: `{nazwa}` – wartość elementu konfiguracji, `{Label.nazwa}` – tekst z `Labels.xml` (w bieżącym języku), `{*errno*}` – kod błędu (HResult, hex), `{*message*}` – komunikat. Komentarze i odstępy na początku/końcu linii są pomijane, a linie tekstu – łączone w jedną (rozdzielone spacją). |
| `<UI>` | `listWidth`, `noHTML`/`noPDF` (atrybut `reversible`), `allowDeleteCommand`, `btnSave`/`btnCopy`/`btnSend` (atrybuty `pdf`, `to`), `btnPrint`, oraz domyślna geometria okna (`width`, `height`, `left`, `top`, `zoomPDF`, `zoomHTML`, `splitter`). |
| `<Export>` | Ustawienia „wydruku” do PDF (wymiary w calach): `HeaderExtraSpace`, `HeaderAndFooter`, `Landscape`, `Margin*`, `ScaleFactor`, `PageSize` (nazwa formatu: A0–A10, B0–B10, Letter, Legal, Tabloid; domyślnie A4 – dla wszystkich konwerterów, w WebView2 zamieniana na wymiary przez `Html2Pdf.PageFormat`; nieznana nazwa = błąd konwersji w WebView2), `PageWidth`/`PageHeight` (oba > 0: format niestandardowy, ma pierwszeństwo przed `PageSize`); podsekcja `<CLI>` – `Timeout` (sekundy bezczynności konwertera; akceptowany też dawny zapis `Timeout/IdleSeconds`), `CheckInterval` (opcjonalny: co ile milisekund sprawdzany jest stan konwertera i kompletność pliku PDF, domyślnie 50; akceptowany też dawny zapis `Timeout/CheckMiliseconds`) oraz kontenery konwerterów (np. `<wkhtmltopdf>`: `ScaleCorrection`, `Arguments`, `SessionMode`) – por. [Tryb wsadowy](#tryb-wsadowy-html--pdf). `HeaderAndFooter` i `FooterUri` dotyczą tylko WebView2. |

Uwagi:
- `HeaderExtraSpace` jest mnożony przez `ScaleFactor`; używa go także eksport do HTML – ustaw 0, gdy nie używasz PDF.
- `Config.xml` w repozytorium wskazuje na dane testowe (`tests\data\`, `XSLT\`, `XSD\`, ścieżki względne do `InvoiceViewer\bin\Debug` lub `\Release`).
  Własną konfigurację (np. z folderami produkcyjnymi) zapisz w `InvoiceViewer\Config.local.xml` – ten plik jest ignorowany przez git –
  i wskaż ją argumentem `config`, np. w *Project → Properties → Debug*: `config "..\..\Config.local.xml"`.
  Test wsadowy używa osobnej konfiguracji `tests\Config.Test.xml` (argument `config`, np. `config ..\..\..\tests\Config.Test.xml`).

## Tryb wsadowy (HTML → PDF)

Przy `toPDF` program wybiera metodę konwersji (`Html2Pdf.Converter`):

1. `htmlToPdfCmd` podany w argumentach → program z tego argumentu;
2. w przeciwnym razie, gdy obok `InvoiceViewer.exe` leży `wkhtmltopdf.exe` → ten program;
3. w przeciwnym razie – ukryte okno `MainForm` i `WebView2.PrintToPdfAsync()`.

Dla programu z punktu 1 lub 2 `ConverterProfile.Load()` szuka w `Export/CLI` kontenera o nazwie pliku `*.exe` (bez rozszerzenia,
małymi literami, spacje → `_`; np. `<wkhtmltopdf>`). Gdy kontener zawiera `<SessionMode>` → `ExternalSession` (tryb responsywny stdin),
inaczej → `External` (proces dla każdego pliku). Bez kontenera: `External` tylko z argumentami z `htmlToPdfCmd`; wyjątek – wkhtmltopdf,
dla którego program ma wbudowane ustawienia (`ConverterProfile.DefaultWkHtmlToPdf`, takie jak w `Config.xml`).

Linia poleceń konwertera: `[<ArgsPrefix>] [<Arguments>] [args z htmlToPdfCmd]` (`External`: `[<Arguments>] [args] "*html*" "*pdf*"`).
Tekst `<Arguments>`/`<ArgsPrefix>` (`ConverterProfile.ExpandArguments()`): linie łączone spacją, odstępy i tabulacje na brzegach
pomijane, komentarz `//` do końca linii (gdy rozpoczyna linię lub poprzedza go odstęp, poza cudzysłowem – `http://` nie jest komentarzem).
Pola: `{MarginTop}`, `{MarginBottom}`, `{MarginLeft}`, `{MarginRight}` (z `<Export>`), `{Zoom}`
(`ScaleFactor` × `ScaleCorrection`, 2 miejsca), `{Orientation}` (`portrait`/`landscape`), `{PageSize}` albo `{PageWidth}`/`{PageHeight}`
(`PageFormat`: dla formatu nazwanego tylko `{PageSize}`, dla niestandardowego tylko wymiary – więc w `<Arguments>` mogą być linie z obydwoma wariantami);
liczby z kropką. Wielkość liter ma znaczenie, inne `{...}` (np. pola nagłówka konwertera) zostają bez zmian. Linia z polem bez wartości
(np. brak `<MarginTop>`) jest pomijana w całości.
Pole `{Path:ścieżka}` (`ExpandPath()`) daje pełną ścieżkę: `Path.GetFullPath(Program.FullPath(...))`, czyli zmienne środowiskowe,
ścieżka względna od folderu programu i normalizacja `..\`. Proces konwertera nie ma ustawianego `WorkingDirectory`, więc ścieżka względna
podana bez tego pola byłaby liczona od folderu bieżącego wywołującego. Oba rodzaje pól są zastępowane jednym wyrażeniem regularnym
(wstawiona ścieżka nie jest ponownie przeszukiwana); ścieżka nie może zawierać `}`. Błędna ścieżka → `ArgumentException`
(`Exception.InvalidPathField`); istnienia pliku program nie sprawdza.
Przykład: `tests\Config.Test.xml` – `--user-style-sheet "{Path:..\..\..\tests\WkhtmlFix.css}"`. wkhtmltopdf traktuje ten plik jako
arkusz użytkownika, a ten przegrywa ze stylami pliku HTML, więc jego reguły muszą mieć `!important`.

Sesja poleceń (`ExternalSession`): proces startuje przy pierwszym pliku (i po każdym zakończeniu procesu), stdin/stdout/stderr są przekierowane
(wyjścia czytane w osobnych wątkach), kodowanie `<Encoding>` (`ANSI` = `Encoding.Default`, domyślnie UTF-8 bez BOM). Gdy jest wzorzec `<Ready>`,
program czeka na pasującą linię. Dla każdego pliku wysyła linię `"in.html" "out.pdf"` (separator `/`) i zbiera komunikaty do:
linii pasującej do `<Done>` (sukces – i tak sprawdzany jest kompletny PDF) lub `<Error>` (błąd, konwerter działa dalej), zakończenia procesu
(wkhtmltopdf po błędzie) albo przekroczenia `<Timeout>` sekund bezczynności (brak komunikatów i wzrostu czasu procesora – proces jest zatrzymywany).
Bez wzorca `<Done>` sukcesem jest kompletny plik PDF. Komunikaty konwertera trafiają do raportu `*.fail`. Ścieżka, której nie da się
zapisać w kodowaniu konwertera, daje `*.fail` bez wysyłania polecenia. Po ostatnim pliku program zamyka stdin i czeka na zakończenie procesu.

Przy `toHtml` używany jest „procesor” `HtmlOnly` (ta sama pętla `Converter.ToPdf()`, bez konwersji i bez usuwania pliku HTML).

WebView2 nie działa w sesji bez zalogowanego użytkownika (konto SYSTEM, harmonogram zadań –
`Program.runningAsSystemUser`, `SessionId == 0`). W takim środowisku użyj wkhtmltopdf lub `htmlToPdfCmd`.
W trybie wsadowym (`toPDF`, `toHtml`, `transform`) oraz w sesji bez użytkownika program **nie wyświetla żadnych okien dialogowych**
(mogłyby zawiesić skrypt uruchomiony z harmonogramu). Błąd, który przerywa działanie (np. konfiguracja, argumenty,
arkusz XSLT, inicjalizacja WebView2, nieprzechwycony wyjątek), jest zgłaszany na standardowe wyjście, do pliku
`_InvoiceViewer.fail` w folderze raportów „krok po kroku” (gdy podano `sid`) i kodem wyjścia **1**
(`Program.FatalErrorExitCode`). Błędy pojedynczych faktur trafiają tylko do ich plików `*.fail` – kod wyjścia pozostaje 0.
`transform`: kod wyjścia 1, gdy nie udało się utworzyć pliku HTML.

>[!WARNING]
>Przekierowane wyjście konwertera (stdout, stderr) trzeba czytać na bieżąco, w osobnych wątkach (`ExternalSession.StartReader()`).
>Nieczytany bufor wyjścia blokuje konwerter – dawna klasa `WkHtmlToPdf` „zacinała się” przez to co kilka plików przy `--log-level info`.

Wynik każdego konwertera jest sprawdzany tak samo (`ExProcessor.IsCompletePdf`): plik PDF musi dać się otworzyć
na wyłączność (konwerter już go zamknął), zaczynać się od `%PDF-` i mieć znacznik `%%EOF` w ostatnim 1 KB.
Przed konwersją usuwany jest ewentualny stary plik PDF o tej samej nazwie. `External`: kod wyjścia 0 nie wystarcza –
program czeka na kompletny PDF co najwyżej `<Timeout>` sekund (np. gdy wywołany został skrypt `*.cmd`, który zakończył się
przed właściwym konwerterem), inaczej zapisuje `*.fail`. WebView2: po `PrintToPdfAsync()` czeka co najwyżej 2 s.

## Pliki i foldery robocze

- `%LocalAppData%\InvoiceViewer\` – dane WebView2 (`EBWebView`, ~13–40 MB). Można usunąć – zostaną odtworzone.
- `%AppData%\InvoiceViewer\UserSettings.xml` – geometria okna, osobno dla każdego pliku konfiguracji.
- `<HTMLdir>` – tymczasowe pliki HTML (podglądy faktur). Przy budowaniu listy faktur program usuwa z niego poprzednie
  wersje plików dla przetwarzanych dokumentów, a przy zmianie arkusza XSLT – wszystkie pliki `*.html`
  (tylko pliki; podfoldery i pliki innych typów pozostają). Sesja interaktywna usuwa wszystkie pliki `*.html`
  także przy starcie i po zamknięciu okna, o ile w tej samej sesji Windows nie działa inna instancja programu
  (`Program.ClearTempFolderIfSingleInstance()`; zadania wsadowe z harmonogramu działają na innym koncie, z innym `%temp%`).
  Dlatego `toPDF`/`toHtml` wymagają folderu wynikowego `dstDir`. `transform` zapisuje wynik w `<HTMLdir>` swojej
  konfiguracji i nie sprząta całego folderu (usuwa tylko poprzednią wersję tego pliku) – przy pracy nad XSLT używaj konfiguracji z osobnym `<HTMLdir>`.

## Wdrożenie (pliki wynikowe)

Program jest „przenośny” („portable”) – wystarczy skopiować do folderu:

- `InvoiceViewer.exe`, opcjonalnie `InvoiceViewer.exe.config`,
- `Microsoft.Web.WebView2.Core.dll`, `Microsoft.Web.WebView2.WinForms.dll`, folder `runtimes\`,
- `Labels.xml`, `Config.xml` (lub inny plik wskazywany argumentem `config`),
- opcjonalnie `wkhtmltopdf.exe` (z [oficjalnej dystrybucji](https://wkhtmltopdf.org/downloads.html); nie jest dołączany do programu).

Z wyniku kompilacji można pominąć pliki `Microsoft.Web.WebView2.*.xml` (dokumentacja IntelliSense).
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

## Dokumentacja użytkownika

Instrukcja użytkownika („KSeF Invoice Viewer.doc”) jest utrzymywana przez autora poza repozytorium; jej wersja PDF to `docs\Invoice Viewer.pdf`.

## Konwencje

- Każdy plik `*.cs` zaczyna się nagłówkiem licencji MPL-2.0 (wzór w dowolnym istniejącym pliku `*.cs`).
  Wyjątek: pliki generowane automatycznie (`Properties\*.Designer.cs`). Pliki `*.xml` i `*.xslt` nie mają
  nagłówka – użytkownicy mogą je swobodnie dostosowywać.
- Arkusz `XSLT\Custom\IV*.xslt` jest kopią – jego projekt jest prowadzony osobno.
- Komentarze w kodzie i komunikaty – po polsku; teksty interfejsu wyłącznie w `Labels.xml` (pl i en).
- Każdą zmianę funkcjonalną opisz w `InvoiceViewer\Spis zmian.txt` (data, wersja, zmienione moduły, szczegóły)
  i podnieś `AssemblyVersion`/`AssemblyFileVersion` w `Properties\AssemblyInfo.cs`.
- Nowe ustawienia konfiguracji dodawaj z komentarzem do przykładowego `Config.xml` i opisz w instrukcji użytkownika.
