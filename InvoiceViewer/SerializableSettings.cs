// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using Microsoft.Web.WebView2.Core;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml;
using System.Xml.Xsl;

namespace InvoiceViewer
{
	//Obiekt obsługujący ustawienia programu, zapisywane do pliku konfiguracji
	public class SerializableSettings
	{
		private const string UserSettingsFileName = "UserSettings.xml"; //Nazwa pliku z ustawieniami użytkownika (jest w AppData)

		private readonly XmlDocument config; //zawartość pliku z konfiguracją programu
		private readonly string configFile;  //ścieżka do pliku z konfiguracją programu
		private bool isEmpty;		//true, jeżeli obiekt nie zawiera wczytanych danych
		public bool IsEmpty { get { return isEmpty; } } //Informacja dla odczytujących: true, jeżeli pola publiczne nie zawierają poprawnych dane
		public System.Drawing.Point Location;
		public System.Drawing.Size Size;
		public int SplitterPos;
		public double ZoomPDF;
		public double ZoomHTML;
		//dalsze pola nie są zapisywane zwrotnie w pliku konfiguracyjnym, więc tu otrzymują wartości domyślne:
		public int ListWidth = MainForm.DefaultInvoiceListWidth; //położenie pionowej listy oddzielającej panele
		public bool noPDF = false;  //czy pominąć panel z PDF-em?
		public bool reversiblePDF = false; //Czy wyświetlać przycisk btnFlipPDF
		public bool noHTML = false;  //czy pominąć panel z HTML-em?
		public bool reversibleHTML = false; //Czy wyświetlać przycisk btnFlipHTML

		public bool allowDeleteCmd = true; //Czy w menu kontekstowym umieścić polecenie usuwające plik faktury?

		//Konstruktor (bez odczytu danych)
		//Argumenty:
		//	cnf:			dokument z konfiguracja programu
		//	path:			ścieżka do pliku z konfiguracją (używana do zapisu)
		//	useDefaults:	opcjonalny. true, jeżeli nie wypełniać danymi (wykorzystywany do ich resetu)	
		public SerializableSettings(XmlDocument cnf, string path, bool useDefaults = false) 
		{
			this.config = cnf;
			this.configFile = path;
			this.isEmpty = false;

			if (useDefaults) //spróbuj wczytać dane użytkownika z pliku konfiguracyjnego (jak coś pójdzie nie tak, Restore() zmienia isEmpty na true)
				Restore(); //Wczytaj ustawienia UI z pliku konfiguracyjnego programu
			else
				Restore(OpenUserSettings(forWriting: false)); //Wczytaj ustawienia UI z pliku użytkownika.
		}
		//Zapisuje dane z głównego formularza do pliku konfiguracyjnego
		//Argumenty:
		//	bounds:		 położenie i rozmiar głównego okna programu (w stanie "normalnym" - nie zminimalizowanym)
		//	splitterPos: położenie podziału paneli
		//	zoomPDF:	 współczynnik powiększenia lewej paneli
		//	zoomHTML:	 współczynnik powiększenia prawej paneli
		//Metoda nie tylko zapisuje, ale (na wszelki wypadek) wypełnia strukturę zapisanymi danymi
		public void Save(Rectangle bounds, int splitterPos, double zoomPDF, double zoomHTML)
		{
			isEmpty = false;
			Location = bounds.Location;
			Size = bounds.Size;
			ZoomPDF = zoomPDF;
			ZoomHTML = zoomHTML;
			SplitterPos = splitterPos;
			Store();
		}
		//Pomocnicze: nadaje węzłowi XML nową wartość
		//Argumenty:
		//	root:	węzeł <UI>
		//	name:	nazwa węzła docelowego
		//	value:	wartość;
		private void SetNode(XmlElement root, string name, object value)
		{
			XmlNode target = root.SelectSingleNode(name);

			if (target == null) //Gdy takiego elementu brakuje - stwórz go!
			{
				target = root.OwnerDocument.CreateElement(name) as XmlNode;
				root.AppendChild(target);
			}

			if (value is string)
				target.InnerText = value.ToString();
			else //to liczba:
			{ 
				double num = Convert.ToDouble(value);
				target.InnerText = num.ToString(CultureInfo.InvariantCulture); //nie zwracaj uwagi na lokalny format liczb
			}
		}
		//Pomocnicze: zwraca zawartość węzła w pliku konfiguracyjnym
		//Argumenty:
		//	root:			węzeł <UI>
		//	name:			nazwa węzła
		//	isNumeric:		opcjonalny: false, gdy wczytywana wartość nie jest numeryczna
		//  defaultValue:	opcjonalny: dla wartości, które nie są wymagane
		//	funkcja zbudowana tak, by niw wywoływać wyjątku konwersji. Domyślnie wczytywane typy - liczba lub string
		private object GetNode(XmlElement root, string name, bool isNumeric = true, object defaultValue = null)
		{
			object result = null;

			XmlNode target = root.SelectSingleNode(name);
		
			if (target == null) //jakiś błąd
			{
				if (defaultValue == null)
				{
					this.isEmpty = true;
				}
				else
				{
					result = defaultValue;
				}
			}
			else
			{
				if (isNumeric)
				{
					if (Double.TryParse(target.InnerText, NumberStyles.Any, CultureInfo.InvariantCulture, out double value)) //Nie zwracaj uwagi na lokalny format liczb
					{
						result = value;
					}
					else //jakiś błąd konwersji
					{
						this.isEmpty = true;
					}
				}
				else result = target.InnerText;
			}

			if (result == null && isNumeric) result = 0; //Aby nie spowodować błędu przy przepisywaniu zawartości funkcji
			return result;
		}
		//Pomocnicza: zwraca węzeł UI z ustawieniami użytkownika, lub null jeżeli ten plik jeszcze nie istnieje
		//Argmenty:
		//	forWriting:	true, jeżeli otwieramy do zapisu (program wtedy utworzy i brakujący dokument z ustawieniami użytkownika, i element <ui> dla aktualnej ścieżki)
		//Funkcja zwraca węzeł ui, gotowy do wypełnienia danymi, lub null gdy nie znalazła tych ustawień, a forWriting - false.
		private XmlElement OpenUserSettings(bool forWriting)
		{
			XmlDocument doc = new XmlDocument();
			XmlElement ui;

			string path = Program.UserDataPath(local: false);
			
			if (!Directory.Exists(path)) //folder nie istnieje
			{
				if (forWriting) //Stwórz taki folder:
					Directory.CreateDirectory(path);
				else
					return null;
			}

			path = Path.Combine(path, UserSettingsFileName); //teraz path to nazwa pliku z ustawieniami użytkownika

			if (File.Exists(path))
			{
				try
				{
					doc.Load(path);
				}
				catch (XmlException) //Uszkodzony plik ustawień użytkownika: usuń go i działaj jak przy pierwszym uruchomieniu
				{
					File.Delete(path);
					doc = new XmlDocument();
				}
			}

			if (doc.DocumentElement == null) //Plik nie istniał (albo był uszkodzony)
			{
				if(forWriting)
					doc.AppendChild(doc.CreateElement("config")); //Stwórz nowy, pusty dokument XML
				else
					return null;
			}

			//Szukamy elementu UI dla obecnego pliku konfiguracyjnego
			//(bez XPath, bo ścieżka do pliku konfiguracji może zawierać apostrof)
			ui = doc.DocumentElement.ChildNodes.OfType<XmlElement>()
						.FirstOrDefault(e => e.Name == "UI" && e.GetAttribute("for") == configFile);
			if (ui == null && forWriting)
			{ 
				ui = doc.CreateElement("UI");
				ui.SetAttribute("for", configFile);
				doc.DocumentElement.AppendChild(ui);	
			}
			return ui;
		}

		//Pomocnicza: zapisuje element z ustawieniami użytkownika do pliku w AppData
		//Argumenty:
		//	ui:	element dokumentu XML, który ma byc zapisany w ustalone miejsce w AppData
		private void SaveUserSettings(XmlElement ui)
		{
			string path = Path.Combine(Program.UserDataPath(local: false), UserSettingsFileName);
			ui.OwnerDocument.Save(path);
		}
		//Zapisuje dane obiektu w konfiguracji programu
		private void Store()
		{
			XmlElement ui = OpenUserSettings(forWriting:true);
			
			SetNode(ui, "width", Size.Width);
			SetNode(ui, "height", Size.Height);
			SetNode(ui, "top", Location.Y);
			SetNode(ui, "left", Location.X);
			SetNode(ui, "splitter", SplitterPos);
			SetNode(ui, "zoomPDF", ZoomPDF);
			SetNode(ui, "zoomHTML", ZoomHTML);

			SaveUserSettings(ui);
		}
		//Odczytuje domyślne dane z konfiguracji programu
		//Argumenty:
		//	userSettings: opcjonalne: element <UI> z pliku z ustawieniami użytkownika. Domyslnie: null
		private void Restore(XmlElement userSettings = null)
		{
			XmlElement ui = (XmlElement) config.DocumentElement.SelectSingleNode("UI"); //Najpierw odczytaj dane z pliku konfiguracji

			//Pola stałe - zawsze z pliku konfiguracji programu:
			ListWidth = Convert.ToInt32(GetNode(ui, "listWidth", defaultValue:ListWidth));

			noPDF = GetNode(ui, "noPDF", defaultValue: (noPDF? "1" : "0")).ToString() == "1";
			reversiblePDF = GetNode(ui, "noPDF/@reversible", defaultValue: (reversiblePDF ? "1" : "0")).ToString() == "1";

			noHTML = GetNode(ui, "noHTML", defaultValue: (noHTML ? "1" : "0")).ToString() == "1";
			reversibleHTML = GetNode(ui, "noHTML/@reversible", defaultValue: (reversibleHTML ? "1" : "0")).ToString() == "1";

			allowDeleteCmd = GetNode(ui, "allowDeleteCommand", defaultValue: (allowDeleteCmd ? "1" : "0")).ToString() == "1";

			//Pola zmienne - można z pliku użytkownika (o ile został podany w argumencie):
			if (userSettings != null) ui = userSettings;

			Size = new System.Drawing.Size
			{
				Width = Convert.ToInt32(GetNode(ui, "width")),
				Height = Convert.ToInt32(GetNode(ui, "height"))
			};

			Location = new System.Drawing.Point
			{
				X = Convert.ToInt32(GetNode(ui, "left")),
				Y = Convert.ToInt32(GetNode(ui, "top"))
			};

			SplitterPos = Convert.ToInt32(GetNode(ui, "splitter"));
			ZoomPDF = Convert.ToDouble(GetNode(ui, "zoomPDF"));
			ZoomHTML = Convert.ToDouble(GetNode(ui, "zoomHTML"));
		}

		//Przypisuje do parametrów używanych podczas transformacji pliku faktury na HTML dodatkowe argumenty, specyficzne dla tworzenia
		//pliku html do użytku zwenętrznego / pliku PDF (element <toPDF> z pliku konfiguracji)
		//Argumenty:
		//	list: lista argumentów dla arkusza transformacji XSLT (uzupełniają ją przez kolejne sekcje programu głównego)
		public void AppendFileExportSettings(XsltArgumentList list)
		{
			//i w eksportowanym pliku nigdy nie umieszczam wewnętrznych skryptów programu (zaraz jakiś antywirus podniósłby alert):
			Program.SetXsltArg(list, "bez-skryptu", 1);

			var prn = (XmlElement)config.DocumentElement.SelectSingleNode("Export"); //Najpierw odczytaj dane z pliku konfiguracji
			if (prn == null) return;	

			if(GetNode(prn, "SmallerPDF", defaultValue: "0").ToString() == "1")
			{
				Program.SetXsltArg(list, "mniejszy-PDF", 1);
			}

			double space = Convert.ToDouble(GetNode(prn, "HeaderExtraSpace", defaultValue:0));
			if (space > 0)
			{
				Program.SetXsltArg(list, "miejsce-na-QR", Convert.ToInt32(space * 72)); //miejsce na QR jest w pt, a w pliku konfiguracji - w calach
			}
		}

		//Operacja odwrotna: usuwa z listy argumenty związane z konfiguracją wydruku (element <ToPDF>) 
		//Argumenty:
		//	list: lista argumentów dla arkusza transformacji XSLT (używana do wszystkich transformacji: i wydruku, i podglądu w paneli webViewHML) 
		public void RemoveFileExportSettings(XsltArgumentList list)
		{

			Program.SetXsltArg(list, "bez-skryptu", 0); //Oczywiście, domyślnie skrypty muszą być w HTML dla poprawnej wizualizacji w programie

			//Usuwanie z listy jest "bezkarne" - jak argumentu o podanej nazwie nie ma, to tylko zwraca null.
			//Aby być "w porządku", usuwamy tylko te argumenty, które są w aktualnym pliku konfiguracyjnym
			var prn = (XmlElement)config.DocumentElement.SelectSingleNode("Export"); //Najpierw odczytaj dane z pliku konfiguracji
			if (prn == null) return;

			if (prn.SelectSingleNode("SmallerPDF") != null)
													list.RemoveParam("mniejszy-PDF", "");

			if (prn.SelectSingleNode("HeaderExtraSpace") != null)
													list.RemoveParam("miejsce-na-QR", "");

		}

		//Wpisuje w ustawienia WebView2 do "wydruku" (generowania PDF) ustawienia z pliku konfiguracyjnego
		//Argumenty:
		//	prn:	ustawienie "wydruku" przeglądarki, które należy uaktualnić
		public void PdfApplyPrintSettings(CoreWebView2PrintSettings prn)
		{
			var pdf = (XmlElement)config.DocumentElement.SelectSingleNode("Export"); //Najpierw odczytaj dane z pliku konfiguracji
			if (pdf == null) return;

			object val;
			double value;

			val = GetNode(pdf, "HeaderAndFooter", defaultValue : 1);
			prn.ShouldPrintHeaderAndFooter = Convert.ToBoolean(val);

			val = GetNode(pdf, "FooterUri", defaultValue: "none");
			prn.FooterUri = (val.ToString() == "none"? null: val.ToString());

			prn.ScaleFactor = Convert.ToDouble(GetNode(pdf, "ScaleFactor", defaultValue: 1.0));

			value = Convert.ToDouble(GetNode(pdf, "PageWidth", defaultValue:-1));
			if (value > 0) prn.PageWidth = value;

			value = Convert.ToDouble(GetNode(pdf, "PageHeight", defaultValue: -1));
			if (value > 0) prn.PageHeight = value;

			value = Convert.ToDouble(GetNode(pdf, "MarginTop", defaultValue: -1));
			if (value > 0) prn.MarginTop = value;

			value = Convert.ToDouble(GetNode(pdf, "MarginBottom", defaultValue: -1));
			if (value > 0) prn.MarginBottom = value;

			value = Convert.ToDouble(GetNode(pdf, "MarginLeft", defaultValue: -1));
			if (value > 0) prn.MarginLeft = value;

			value = Convert.ToDouble(GetNode(pdf, "MarginRight", defaultValue: -1));
			if (value > 0) prn.MarginRight = value;

			val = GetNode(pdf, "Landscape", defaultValue: 0);
			prn.Orientation = (val.ToString() == "1" ? CoreWebView2PrintOrientation.Landscape : CoreWebView2PrintOrientation.Portrait);

			prn.ShouldPrintBackgrounds = true; //Z tym zawsze lepiej wygląda
		}

		//Zwraca argumenty formtujące wydruk dla wkhtmltopdf.exe odpowiadające konfiguracji
		public string WkHtmlToPdfPrintSettings() 
		{
			var result = new StringBuilder();
		
			var pdf = (XmlElement)config.DocumentElement.SelectSingleNode("Export"); //Najpierw odczytaj dane z pliku konfiguracji
			if (pdf != null)
			{
				object val;
				//Najpier odczytaj dane z sekcji Export:
				val = GetNode(pdf, "HeaderAndFooter", defaultValue: 1);
				var ShouldPrintHeaderAndFooter = Convert.ToBoolean(val);
				var ScaleFactor = Convert.ToDouble(GetNode(pdf, "ScaleFactor", defaultValue: 0.9));
				var PageWidth = Convert.ToDouble(GetNode(pdf, "PageWidth", defaultValue: -1));
				var PageHeight = Convert.ToDouble(GetNode(pdf, "PageHeight", defaultValue: -1));
				var MarginTop = Convert.ToDouble(GetNode(pdf, "MarginTop", defaultValue: -1));
				var MarginBottom = Convert.ToDouble(GetNode(pdf, "MarginBottom", defaultValue: -1));
				var MarginLeft = Convert.ToDouble(GetNode(pdf, "MarginLeft", defaultValue: -1));
				var MarginRight = Convert.ToDouble(GetNode(pdf, "MarginRight", defaultValue: -1));
				val = GetNode(pdf, "Landscape", defaultValue: 0);
				var Orientation = (val.ToString() == "1" ? CoreWebView2PrintOrientation.Landscape : CoreWebView2PrintOrientation.Portrait);

				//Dodatkowe parametry z sekcji WkHtmlToPdf:
				var	Zoom = 1.30d;
				var PageSize = "Letter";
				var Header = "header-spacing 8\r\n header-center \"[doctitle]\"\r\n header-font-size 8";
				var Footer = "footer-spacing 5\r\n footer-right \"[page]/[topage]\"\r\n footer-font-size 10";
				var OtherArgs = "log-level warn";

				var wk = (XmlElement)pdf.SelectSingleNode("CLI/WkHtmlToPdf"); //dane w konfiguracji specyficzne dla WkHtmlToPdf

				if (wk != null)
				{ //Odczytaj
					Zoom = Convert.ToDouble(GetNode(wk, "Zoom", defaultValue: Zoom));
					PageSize = Convert.ToString(GetNode(wk, "PageSize", isNumeric: false, defaultValue: PageSize));
					Header = Convert.ToString(GetNode(wk, "Header", isNumeric: false, defaultValue: Header));
					Footer = Convert.ToString(GetNode(wk, "Footer", isNumeric: false, defaultValue: Footer));
					OtherArgs = Convert.ToString(GetNode(wk, "OtherArguments", isNumeric: false, defaultValue: OtherArgs));
				}

				Zoom = Math.Round(ScaleFactor * Zoom,2);
				result.Append($" --zoom {Zoom.ToString(CultureInfo.InvariantCulture)}");
				if (MarginTop >= 0) result.Append($" --margin-top {MarginTop.ToString(CultureInfo.InvariantCulture)}in");
				if (MarginBottom >= 0)  result.Append($" --margin-bottom {MarginBottom.ToString(CultureInfo.InvariantCulture)}in");
				if (MarginLeft >= 0) result.Append($" --margin-left {MarginLeft.ToString(CultureInfo.InvariantCulture)}in");
				if (MarginRight >= 0) result.Append($" --margin-right {MarginRight.ToString(CultureInfo.InvariantCulture)}in");

				if (PageSize == "none")
				{
					if (PageWidth > 0) result.Append($" --page-width {PageWidth.ToString(CultureInfo.InvariantCulture)}in");
					if (PageHeight > 0) result.Append($" --page-height {PageHeight.ToString(CultureInfo.InvariantCulture)}in");
				}
				else 
					result.Append($" --page-size {PageSize}");

				if (Orientation == CoreWebView2PrintOrientation.Landscape) result.Append($" --orientation Landscape"); //Portrait jest domyślny

				if (ShouldPrintHeaderAndFooter)
				{
					result.Append(FlattenMultiline(" --", Header));
					result.Append(FlattenMultiline(" --", Footer));
				}

				result.Append(FlattenMultiline(" --", OtherArgs));

			}
			result.Append(" --read-args-from-stdin");
			return result.ToString();
		}

		//Funkcja "spłaszcza" wieloliniowy tekst w jedną linię, rozdzileaną odp. prefiksem
		//Argumenty:
		//	multiline:	tekst ze znakami nowej linii
		//	prefix:		prefiks, który będzie poprzedzał każdy znak
		private string FlattenMultiline(string prefix, string multiline)
		{
			string[] args = multiline.Split(new string[] { "\r\n" }, StringSplitOptions.RemoveEmptyEntries)
									  .Select(s => s.Trim())
									  .Where(s => s != string.Empty)
									  .ToArray();
			if (args.Length > 0) return prefix + String.Join(prefix, args);
			else return "";
		}

		//Zwraca atrybut wskazanego elementu konfiguracji
		//Argumenty:
		//	name:	nazwa atrybutu. Jeżeli wpiszesz ".", zwraca tekst elementu xPath. Czyli: ValueOf(".","UI\btnCopy) zwraca null, gdy nie istnieje
		//	xPath:	ścieżka do elementu (względem elementu <config>)
		//	defaultValue:	opcjonalne: domyślna wartość (gdy nie ma szukanego elementu).
		//(Można byłoby dać możliwość wskazywania XPath do atrybutu, ale podział na atrybut i element wydaje mi się w kodzie bardziej czytelny)
		public string ValueOf(string name, string xPath, string defaultValue = null)
		{
			XmlElement elm = (XmlElement) config.DocumentElement.SelectSingleNode(xPath);
			if (elm == null) return defaultValue;
			if (name == ".") return elm.InnerText;
						else if (elm.HasAttribute(name)) return elm.GetAttribute(name);
							 else return defaultValue;		
		}	

	}
}
