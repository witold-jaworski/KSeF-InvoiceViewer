// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Configuration;
using System.IO;
using System.Linq;
using System.Windows.Forms;
using System.Xml;
using System.Xml.Xsl;
using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;
using System.Security;
/*
* Program do wizualizacji i edycji faktur KSeF
*/
namespace InvoiceViewer
{

	//Prosta pomocnicza struktura z ustawieniami dla głównego okna programu
	//(nie opłacało się tworzyć dla niej oddzielnego pliku)
	public struct VisualSettings
	{
		public bool listVisible;        //Czy wyświetlać listę (z lewej strony okna programu)
		public bool buttonsVisible;     //Czy wyświetlać panel z przyciskami u dołu okna programu
		public bool editEnabled;        //Czy wyświetlać przycisk [Zmień]?
		public bool browserUI;          //Czy włączyć skróty klawiszowe i menu kontekstowe?
		public bool printToPDF;			//Czy wydrukować załadowaną stronę do PDF i zamknąć program?
	}

	internal static class Program
	{
		/// <summary>
		/// The main entry point for the application.
		/// </summary>
		private const string DefaultConfigFileName = "Config.xml"; //Domyślna nazwa pliku z konfiguracją programu
		private static string ConfigFileName; //Nazwa pliku konfiguracji (może ją nadpisać argument config:)
		private static string LabelsFileName = "Labels.xml"; //Nazwa pliku z tekstami programu
		private static string LocalUserDataFolder = null; //niestandardowy folder na dane komponentu WebView2 (domyślnie: LocalApplicationData)
		private static string UserSettingsFolder = null;  //niestandardowy folder na zapis stanu użytkownika (domyślnie: ApplicationData)	
		private static string mode = "editor"; //Domyślny tryb działania
		private static string lang = "pl";	   //domyślny język	programu
		private static XmlDocument config = null; //konfiguracja (dokument XML)
		private static XmlDocument labels = null; //konfiguracja (dokument XML z tekstami programu)
		private static readonly XsltArgumentList xsltArgs = new XsltArgumentList(); //ew. lista parametrów arkusza transformacji
		private static readonly Collection<Program.Layout> layouts = new Collection<Program.Layout>(); //lista dostępnych arkuszy transformacji
		private static int currentLayout = 0; //Numer aktualnego layout (domyślnie: pierwszy)
		private static StepfileLogger batchLogger; //Wykorzystywany do ewentualnego raportowania "step-by-step" przetwarzania wsadowego
												   //(por. właściwość BatchLogger)
		private static bool insertLineBreaks = false; //Czy zamieniać napotkane w wynikowym HTML sekwencje CRLF na </br> ?
		private static string batchClearExtension = ".*"; //Które pliki <nazwa faktury>.* usuwać z folderu HTMLdir przed przetworzeniem (por. CreateInvoicesList())

		[STAThread]
		static void Main(string[] args)
		{
			Application.EnableVisualStyles();
			Application.SetCompatibleTextRenderingDefault(false);

			Args progArgs = new Args(args); //inicjalizacja słownika argumentów programu

			//Tryb wsadowy (toPDF, toHtml, transform): program nie może wyświetlić żadnego okna dialogowego, bo mógłby "zawisnąć"
			//(np. uruchomiony ze skryptu przez harmonogram zadań). Ustal to przed czymkolwiek, co może zgłosić błąd:
			IsBatch = progArgs.ContainsKey("toPDF") || progArgs.ContainsKey("toHtml") || progArgs.ContainsKey("transform");
			if (progArgs.ContainsKey("sid")) batchSessionId = progArgs["sid"];

			//Wyjątki nieprzechwycone w obsłudze zdarzeń okna (np. inicjalizacja WebView2) i w innych wątkach.
			//(Domyślnie WinForms wyświetla wtedy własne okno dialogowe - w trybie wsadowym zastępujemy je raportem błędu)
			Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
			Application.ThreadException += OnThreadException;
			AppDomain.CurrentDomain.UnhandledException += OnUnhandledException;

			//Tryb interaktywny: ponowne uruchomienie z identycznymi argumentami (np. podwójne kliknięcie, gdy program długo się ładuje)
			//tylko wysuwa na wierzch okno pierwszej instancji i kończy działanie - niczego nie usuwając z HTMLdir (por. SingleInstance.cs)
			bool aboutOnly = args.Length == 0 || (progArgs.ContainsKey("mode") && progArgs["mode"] == "about");
			if (!IsBatch && !aboutOnly && !SingleInstance.Acquire(args)) return;
									   //Ustawienia:
			SerializableSettings serializedSettings = null;
			//Domyślne ustawienia okna:
			VisualSettings visualSettings = new VisualSettings { buttonsVisible = true,
																 listVisible = true,
																 editEnabled = false, 
																 browserUI = false,
																 printToPDF = false}; 
			string invoiceFileMask = "*"; //Domyślnie: pokaż wszystkie faktury z folderu źródłowego
			Html2Pdf.Converter converter = null;

			try
			{
				//załadowanie pliku z etykietami programu
				LabelsFileName = FullPath(LabelsFileName); //zapamiętujemy dla ew. komunikatu o błędzie w FindInConfigFile
				labels = LoadXmlFile(LabelsFileName);

				//Ustalenie języka programu
				if (progArgs.ContainsKey("lang")) lang = progArgs["lang"]; else lang = "pl";

				//Teraz, gdy znamy język komunikatów: zgłoś ewentualne błędy w argumentach (klucz bez wartości, powtórzony klucz)
				progArgs.Validate();

				//Ustalenie trybu pracy programu (gdy wywołany bez parametru - pokaż okno About i do widzenia)
				if (progArgs.ContainsKey("mode")) mode = progArgs["mode"]; else mode = "about";

				/* --------------- analiza ewentualnych argumentów z linii poleceń ---------------- */
				//Załaduj konfigurację programu 
				if (progArgs.ContainsKey("config")) //Plik z konfiguracją można nadpisać parametrem config:
				{
					ConfigFileName = FullPath(progArgs["config"]);
				}
				else 
				{
					ConfigFileName = FullPath(DefaultConfigFileName);
				}

				if (progArgs.ContainsKey("localUserDataFolder")) //folder roboczy dla WebView2
				{
					LocalUserDataFolder = FullPath(progArgs["localUserDataFolder"]);
				}
				else
				{
					LocalUserDataFolder = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
				}

				if (progArgs.ContainsKey("userSettingsFolder")) //folder do zapisywania stanu UI (per user)
				{
					UserSettingsFolder = FullPath(progArgs["userSettingsFolder"]);
				}
				else
				{
					UserSettingsFolder = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
				}

				//Załaduj konfigurację programu
				config = LoadXmlFile(ConfigFileName);
				// (zmienną ConfigFileName zachowujemy dla ew. komunikatu o błędzie w FindInConfigFile)

				LoadHtmlLayouts();//Załaduj zdefiniowane w pliku konfiguracji arkusze transformacji

				if (progArgs.ContainsKey("reset") && progArgs["reset"] == "settings") 
				{
					serializedSettings = new SerializableSettings(config, ConfigFileName, true); //nie wczytuj danych
				}
				else
				{ 
					if (serializedSettings == null) serializedSettings = new SerializableSettings(config, ConfigFileName);
				}

				//Czy w ustawieniach jest jakieś logo do podmiany?
				if (serializedSettings.ValueOf(".", "Logo") != null) 
				{
					Uri uriLogo = new Uri(FullPath(serializedSettings.ValueOf(".", "Logo")));
					SetXsltArg(xsltArgs, "plik-logo", uriLogo.AbsoluteUri);
				}


				//Czy program wywołano dla wyświetelnia pojedynczego pliku?
				if (progArgs.ContainsKey("open"))
				{
					invoiceFileMask = Path.GetFileNameWithoutExtension(progArgs["open"]) + ".*"; //Ustaw maskę tak, by wybrany został tylko wskazany plik
					visualSettings.listVisible = false;
				}

				//Czy program wywołano dla zapisania wsadowego wygenerowania wizualizacji pliku(ów) do PDF (toPDF) lub HTML (toHtml)?
				//(toHtml: te same pliki HTML, z których powstają pliki PDF - tylko bez konwersji na PDF)
				bool toHtml = progArgs.ContainsKey("toHtml");
				if (toHtml && progArgs.ContainsKey("toPDF"))
					throw new ArgumentException(Label("Exception.Argument.Exclusive", new Args { { "%arg%", "toPDF" }, { "%arg2%", "toHtml" } }));

				if (progArgs.ContainsKey("toPDF") || toHtml)
				{
					//Folder wynikowy jest obowiązkowy: HTMLdir jest folderem na pliki tymczasowe sesji interaktywnych (które go sprzątają)
					if (!progArgs.ContainsKey("dstDir"))
						throw new ArgumentException(Label("Exception.Argument.Required", new Args { { "%arg%", "dstDir" }, { "%arg2%", toHtml ? "toHtml" : "toPDF" } }));

					invoiceFileMask = progArgs[toHtml ? "toHtml" : "toPDF"];
					if (invoiceFileMask.StartsWith("@"))
					{
						//To ścieżka do pliku z listą faktur - obsłużymy ją w CreateInvoicesList()
					}
					else //Tak, to regularna maska:
					{    //Aby nie przetwarzać jakichś plików *.err czy *.invld
						if (Path.GetExtension(invoiceFileMask) == "") invoiceFileMask += ".xml"; 
					}

					//Parametr visualSettings jest związane tylko z WebView2:
					visualSettings.printToPDF = true;

					//przeniesienie ustawień z pliku konfiguracji do listy parametrów xsltArgs (wykorzystywane przez arkusza transformacji XML->HTML) 
					serializedSettings.AppendFileExportSettings(xsltArgs); 

					if (progArgs.ContainsKey("sid")) CreateBatchLogger(progArgs["sid"]);

					//Ewentualna podmiana kluczowych ścieżek konfiguracji programu:
					if (progArgs.ContainsKey("srcDir")) //Ewentualne srcDir nadpisuje na czas wykonywania XMLdir:
								SetInConfigFile(config, "XMLdir", progArgs["srcDir"]);

					if (progArgs.ContainsKey("dstDir")) //Ewentualne dstDir nadpisuje na czas wykonywania HTMLdir:
						SetInConfigFile(config, "HTMLdir", progArgs["dstDir"]);

					//toHtml: z folderu wynikowego usuwaj tylko poprzednie pliki *.html (aby nie usunąć plików PDF, utworzonych tam wcześniej przez toPDF)
					if (toHtml) batchClearExtension = ".html";

					//Stwórz konwerter wsadowy (wykorzytuję go trochę jak flagę - gdy nie jest null to znaczy, że wybrano opcję toPDF lub toHtml)
					converter = new Html2Pdf.Converter(progArgs, serializedSettings, htmlOnly: toHtml);
				}

				if (progArgs.ContainsKey("toXslt"))
				{
					Args toXslt = new Args(progArgs["toXslt"]);
					toXslt.ToXslArgs(xsltArgs);
				}

				if (progArgs.ContainsKey("options"))
				{
					string[] options = progArgs["options"].Split(';'); //Opcje to teksty rozdzielane średnikami
					foreach (string opt in options)
					{
						switch(opt) 
						{
							case "browserUI":
								visualSettings.browserUI = true;
								break;
							case "line-breaks":
								insertLineBreaks = true;
								break;
								//poniżej dodaj obsługę kolejnych opcji, o ile się pojawią
						}
					}					
				}

				{   //Upewnijmy się, że istnieją foldery na pliki robocze programu:
					foreach (var path in new string[]    {
															Program.UserDataPath(local: true), //%LocalAppdata%\InfoViewer na pliki przeglądarek WebView2
															FilePath("HTMLdir")				   //np. %Temp%\InvoiceViewer na pliki html faktur
														})
					{
						if (!Directory.Exists(path)) Directory.CreateDirectory(path);
					}
				}

				//Czy wywołano dla stworzenia wersji HTML pojedynczego pliku? (to taki tryb "wsadowy")
				if (progArgs.ContainsKey("transform"))
				{
					//stwórz wskazany plik. Gdy się nie udało (brak pliku, błąd XML lub transformacji) - kod wyjścia programu sygnalizuje błąd:
					if (CreateInvoicesList(Path.GetFileNameWithoutExtension(progArgs["transform"]) + ".*", isBatch: true).Count == 0)
						Environment.ExitCode = FatalErrorExitCode;
					return; //i koniec działania!
				}

				switch (mode)
				{
					case "about":
							AboutBox about = new AboutBox();
							about.ShowDialog();
							return;
					case "viewer":
							//Gdy mamy tylko wyświetlić pojedynczy plik - ukryj panel z przyciskami
							if (progArgs.ContainsKey("open")) visualSettings.buttonsVisible = false;
						break;
					case "editor":
						//przepuszamy dalej - do otwarcia okna
						visualSettings.editEnabled = true;
						break;
					default:
						throw new ArgumentException(Label("Exception.Argument.Mode", new Args{ { "%arg%", mode } }));
				}

				if(converter != null && converter.Enabled)
				{
					converter.ToPdf(CreateInvoicesList(invoiceFileMask, isBatch: true));
				}
				else
				{
					ClearTempFolderIfSingleInstance(); //przed sesją: np. pliki pozostawione przez przerwaną sesję
					/* --------------------- wyświetlenie głownego okna programu --------------------- */
					var mainForm = new MainForm(CreateInvoicesList(invoiceFileMask, isBatch: visualSettings.printToPDF), serializedSettings, visualSettings);
					if (!IsBatch) mainForm.Shown += (sender, e) => SingleInstance.ListenForActivation(mainForm);
					Application.Run(mainForm);
					//Application.Run(new TestForm());
					ClearTempFolderIfSingleInstance(); //po sesji (okno i przeglądarki WebView2 są już zamknięte)
				}
			}
			catch (Exception ex)
			{
				ReportFatalError(ex);
			}
		}

		//true, gdy program działa w trybie wsadowym (argument toPDF lub transform): nie wolno wtedy wyświetlać okien dialogowych
		public static bool IsBatch { get; private set; } = false;
		private static string batchSessionId = null; //wartość argumentu sid (o ile podano)

		//Kod wyjścia programu w przypadku błędu, który uniemożliwił przetwarzanie (w trybie wsadowym)
		//(błędy pojedynczych faktur są raportowane w plikach *.fail i nie zmieniają kodu wyjścia - pozostaje 0)
		public const int FatalErrorExitCode = 1;

		//Zgłasza błąd, który przerywa działanie programu.
		//W trybie interaktywnym: okno z komunikatem. W trybie wsadowym (lub w sesji bez użytkownika): bez żadnego okna -
		//komunikat na standardowe wyjście, do pliku "_InvoiceViewer.fail" w folderze raportów "krok po kroku" (o ile podano sid),
		//oraz kod wyjścia programu = FatalErrorExitCode.
		//Argumenty:
		//	ex:	zgłoszony wyjątek
		public static void ReportFatalError(Exception ex)
		{
			string title = "Runtime error";
			try { if (labels != null) title = Label("Exception.RuntimeError.Caption"); } catch (Exception) { }

			if (IsBatch || runningAsSystemUser)
			{
				Environment.ExitCode = FatalErrorExitCode;
				Console.WriteLine($"{title}\n{ex.Message}");
				try
				{
					//Błąd mógł wystąpić zanim program utworzył loggera (ale już po wczytaniu konfiguracji):
					if (batchLogger == null && batchSessionId != null && config != null) CreateBatchLogger(batchSessionId);
					batchLogger?.LogFailure("_InvoiceViewer", $"{title}:\n{ex.Message}");
				}
				catch (Exception) { } //nie da się zapisać raportu - pozostaje standardowe wyjście i kod wyjścia
			}
			else
			{
				MessageBox.Show(ex.Message, title, MessageBoxButtons.OK, MessageBoxIcon.Error);
			}
		}

		//Wyjątek nieprzechwycony w obsłudze zdarzenia okna programu (także w metodach "async void", np. inicjalizacji WebView2)
		private static void OnThreadException(object sender, System.Threading.ThreadExceptionEventArgs e)
		{
			if (IsBatch || runningAsSystemUser)
			{
				ReportFatalError(e.Exception);
				Application.Exit(); //zamknij okno (i program) zamiast czekać w nieskończoność
			}
			else //tryb interaktywny: tak, jak dotąd - standardowe okno WinForms z przyciskami [Kontynuuj] i [Zakończ]
			{
				using (var dlg = new ThreadExceptionDialog(e.Exception))
				{
					if (dlg.ShowDialog() == DialogResult.Abort) Application.Exit();
				}
			}
		}

		//Wyjątek nieprzechwycony w innym wątku: program i tak zostanie zakończony przez system.
		//W trybie wsadowym zgłoś błąd i zakończ program od razu - zanim system wyświetli okno raportowania błędów
		private static void OnUnhandledException(object sender, UnhandledExceptionEventArgs e)
		{
			if (IsBatch || runningAsSystemUser)
			{
				ReportFatalError(e.ExceptionObject as Exception ?? new Exception(Convert.ToString(e.ExceptionObject)));
				Environment.Exit(FatalErrorExitCode);
			}
		}

		/* ----------------------- Metody statyczne tej klasy to "biblioteka procedur" dla pozostałych klas  ------------------------------ */
		internal class Args : Dictionary<string, string> //Skrót, by nie pisać długich list argumentów
		{
			//Domyślny konstruktor
			public Args() : base() { }

			//Pomocniczy konstruktor: Tworzy poręczny słownik klucz : wartość z "płaskiej" listy tekstów (np. argumentów programu)
			//Argumenty
			//	values: lista tekstów, z których parzyste są traktowane jako klucze, a nieparzyste - jako wartości
			//Ewentualne błędy w liście (klucz bez wartości, powtórzony klucz) są tylko zapamiętywane, bo konstruktor jest wywoływany
			//zanim program wczyta teksty komunikatów (Labels.xml). Zgłasza je dopiero metoda Validate().
			public Args(string[] values) : base()
			{
				for (int i = 0; i < values.Length; i += 2)
				{
					if (i + 1 >= values.Length)	//ostatni klucz nie ma wartości
						SetProblem("Exception.Argument.NoValue", values[i]);
					else if (this.ContainsKey(values[i])) //ten klucz już był (obowiązuje pierwsza wartość)
						SetProblem("Exception.Argument.Duplicate", values[i]);
					else
						this.Add(values[i], values[i + 1]);
				}
			}

			private string problemLabel = null; //identyfikator komunikatu o pierwszym błędzie wykrytym w konstruktorze (null: brak błędu)
			private string problemArg = null;   //argument, którego dotyczy ten błąd

			//Pomocnicza: zapamiętuje pierwszy napotkany błąd
			private void SetProblem(string label, string arg)
			{
				if (problemLabel != null) return;
				problemLabel = label;
				problemArg = arg;
			}

			//Zgłasza wyjątek z czytelnym komunikatem, jeżeli konstruktor wykrył błąd w liście argumentów
			//(wywołuj dopiero po wczytaniu Labels.xml i ustaleniu języka programu)
			public void Validate()
			{
				if (problemLabel != null)
					throw new ArgumentException(Label(problemLabel, new Args { { "%arg%", problemArg } }));
			}

			//Pomocniczy konstruktor: Tworzy pary klucz : wartość z tekstu, który stara się zinterpretować
			//Argumenty
			//	values: tekst w postaci:	klucz:wartość[;klucz:wartość]
			public Args(string values) : base()
			{
				string[] pairs = values.Split(';');

				for (int i = 0; i < pairs.Length; i += 1)
				{
					if (pairs[i].Trim() == "") continue; //np. średnik na końcu tekstu
					string[] pair = pairs[i].Split(new char[] { ':' }, 2); //Tylko pierwszy dwukropek oddziela nazwę: wartość może zawierać dwukropki (URL, C:\..., 12:30)
					if (pair.Length < 2)
						throw new ArgumentException(Label("Exception.Argument.NoColon", new Args { { "%arg%", pairs[i] } }));
					if (this.ContainsKey(pair[0]))
						throw new ArgumentException(Label("Exception.Argument.Duplicate", new Args { { "%arg%", pair[0] } }));
					this.Add(pair[0], pair[1]);
				}
			}

			//Pomocnicza metoda: 
			//Argumenty:
			//	key:	klucz
			//	node:	węzeł xml
			//Metoda nie dodaje do listy elementów z node = null
			public void Add(string key, XmlNode node)
			{
				if (node == null) return;
				base.Add(key, node.InnerText);
			}
			//Dopisuje zawartość do podanej listy argumentów XSLT:
			//Argumenty:
			//	list:	lista argumentów Xslt, do której zostanie dodana zawartość tego słownika
			public void ToXslArgs(XsltArgumentList list)
			{ 
				foreach(string key in this.Keys)
				{
					SetXsltArg(list, key, this[key]);	
				}
			}
		}

		internal class Layout //pomocnicza klasa na skompilowany arkusz transformacji
		{
			private readonly Dictionary<String, XslCompiledTransform> xslts = new Dictionary<String, XslCompiledTransform>(); //Słownik na skompilowane transformacje.
																													 //Zawiera co najmniej jeden element ["*"]
			private readonly string description; //Nazwa (do wyświetlania w liście rozwijalnej ponad panelą HTML)
			private readonly bool updatable; //true, jeżeli wynikowy plik HTML obsługuje funkcję edycji 

			//Konstruktor:
			//Argumenty:
			//	xml:	element <XSLfile>, zawierający co najniej ścieżkę do pliku transformacji, a opcjonalnie - atrybuty "name" i "editable"
			//	index:	informacyjnie: numer tego arkusza transformacji w pliku konfiguracji (0, 1, ...)
			public Layout(XmlElement xml, int index) 
			{
				if (index == 0) //Sprawa domyślnych nazw dla sytuacji gdy jest wiele aruszy transformacji:
				{
					description = Label("Label.Layout.Default");
				}
				else
				{ 
					description = Label("Label.Layout").Replace(":", " " + index.ToString()); //"Układ 1", "Układ 2", ....
				}

				if (xml.HasAttribute("name")) description = xml.GetAttribute("name"); //Oczywiście, jeżeli w pliku konfiguracji jest nazwa - to jej użyj!
				
				updatable = false;
				if (xml.HasAttribute("editable")) updatable = (xml.GetAttribute("editable") == "1");

				var node = xml.SelectSingleNode("Base"); //Czy to wariant wielojęzykowy?
				if (node == null) //Nie, to pojedynczy plik
				{
					xslts.Add("*",getXslt(xml.InnerText)); //Element ["*"] to element domyślny
				}
				else //Wariant wielojęzykowy: zawiera elementy Base (ścieżka do wariantu bazowego) i Country (przypisanie wariantów językowych do krajów)
				{
					var transforms = new Dictionary<string, XslCompiledTransform>(); //Pomocniczy słownik wariantów (klucz: "*", "en", "pl", ...)

					xslts.Add("*", getXslt(node.InnerText)); //Element "*" to element domyślny - zawsze obecny jako pierwszy element słownika.
					var path = FullPath(node.InnerText); //path: format ścieżki z miejscem na dodawanie przyrostków (przygptowany w linii poniżej:)
					path = Path.Combine(Path.GetDirectoryName(path), Path.GetFileNameWithoutExtension(path) + "-{0}" + Path.GetExtension(path));
					var countries = xml.SelectNodes("Country");
					foreach(var country in countries.Cast<XmlElement>())
					{
						string variant = country.GetAttribute("variant"); //Zwraca "", gdy brak atrybutu
						if (variant == String.Empty) continue; //coś nie tak  - zignoruj ten przypadek
						if (transforms.ContainsKey(variant) == false) //Jezeli takiego wariantu jeszcze nie mieliśmy - dopisz do słownika
						{
							transforms.Add(variant,getXslt(String.Format(path,variant)));
						}
						xslts[country.InnerText.Trim()] = transforms[variant]; //Dodaj tę transformację do słownika kodów krajów (powtórzony kod kraju: wygrywa ostatni)
					}

					//W tym miejscu xlsts musi zawierać co najmniej dwa elementy: ["*"] i ["default"]
					if (!xslts.ContainsKey("default"))
						throw new InvalidDataException(Label("Exception.Config.NoDefaultCountry", new Args { { "%name%", description } }));
				}
			}
			//Pomocnicza: wczytuje i kompiluje arkusz transformacji ze wskazanego pliku
			//Argumenty:
			//	path: ścieżka do pliku z arkuszem transformacji
			private XslCompiledTransform getXslt(string path) 
			{
				var xslt = new XslCompiledTransform();
				XsltSettings settings = new XsltSettings();
				XmlResolver resolver = new XmlUrlResolver();
				settings.EnableDocumentFunction = true;
				xslt.Load(FullPath(path), settings, resolver);
				return xslt;
			}

			//Wykonuje transformację XSLT podanego dokumentu
			//Argumenty:
			//	xml:		transformowany dokument
			//	args:		argumenty (lista może nie mieć elementów, ale nie może być null)
			//  writer:		obiekt docelowy 
			public void ToHTML(XmlDocument xml, XsltArgumentList args, XmlWriter result)
			{
				if (xslts.Count > 1) //Ten układ ma warianty językowe (zależne od kodu kraju Nabywcy)
				{
					var countryCode = xml.SelectSingleNode("//*[local-name()='Podmiot2']/*[local-name() = 'Adres']/*[local-name() ='KodKraju']"); //Kod kraju Podmiotu2
					if (countryCode == null) //Coś jest nie tak - brak kodu kraju
					{						 //użyj domyślnej transformacji (tej z elementu <Base>)
						xslts["*"].Transform(xml, args, result);
					}
					else //Dopsauj arkusz trasnformacji do podanego kraju
					{
						if (xslts.ContainsKey(countryCode.InnerText))
						{
							xslts[countryCode.InnerText].Transform(xml, args, result);
						}
						else
						{
							xslts["default"].Transform(xml, args, result);
						}
					}
				}
				else //Bez wariantów - użyj jedynej dostępnej transformacji
				{
					xslts["*"].Transform(xml, args, result);
				}
			}
			//Nazwa układu (dla listy rozwijalnej)
			public string Name { get { return description; } }

			//Zwraca true, jeżeli arkusz transformacji generuje pliki HTML obsługujące funkcję edycji
			public bool isEditable { get { return updatable; } }
		}

		//Pomocnicza funkcja, wypełniająca listę layouts na podstawie pliku konfiguracji
		private static void LoadHtmlLayouts()
		{
			XmlNodeList nodes = config.DocumentElement.SelectNodes("//XSLfile");
			for(int i = 0; i < nodes.Count; i++) 
			{
				layouts.Add(new Layout((XmlElement)nodes[i], i));
			}
		}

		//Zwraca true, jezeli aktualny arkusz transformacji obsługuje funkcję edycji
		public static bool isCurrentLayoutEditable { get { return layouts[currentLayout].isEditable; } }

		//zwraca true, jeżeli program uruchomiono na użytkowniku systemowym
		public static bool runningAsSystemUser { get { return Process.GetCurrentProcess().SessionId == 0; } }

		//Numer aktualnego arkusza transformacji (0 - pierwszy, 1 - drugi, itd.)
		public static int CurrentLayout 
		{ 
			get { return currentLayout; } 
			set 
			{ 
				if (currentLayout != value)
				{   //Przy zmianie arkusza transformacji trzeba usunąć wszystkie pliki html, aby wymusić ich ponowne utworzenie:
					ClearTempFolder();
					currentLayout = value;
				}
			}
		}

		//Zwraca listę nazw dostępnych układów (wykorzystywane do do wypełnienia listy rozwijalnej układów w MainForm)
		public static string[] LayoutNames()
		{
			string[] names = new string[layouts.Count];
			for (int i = 0; i < layouts.Count; i++)
			{
				names[i] = layouts[i].Name;
			}
			return names;
		}

		//Pomocnicza: dodaje / zmienia jesten z parametrów arkusza XSLT
		//Argumenty:
		//	args:	modyfikowana lista
		//	name:	nazwa argumentu
		//	value:	wartość argumentu
		//	ns:		opcjonalnie: przestrzeń nazw
		public static void SetXsltArg(XsltArgumentList args, string name, object value, string ns = "")
		{
			if (args.GetParam(name, ns) != null) //Jezeli taki parametr jest już na liscie...
			{
				args.RemoveParam(name, ns); //.. to go usuń!
			}
			args.AddParam(name, ns, value);
		}

		//Pomocnicza: skrót do odczytywania tekstów ze wskazanego pliku konfiguracyjnego (Lang.xml lub Config.xml)
		//Argumenty:
		//	file:		przeszukiwana zawartość pliku
		//  xpath:		wyrażenie xpath, wybierające pojedynczy element
		//	fileName:	nazwa przeszukiwanego pliku (dla ewentualnego komunikatu o błędzie)
		//  args:		słownik par klucz:wartość, zmieniający w tekście odczytanym z pliku konfiguracji
		//				wszystkie wystąpienia <klucz> tekstem <wartość>. Może być null
		//	defaultVal:	opcjonalny: Jeżeli null, program zgłsza wyjątek o braku pola w pliku konfiguracji
		//Procedura zgasza wyjątek, gdy nie znalazła wskazanego węzła
		static private string FindInConfigFile(XmlDocument file, string xpath, string fileName, Args args, string defaultVal = null)
		{
			var result = file.DocumentElement.SelectSingleNode(xpath);
			if (result == null)
			{
				if (defaultVal == null)
				{ 
#pragma warning disable CS0618 // Type or member is obsolete
				throw new ConfigurationException("Could not find node '" + xpath + "' in the configuration file ('" + fileName + "')");
#pragma warning restore CS0618 // Type or member is obsolete
				}
				else 
				{ 
					return defaultVal; 
				}
			}
			else
			{
				string expr = result.InnerText;
				if (args != null)
				{
					foreach (string key in args.Keys)
					{
						expr = expr.Replace(key, args[key]);
					}
				}
				return expr;
			}
		}

		//Pomocnicza: skrót do dynamicznej modyfikacji tekstu we wskazanym pliku konfiguracyjnym (Lang.xml lub Config.xml)
		//Argumenty:
		//	file:		przeszukiwana zawartość pliku
		//  xpath:		wyrażenie xpath, wybierające pojedynczy element
		//	newVal:		nowa wartość dla elementu <xpath>
		//Procedura nie zgłasza żadnego wyjątku, gdy nie znalazła wskazanego węzła
		static private void SetInConfigFile(XmlDocument file, string xpath, string newValue)
		{
			var result = file.DocumentElement.SelectSingleNode(xpath);
			if (result != null) result.InnerText = newValue;
		}

		//Tworzy obiekt XMLDocument z zawartością wczytaną z pliku XML 
		//Argumenty:
		//	path:			ścieżka do pliku XML
		//Zwraca: obiekt XmlDocument 
		//(Pomocnicze, aby trafniej zakomunikować ewentualny brak pliku z konfiguracją)
		public static XmlDocument LoadXmlFile(string path)
		{
			XmlDocument xml = new XmlDocument();
			try
			{
				xml.Load(path);	
			}
			catch (Exception ex) //Dołącz do komunikatu przyczynę (np. numer linii i kolumny błędu składni XML)
			{
				if (path == ConfigFileName || path == LabelsFileName)
				{
#pragma warning disable CS0618 // Type or member is obsolete
					throw new ConfigurationException("Cannot load configuration file '" + path + "'\r\n" + ex.Message, ex);
#pragma warning restore CS0618 // Type or member is obsolete
				}
				else
				{
					throw new InvalidDataException(Label("Exception.Xml.CannotLoad", new Args { { "%fname%", path} }) + "\r\n" + ex.Message, ex);
				}
			}
			return xml;
		}

		//Skrót do odwoływania się do pól konfiguracji programu
		//Argumenty:
		//  xpath:			wyrażenie xpath, wybierające pojedynczy element
		//  args:			opcjonalny słownik par klucz:wartość, zmieniający w tekście odczytanym z pliku konfiguracji
		//					wszystkie wystąpienia <klucz> tekstem <wartość>
		//  defaultValue:	opcjonalny. Jeżeli null - program zgłosi wyjątek, gdy żądany klucz <xpath> nie istnieje
		//Procedura zgasza wyjątek, gdy nie znalazła wskazanego węzła
		static public string Cnf(string xpath, Args args = null, string defaultValue = null)
		{
			return FindInConfigFile(config,xpath,ConfigFileName, args, defaultValue);
		}

		//Podaje tekst w aktualnym języku, związany podanym identyfikatorem
		//Argumenty:
		//  id:		identyfikator (np. nazwa kontrolki)
		//  args:	opcjonalny słownik par klucz:wartość, zmieniający w tekście odczytanym z pliku konfiguracji
		//			wszystkie wystąpienia <klucz> tekstem <wartość>
		//Procedura zgasza wyjątek, gdy nie znalazła wskazanego węzła
		static public string Label(string id, Args args = null)
		{
			return FindInConfigFile(labels, id + "/" + lang, LabelsFileName, args).Replace("\t", ""); //Usuń ewentualne tabulacje 
		}

		//Skrót - zwraca zawsze pełną ścieżkę
		//Argumenty:
		//  path: ścieżka, która może być względna
		//Ścieżki względne "urealnia" od folderu programu
		static public string FullPath(string path)
		{
			path = Environment.ExpandEnvironmentVariables(path);	//Aby można było stosować %temp%
			if (System.IO.Path.IsPathRooted(path)) return path;
			else return AppContext.BaseDirectory + path;
		}

		//Skrót do odwoływania się do pola konfiguracji programu, które może zawierać względną ścieżkę do pliku
		//Argumenty:
		//  xpath: wyrażenie xpath, wybierające pojedynczy element
		//Zwraca zawsze pełną ścieżkę (ścieżki względne "urealnia" od folderu programu)
		static public string FilePath(string xpath)
		{
			return FullPath(Cnf(xpath));
		}


		//Pomocnicze: ścieżka do folderu z danymi przeglądarek i innymi danymi użytkownika - takimi, które mogą być utworzone
		//przy pierwszym uruchomieniu: AppData (Local)\InvoiceViewer
		//Argumenty:
		//	local:	opcjonalny. Jezeli True, zwraca dane z AppData (Local)\InvoiceViewer. Jezeli False - z AppData (roaming).
		//			domyślnie: true.
		public static string UserDataPath(bool local = true)
		{
			string appDataPath;
			if (local)
				appDataPath = LocalUserDataFolder;
			else
				appDataPath = UserSettingsFolder;

			return Path.Combine(appDataPath, Path.GetFileNameWithoutExtension(Application.ExecutablePath));
		}

		//Pomocnicze: wykonuje transformację XSLT (wykorzystywany w konstruktorze Invoice)
		//Argumenty:
		//	xml:		transformowany dokument
		//  resultFile: ścieżka do pliku wynikowego
		public static void XmlToHtml (XmlDocument xml, string resultFile)
		{
			//var writer = new XmlTextWriter(resultFile, null);
			//layouts[currentLayout].ToHTML(xml, xsltArgs, writer);
			//writer.Close(); //Koniecznie zamknij jawnie ten Writer, bo inaczej jest zamykany wg widzimisie Grabage Collector,
			//i po naciśnięciu przycisku [Zapisz] na zakończenie edycji pojawiają się często konflikty przy próbie usunięcia tego pliku (por. Invoice.ApplyEdits())!
			var html = XmlToHtmlString(xml);
			File.WriteAllText(resultFile, html);
		}


		//Pomocnicze: wykonuje transformację XSLT (wykorzystywany w konstruktorze Invoice)
		//Argumenty:
		//	xml:		transformowany dokument
		//Zwraca: wynik w postaci tekstu z kodem HTML
		public static string XmlToHtmlString(XmlDocument xml)
		{
			var settings = new XmlWriterSettings()   //aby nie dodawał deklaracji <?xml ... enconding="utf-16"?> z przodu pliku:
			{ 
				OmitXmlDeclaration = true,					
				ConformanceLevel = ConformanceLevel.Fragment
			};
			StringWriter result = new StringWriter();
			XmlWriter outp = XmlWriter.Create(result, settings); 
			layouts[currentLayout].ToHTML(xml, xsltArgs, outp);
			outp.Close();
			var html = result.ToString();
			if (insertLineBreaks)
			{//zastąp w <body> ewentualne znaki nowej linii tagami <BR>:
				int pos = html.IndexOf("<body");
				if (pos != -1)
				{
					html = html.Substring(0, pos) + html.Substring(pos).Replace("\r\n", "<br/>");
				}
			}
			return html;
		}


		//Pomocnicze: wykonuje transformację XSLT w celu eksportu danych (lub zapisania pliku do schowka)
		//Argumenty:
		//	xml:		transformowany dokument
		//  resultFile: nazwa (tylko!) pliku wynikowego - BEZ rozszerzenia (otrzyma *.html)
		//	settings:	SerializableSettings (tak trochę głupio przekazwyane "dookoła", ale to wynika z tego, że czasami program jest wywoływany w trybie wsadowym)
		//Funkcja zwraca pełną ścieżkę do utworzonego pliku *.html
		public static string ExportToHtml(XmlDocument xml, string resultFileName, SerializableSettings settings)
		{
			string path = UserDataPath(); //%AppData%/Local/InvoiceViewer

			//Na początku: usuń ze ścieżki roboczej wszelkie inne pliki *.html i - przy okazji *.pdf.
			//Przyczyna: *Zakładam* że ta funkcja będzie służyć do tworzenia pojedynczych plików *.html z aktualnie wyswietlanej faktury
			//do dalszego przetwarzania przyciskami "SaveAs", "Copy", "Send". 
			//Jeżeli generujemy nowy plik, to znaczy że ewentualne pliki umieszczone poprzednio przez te polecenia są już niepotrzebne
			//No chyba, że użytkownik zamyśli się w oknie dialogowym 'SaveAs", i otworzy drugą instancję programu, ale to siła wyższa.
			ClearTempFolder(path: path, mask: "*.html");
			ClearTempFolder(path: path, mask: "*.pdf");

			//Zapisujemy plik do katalogu na pliki tymczasowe
			string resultFile = Path.Combine(path, resultFileName + ".html");

			settings.AppendFileExportSettings(xsltArgs); //Na chwilę musimy zmienić niektóre parametry arkusza transformacji...
			//var writer = new XmlTextWriter(resultFile, null);
			//layouts[currentLayout].ToHTML(xml, xsltArgs, writer);
			//writer.Close(); //Koniecznie zamknij jawnie ten Writer, bo inaczej jest zamykany wg widzimisie Grabage Collector,
							//i po naciśnięciu przycisku [Zapisz] na zakończenie edycji pojawiają się często konflikty przy próbie usunięcia tego pliku (por. Invoice.ApplyEdits())!
			var html = XmlToHtmlString(xml);
			File.WriteAllText(resultFile, html);
			settings.RemoveFileExportSettings(xsltArgs); //..A zaraz potem należy te dodatkowe parametry usunąc
			return resultFile;
		}

		//Czyści tymczasowy folder z plikami *.html
		//Argumenty:
		//	path:	opcjonalny: domyślnie: "HTMLDir"
		//  mask:	opcjonalny: maska plików, które mają być usunięte (domyślnie: "*.html")
		//Usuwa wyłącznie pliki z tego folderu (bez podfolderów) - dotąd maska "*" usuwała cały folder razem z ewentualnymi podfolderami,
		//a HTMLdir może wskazywać na folder, w którym użytkownik trzyma także inne dane.
		private static void ClearTempFolder(string path = null, string mask = "*.html")
		{
			if(path == null) path = FilePath("HTMLdir");
			DirectoryInfo dir = new DirectoryInfo(path);
			if (!dir.Exists)
			{
				Directory.CreateDirectory(path);
				return;
			}
			foreach(var file in dir.GetFiles(mask, SearchOption.TopDirectoryOnly))
			{
				file.Delete();
			}
		}
		//Tryb interaktywny: usuwa z folderu HTMLdir pliki *.html (podglądy faktur), o ile w tej samej sesji Windows nie działa
		//inna instancja programu (mogłaby z nich właśnie korzystać). Zadania wsadowe z harmonogramu działają na innym koncie
		//(inna sesja, inny %temp%), a w trybie wsadowym toPDF/toHtml folder wynikowy (dstDir) jest obowiązkowy.
		//Argument transform zapisuje wynik w HTMLdir swojej konfiguracji i nie sprząta całego folderu (por. CLAUDE.md).
		//Błędy są ignorowane (sprzątanie nie jest krytyczne - np. plik może być jeszcze zajęty).
		private static void ClearTempFolderIfSingleInstance()
		{
			if (IsBatch) return;
			try
			{
				if (!AnotherInstanceRunning()) ClearTempFolder();
			}
			catch (Exception) { }
		}

		//Pomocnicza: zwraca true, gdy w tej samej sesji Windows działa inna instancja tego programu.
		//(Process.GetProcessesByName to jedna "migawka" listy procesów: kilka milisekund)
		private static bool AnotherInstanceRunning()
		{
			using (var current = Process.GetCurrentProcess())
			{
				var others = Process.GetProcessesByName(current.ProcessName);
				try
				{
					return others.Any(p => p.Id != current.Id && p.SessionId == current.SessionId);
				}
				finally
				{
					foreach (var p in others) p.Dispose();
				}
			}
		}

		//Pomocnicze: tworzy kolekcję elementów listy faktur (przy okazji generując ich pliki HTML z podglądem)
		//Argumenty:
		//	fileMask:	opcjonalny: nazwa pliku (bez ścieżki) - domyślnie: * (wszystkie)
		//				jeżeli zaczyna się od "@" - to jest ścieżka (może względna) do pliku z listą faktur
		//	isBatch:	opcjonalny: true w trybie wsadowym (pliki, których nie udało się wczytać, są wtedy raportowane przez BatchLogger,
		//				a nie w oknie komunikatu). Domyślnie: false
		//Pliki, których nie udało się wczytać (np. uszkodzony XML), są pomijane - nie przerywają tworzenia listy.
		//(W trybie interaktywnym, gdy konfiguracja ma element <ImportErrorTemplate>, uszkodzony plik *.xml jest zastępowany plikiem *.err
		//- por. ReplaceWithErrorFile)
		private static Collection<ListViewItem> CreateInvoicesList(string fileMask = "*", bool isBatch = false)
		{
			Collection<ListViewItem> result = new Collection<ListViewItem>();
			Invoice inv;
			var srcDir = FilePath("XMLdir");
			var wrkDir = FilePath("HTMLdir");
			//Przygotowanie listy faktur:
			string[] files; //Lista pełnych ścieżek do przetwarzanych plików
			var skipped = new List<string>(); //Pliki pominięte z powodu błędu (do komunikatu)

			if (fileMask.StartsWith("@"))
			{
				var path = fileMask.Substring(1); //ścieżka do pliku: bez wiodącego znaku "@"
				var enc = Encoding.GetEncoding(FilesEncoding());
				files = File.ReadAllLines(FullPath(path),enc) //To na razie nazwy plików *.xml bez ścieżki (ale z rozszerzeniem ".xml")
							.Where(line => line.Trim() != "")
							.Select(line => Path.Combine(srcDir, line.Trim())) //Uzupełnij te ścieżki (nieistniejące pliki zostaną zgłoszone jako błędne)
							.ToArray();
			}
			else //Odczytaj z folderu źdódłowego, wg maski (pomijając pliki innych typów, np. Thumbs.db).
				files = Directory.GetFiles(srcDir, fileMask, SearchOption.TopDirectoryOnly)
							.Where(Invoice.IsSupportedFile)
							.ToArray();

			//Usuń ewentualne poprzednie wersje tych plików z folder roboczego (bo może się tam jeszcze "obijają")
			foreach (string path in files)
			{	
				var fmask = Path.GetFileNameWithoutExtension(path) + batchClearExtension; //zwykle: ".*" (toHtml: ".html")
				ClearTempFolder(path: wrkDir, mask: fmask); //wyczyść te pliki z tymczasowego foldera na nasze pliki HTML)
			}
			//Wypełnij listę faktur
			foreach (string path in files)
			{
				try
				{
					inv = new Invoice(path);
					if (files.Length == 1) inv.UrlHTML(); //jeżeli to pojedynczy plik: wymuś utworzenie HTML.
					result.Add(inv);
				}
				catch (Exception ex) //Błąd w jednym pliku nie może zablokować pozostałych
				{
					var fileName = Path.GetFileName(path);
					if (isBatch)
					{
						batchLogger?.LogFailure(fileName, ex.Message);
						Console.WriteLine($"{fileName}: {ex.Message}");
						skipped.Add($"{fileName}: {ex.Message}");
					}
					else //W trybie interaktywnym: uszkodzony plik *.xml można zastąpić plikiem *.err (por. <ImportErrorTemplate>)
					{
						try
						{
							var errPath = ReplaceWithErrorFile(path, ex);
							if (errPath == null)
								skipped.Add($"{fileName}: {ex.Message}"); //Jak dotąd: komunikat przy starcie
							else
							{
								inv = new Invoice(errPath);
								if (files.Length == 1) inv.UrlHTML();
								result.Add(inv);
							}
						}
						catch (Exception exErr) //Np. błąd w szablonie: pokaż obydwa komunikaty
						{
							skipped.Add($"{fileName}: {ex.Message}\r\n{exErr.Message}");
						}
					}
				}
			}

			if (skipped.Count > 0 && !isBatch) //W trybie interaktywnym: jeden zbiorczy komunikat
			{
				MessageBox.Show(Label("Message.SkippedFiles.Text", new Args { { "%list%", String.Join("\r\n", skipped) } }),
								Label("Message.SkippedFiles.Caption"), MessageBoxButtons.OK, MessageBoxIcon.Warning);
			}

			return result;
		}

		//Pomocnicza (tryb interaktywny): zastępuje uszkodzony plik *.xml plikiem-komunikatem *.err, utworzonym wg szablonu
		//<ImportErrorTemplate> z pliku konfiguracji. Oryginalny plik dostaje rozszerzenie *.bad (aby program przestał go "widzieć").
		//Argumenty:
		//	path:	pełna ścieżka do pliku, którego nie udało się wczytać
		//	ex:		wyjątek, zgłoszony przy wczytywaniu (z LoadXmlFile: InvalidDataException, a w nim - XmlException)
		//Zwraca ścieżkę do utworzonego pliku *.err albo null, gdy tego nie zrobiono: brak szablonu w konfiguracji, błąd innego typu
		//niż składnia XML, plik z innym rozszerzeniem niż *.xml, istniejący już plik *.bad lub *.err. Wtedy program działa jak dotąd.
		//Zgłasza wyjątek, gdy szablon jest nieprawidłowy (plik źródłowy pozostaje wtedy bez zmian).
		private static string ReplaceWithErrorFile(string path, Exception ex)
		{
			var template = config.DocumentElement.SelectSingleNode("ImportErrorTemplate");
			var xmlEx = ex.InnerException as XmlException;
			if (template == null || xmlEx == null) return null;
			if (!Path.GetExtension(path).Equals(".xml", StringComparison.OrdinalIgnoreCase)) return null;
			var badPath = Path.ChangeExtension(path, "bad");
			var errPath = Path.ChangeExtension(path, "err");
			if (File.Exists(badPath) || File.Exists(errPath)) return null;

			//Przygotuj dokument (zanim zmienimy cokolwiek w folderze): szablon bez komentarzy, z wypełnionymi polami {}
			//Szablon to tekst XML w obowiązkowej sekcji CDATA (aby plik konfiguracji był czytelny w przeglądarce). Tekst jest wczytywany
			//jako XML dopiero po wypełnieniu pól {} - przed tym nie jest poprawnym XML (np. przestrzeń nazw xmlns="{XSDns}").
			if (template.SelectSingleNode("*") != null || !template.ChildNodes.OfType<XmlCDataSection>().Any())
			{
#pragma warning disable CS0618 // Type or member is obsolete
				throw new ConfigurationException("<ImportErrorTemplate> must contain the template in a CDATA section: <![CDATA[ ... ]]> ('" + ConfigFileName + "')");
#pragma warning restore CS0618 // Type or member is obsolete
			}
			string text = Regex.Replace(template.InnerText, @"<!--.*?-->", "", RegexOptions.Singleline); //bez komentarzy
			text = Regex.Replace(text, @"\{([^{}]+)\}", m => SecurityElement.Escape(ImportErrorField(m.Groups[1].Value, xmlEx)));
			var doc = new XmlDocument();
			doc.LoadXml(text.Trim());
			//Usuń wcięcia z pliku konfiguracji: odstępy na początku i końcu każdej linii, puste linie. Pozostałe linie łączymy w jedną,
			//rozdzielając je spacją (żółty panel komunikatu ma miejsce na dwa wiersze i sam zawija w nich tekst)
			foreach (XmlNode node in doc.SelectNodes("//text()"))
			{
				node.Value = String.Join(" ", node.Value.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries)
															.Select(line => line.Trim()).Where(line => line != ""));
			}
			doc.InsertBefore(doc.CreateXmlDeclaration("1.0", "utf-8", null), doc.DocumentElement);

			//Zmiana rozszerzenia i zapis pliku *.err (gdy zapis się nie uda - przywróć oryginalną nazwę)
			File.Move(path, badPath);
			try
			{
				var settings = new XmlWriterSettings() { Indent = true, IndentChars = "\t", Encoding = new UTF8Encoding(true) };
				using (var writer = XmlWriter.Create(errPath, settings))
				{
					doc.Save(writer);
				}
			}
			catch
			{
				if (File.Exists(errPath)) File.Delete(errPath);
				File.Move(badPath, path);
				throw;
			}
			return errPath;
		}

		//Pomocnicza: wartość pola {name} szablonu <ImportErrorTemplate> (por. ReplaceWithErrorFile)
		//Argumenty:
		//	name:	nazwa pola (tekst pomiędzy nawiasami {}):
		//			*errno*		- kod błędu (HResult wyjątku, szesnastkowo),
		//			*message*	- komunikat o błędzie,
		//			Label.xxx	- etykieta o tym identyfikatorze z Labels.xml (w aktualnym języku),
		//			xxx			- wartość elementu konfiguracji (wyrażenie xpath, np. XSDns).
		//	ex:		wyjątek, zgłoszony przy wczytywaniu pliku
		private static string ImportErrorField(string name, XmlException ex)
		{
			switch (name)
			{
				case "*errno*":
					return ex.HResult.ToString("X8");
				case "*message*":
					return ex.Message;
				default:
					if (name.StartsWith("*"))
					{
#pragma warning disable CS0618 // Type or member is obsolete
						throw new ConfigurationException("Unknown field '{" + name + "}' in <ImportErrorTemplate> ('" + ConfigFileName + "')");
#pragma warning restore CS0618 // Type or member is obsolete
					}
					return name.StartsWith("Label.") ? Label(name) : Cnf(name);
			}
		}

		//Pomocznicza: usuwa zaciemniające komunikat wyliczenia przestrzeni nazw
		//Argumenty:
		//	msg: oryginalny komunikat (jak od XmlDocument.Validate)
		public static string RemoveNamespacesFromMessage(string msg)
		{
			string result = msg;
			string[] expressions = Label("RegEx.Message.RemoveNamespaces").Split(';');
			foreach (string expr in expressions)
			{
				result = System.Text.RegularExpressions.Regex.Replace(result, expr, "");
			}
			return result;
		}
	
		//Wykorzystywane w przetwarzaniu wsadowym: zwraca instancję loggera
		public static StepfileLogger BatchLogger { get { return batchLogger; } }

		//Tworzy instancję zwracaną przez BatchLogger
		//Argumenty:
		//	sid: SessionId: unikalny identyfikator sesji
		private static void CreateBatchLogger(string sid)
		{
			var stepfiles = Cnf("stepfiles", defaultValue: "");
			if (stepfiles == "") return; //nie ma folderu - nie będzie loggera
			stepfiles = FullPath(stepfiles);
			batchLogger = new StepfileLogger(stepfiles,sid,FilesEncoding());
		}

		//Zwraca nazwę kodowania plików tekstowych: listy faktur (toPDF @plik) i raportów "krok po kroku" (np. "windows-1250").
		//Element konfiguracji to <filesEncode> (tej nazwy używają konfiguracje produkcyjne).
		//Akceptowana jest także nazwa <stepfilesEncode> (używana przez chwilę w wersji 1.3.10). Domyślnie: "utf-8"
		private static string FilesEncoding()
		{
			return Cnf("filesEncode", defaultValue: Cnf("stepfilesEncode", defaultValue: "utf-8"));
		}
	}
}
