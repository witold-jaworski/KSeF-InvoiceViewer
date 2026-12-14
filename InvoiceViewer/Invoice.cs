// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Collections.Generic;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml;
using System.Xml.Schema;
using System.Xml.Serialization;
using static InvoiceViewer.Program;

namespace InvoiceViewer
{
	internal class Invoice : ListViewItem
	{
		//Stałe
		private const string XPath_InvDate = "//*[local-name()='P_1']";  //ścieżka do daty faktury 
		private const string XPath_InvNumber = "//*[local-name()='P_2']"; //ścieżka do numeru faktury
		private const string XPath_ErrNode = "//Error"; //Ścieżka do ew. informacji o błędzie (Error nie ma przestrzeni nazw)
		private const string XPath_ErrSource = "//*[@tag='error']"; //ew. węzeł oznaczony jako źródło błędu
		private const string XPath_ExtraCheck = "../*[local-name()='DodatkowaWalidacja']"; //ew. węzeł z błędem dodatkowej walidacji (XPath względem xmlError)

		//Pola klasy (inicjowane pryz okazji utworzenia pierwszej instancji - por. konstruktor)
		private static string editableFields; //pola edycji
		private static string non_editableContainers; //nazwy ewentualnych elementów - zasobników, dla których wyłączamy edycję
		private static readonly CultureInfo htmlCInfo; //Format liczb w formularzu
		private static XmlSchemaSet xsdSchema; //Schemat (najlepiej - z importami zmienionymi na ścieżki lokalne)
		
		//Pola instancji
		private string xmlFilePath; //nazwa pliku źródłowego (pełna ścieżka - taka, jaką otrzymaliśmy w konstruktorze)
		private XmlDocument xml; //dokument źródłowy
		private XmlNode xmlError; //ew. węzeł z błędem
		private int lastID = 0;//pomocnicze: ostatnie użyte id (do oznaczania edytowalnych pól w dokumencie - por. AddTagId()) 
		//Konstruktor klasy:
		static Invoice()
		{
			htmlCInfo = new CultureInfo("pl-PL");
			//Na wszelki wypadek (taki format sosuję w IV.xslt)
			htmlCInfo.NumberFormat.NumberDecimalSeparator = ",";
			htmlCInfo.NumberFormat.NumberGroupSeparator = " ";
		}
		//Konstruktor
		//Argumenty:
		//	fileName: pełna ścieżka do pliku - np. "C:\\Users\\Hyperbook\\Documents\\ZigZak\\Inne\\KSeF\\Testy\\Result\\FV1234_2023.invld"
		public Invoice(string fileName) : base(Path.GetFileNameWithoutExtension(fileName))  //nazwa pliku bez rozszerzenia jest w this.Text
		{
			//Inicjalizacja pól klasy:
			if (editableFields == null) editableFields = Program.Cnf("EditableFields", defaultValue : String.Empty); //Opóźniona inicjalizacja pola klasy (domyślnie: bez pól edycji)
			if (non_editableContainers == null) non_editableContainers = Program.Cnf("DoNotModify", defaultValue: String.Empty); //Opóźniona inicjalizacja pola klasy (domyślnie: bez ograiczeń)
			if (!isSchemaLoaded) xsdSchema = LoadInvoiceSchema();

			//Inicjalizacja pól tej instancji:
			switch (Path.GetExtension(fileName).ToLowerInvariant())
			{
				case ".xml":
					ToNormal(rename: false);
					break;
				case ".invld":
					ToInvld(rename: false);
					break;
				case ".err":
					ToError(rename: false);
					break;
				default:
					throw new ArgumentException(Program.Label("Exception.Invoice.UnknownExtension", new Program.Args { { "%fname%", Path.GetFileName(fileName) } }));
			}
			xmlFilePath = fileName;

			LoadInvoiceData();
		}

		//Zwraca true, gdy plik ma jedno z obsługiwanych rozszerzeń (*.xml, *.invld, *.err - bez względu na wielkość liter)
		//Argumenty:
		//	fileName:	nazwa lub ścieżka do pliku
		public static bool IsSupportedFile(string fileName)
		{
			switch (Path.GetExtension(fileName).ToLowerInvariant())
			{
				case ".xml":
				case ".invld":
				case ".err":
					return true;
				default:
					return false;
			}
		}

		//Zwraca true, gdy załadowano schemat faktur
		public static bool isSchemaLoaded { get { return xsdSchema != null; } } 

		//Pomocnicza: ładuje dane faktury (wykorzystywana w konstruktorze i w CancelEdits())
		private void LoadInvoiceData()
		{
			xml = Program.LoadXmlFile(xmlFilePath);

			this.ToolTipText = Description();

			this.xmlError = xml.SelectSingleNode(XPath_ErrNode);    //xmlError może być null, gdy dokument jest OK.
			if (xmlError != null) MarkErrorSource(xmlError.SelectSingleNode("XPath"));
		}
		//Pomocnicza: ładuje schemę faktury
		private XmlSchemaSet LoadInvoiceSchema()
		{
			string fileName = Program.Cnf("XSDfile", defaultValue: string.Empty);
			if (fileName == string.Empty) return null;
			string ns = Program.Cnf("XSDns");

			var result = new XmlSchemaSet();
			result.XmlResolver = new XmlUrlResolver();
			result.Add(ns, Program.FullPath(fileName));
			return result;
		}


		//Pomocnicza: dodaje do elementy xml atrybut o podanej nazwie i wartości
		//Argumenty:
		//	elm:	element, do którego dodajemy atrybut (musi pochodzić z dokumentu this.xml)
		//	name:	nazwa atrybutu
		//	value:	wartość atrybutu.
		private void AddAttribute(XmlNode elm, string name, string value)
		{
			if (elm != null)
			{
				XmlAttribute attr = xml.CreateAttribute(name);
				attr.Value = value;
				elm.Attributes.Append(attr);
			}
		}
		//Pomocnicza: oznacza wybrany element dokumentu atrybutem "tag" = "error"
		//Argumenty:
		//	xpathNode: węzeł, zawierający xpath do elementu, który wywołał błąd. Jeżeli null - procedura nic nie robi
		private void MarkErrorSource(XmlNode xpathNode)
		{
			if (xpathNode == null) return; //Nie ma czego zaznaczać
			string xpath = xpathNode.InnerText;
			XmlNode elm = xmlError.SelectSingleNode(xpath);
			AddAttribute(elm, "tag", "error");
		}

		//Wykonuje na elementach gałęzi XML zaczynającej się od <root> wskazaną akcję 
		//Argumenty:
		//	root:			początkowy węzeł fragmentu XML
		//	action:			procedura void action(XmlNode), która będzie wykonana dla każdego napotkanego elementu
		//	processSiblings:opcjonalny. false, jeżeli nie przetwarzać elementów następujących po <root>. Domyślnie: true
		private void ProcessXML(XmlNode root, Action<XmlElement> action, bool processSiblings = true)
		{
			if (root == null) return;
			if (root is XmlElement)
			{
				if (root.HasChildNodes)
					ProcessXML(root.FirstChild, action);

				if (processSiblings && root.NextSibling != null)
					ProcessXML(root.NextSibling, action);

				action((XmlElement)root);
			}
			else
			{
				if (processSiblings && root.NextSibling != null)
					ProcessXML(root.NextSibling, action);
			}
		}

		//Procedura: dodaje do wskazanego węza atrybut "tag" o wartości Id (do wywołania w ProcessXML)
		//Argument:
		//	elm: element, do którego dodajemy atrybut
		private void AddTagId(XmlElement elm)
		{
			if (!elm.HasAttribute("tag") && editableFields.Contains(elm.LocalName + ";")) //Węzeł nie ma jeszcze tego atrybutu, i jest na liście "edytowalnych"
			{
				//sprawdź, czy ten element nie jest wykluczony z edycji ze względu na to, gdzie się znajduje:
				if(non_editableContainers != String.Empty) //Jeżeli w ogóle postawiono takie ograniczenia:
				{
					XmlNode node = elm;
					while (node.ParentNode != null)
					{
						node = node.ParentNode;
						if (non_editableContainers.Contains(node.LocalName + ";")) return;
					}
				}

				//jeżeli element można edytować:
				lastID += 1;
				AddAttribute(elm, "tag", lastID.ToString());
			}
		}

		//Procedura: usuwa puste elementy oraz atrybuty "tag" (do wywołania w ProcessXML)
		//Argument:
		//	elm: element, do którego dodajemy atrybut
		private void ClearElement(XmlElement elm)
		{
			if (elm.HasAttribute("tag") && elm.Attributes["tag"].Value != "error") elm.RemoveAttribute("tag"); //Usuń ew. tag, za wyjątkiem oznaczenia "error"

			if (!elm.HasChildNodes || elm.SelectNodes("*").Count == 0) //Jeżeli element nie ma elementów potomnych:
			{
				if(elm.InnerText == null || elm.InnerText == "") //Jeżeli jego tekst jest pusty:
				{
					elm.ParentNode.RemoveChild(elm); //usuń go!
				}
			}
		}


		//Pomocnicza: zwraca url dla lokalnego pliku (używany w urlPDF i urlHTML)
		//Argumenty:
		//	path: pełna ścieżka do pliku
		private Uri FileUri(string path)
		{
			return new System.Uri(path);
			//return uri.AbsoluteUri;
		}

		private string Description()
		{
#pragma warning disable IDE0028 // Simplify collection initialization
			Program.Args args = new Program.Args();
#pragma warning restore IDE0028 // Simplify collection initialization
			args.Add("%invoice%", xml.SelectSingleNode(XPath_InvNumber));
			args.Add("%date%", xml.SelectSingleNode(XPath_InvDate));

			return args.Count == 2 ? Program.Label("Tooltip.listInvoices", args) : Program.Label("Tooltip.Error");
		}

		//Ścieżka do pliku z podglądem tej faktury w HTML
		internal string PathToHTMLPreview()
		{
			return Program.FilePath("HTMLdir") + this.Text + ".html"; // *wycofane* : (IsEdited ? ".edit.html" : ".html");
		}

		//url do pliku PDF tej faktury
		public Uri UrlPDF()
		{
			return FileUri(Program.FilePath("PDFdir") + this.Text + ".pdf");
		}

		//url do pliku HTML tej faktury
		public Uri UrlHTML()
		{
			if (!File.Exists(PathToHTMLPreview())) //Opóźnione tworzenie pliku podglądu
			{
				Program.XmlToHtml(xml, PathToHTMLPreview());
			}
			return FileUri(PathToHTMLPreview());
		}

		//Zwraca zawartość faktury jako tekst HTML (tak wyświetlamy fakturę w trybie edycji)
		public string AsHTML()
		{
			return Program.XmlToHtmlString(xml);
		}

		//Zapisuje fakturę w postaci pliku Html nadającego się do eksportu/dalszego przetwarzania
		//Argumenty:
		//	settings: konfiguracja programu (do przekazania wywołanej procedurze)
		//Zwraca pełną ścieżkę do utworzonego pliku *.html
		public string ExportToHtml(SerializableSettings settings)
		{
			return Program.ExportToHtml(xml,Path.GetFileNameWithoutExtension(xmlFilePath),settings);
		}
		//Komunikat, odczytany z elementu Error (null, gdy dokument nie ma takiego elementu)
		public string ErrorMessage
		{
			get
			{
				if (this.xmlError != null)
				{
					string src;
					string desc;

					src = xmlError.SelectSingleNode("Source")?.InnerText ?? "";	//Element <Error> może być niekompletny
					desc = xmlError.SelectSingleNode("Description")?.InnerText ?? "";
					desc = desc.Trim(new char[] { '\r', '\n' }); //Procesor zostawia czasami znak nowej linii na końcu
					//Panel komunikatu ma miejsce na dwa wiersze i sam zawija w nich tekst: ewentualne linie łączymy w jedną, rozdzielając spacją
					//(dotąd XML zostawiał samo "\n", które pole tekstowe pomijało, "sklejając" sąsiednie słowa)
					desc = String.Join(" ", desc.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries)
												.Select(line => line.Trim()).Where(line => line != ""));
					if (desc.Contains("'DodatkowaWalidacja'")) //gdy wszystko inne jest dobrze:
					{
						var extraCheck = xmlError.SelectSingleNode(XPath_ExtraCheck);
						if (extraCheck != null) //.. to pokaż komunikat z <DodatkowaWalidacja>
						{
							src = Program.Label("Label.ExtraValidation");
							desc = extraCheck.InnerText;
						}
					}
					return Program.Label("Message.Error", new Args { { "%desc%", desc }, { "%src%", src } });
				}
				else return String.Empty;
			}
		}

		//Usuwa plik faktury (pamiętaj, aby po wywołaniu tego polecenia usunąć tę pozycję z listy!)
		//Usuwa także ewentualny plik *.bad o tej samej nazwie (oryginał uszkodzonego pliku, zastąpionego przez *.err - por. Program.ReplaceWithErrorFile)
		public void RemoveFile()
		{
			File.Delete(xmlFilePath);
			File.Delete(Path.ChangeExtension(xmlFilePath, "bad")); //File.Delete nie zgłasza błędu, gdy pliku nie ma
		}
		//Pomocnicze: zmienia rozszerzenie pliku xml na wskazane (zmienia także pole xmlFilePath)
		//Argumenty:
		//	extension: nowe rozszerzenie (bez kropki!)
		private void ChangeXmlFileExtensionTo(string extension)
		{
			string newPath = Path.ChangeExtension(xmlFilePath, extension);
			if (newPath != xmlFilePath) 
			{
				File.Move(xmlFilePath, newPath);
				xmlFilePath = newPath;
			}
		}

		//Zmienia element na "normalny" 
		//Argumenty:
		//	rename:	opcjonalny: false, jeżeli nie zmieniać rozszerzenia
		public void ToNormal(bool rename = true)
		{
			if (rename) ChangeXmlFileExtensionTo("xml");
			this.ImageIndex = 0;
			this.ForeColor = System.Drawing.SystemColors.WindowText;
		}

		//Zmienia element na "do poprawy" 
		//Argumenty:
		//	rename:	opcjonalny: false, jeżeli nie zmieniać rozszerzenia
		public void ToInvld(bool rename = true)
		{
			if (rename) ChangeXmlFileExtensionTo("invld");
			this.ImageIndex = 1;
			this.ForeColor = System.Drawing.Color.SaddleBrown;
		}

		//Zmienia element na "błędny" 
		//Argumenty:
		//	rename:	opcjonalny: false, jeżeli nie zmieniać rozszerzenia
		public void ToError(bool rename = true)
		{
			if (rename) ChangeXmlFileExtensionTo("err");
			this.ImageIndex = 2;
			this.ForeColor = System.Drawing.Color.Crimson;

		}

		//Wprowadza fakturę w tryb edycji
		public void Edit()
		{
			lastID = 0;
			ProcessXML(xml.DocumentElement, AddTagId); //Nanieś na elementy numery identyfikacyjne.

			//Oczyść numerów identyfikacyjnych ew. zasobniki podane za pomocą XPath:
			string[] excludes = non_editableContainers.Split(';');
			XmlNamespaceManager nsm = null;
			foreach (string item in excludes) 
			{ 
				if (item.StartsWith("//"))
				{
					if (nsm == null)  //Inicjuj NamespaceManager tylko wtedy, gdy jest to potrzebne
					{
						nsm = new XmlNamespaceManager(xml.NameTable);
						nsm.AddNamespace("ksf", Program.Cnf("XSDns")); //Na wszelki wypadek: przypisz namespace faktury do przedrostka "ksf:"
					}
					ProcessXML(xml.SelectSingleNode(item, nsm), ClearElement, processSiblings: false); //Usuń z tego elementu ewentualne atrybuty "tag", nie ruszaj przypadkiem następnego!
				}
			}
		}
		//Zwraca True, gdy faktura jest w trakcie edycji
		public bool IsEdited { get { return lastID > 0; } }

		//Rezygnacja z edycji
		public void CancelEdits()
		{
			if (!IsEdited) return;
			lastID = 0;
			LoadInvoiceData(); //Załaduj oryginalne dane z pliku faktury.
		}

		//Pomocnicza (dla większej czytelności kodu)
		//Argumenty:
		//	elm: sprawdzany element
		//Zwraca true, gdy podane pole jest polem numerycznym (w editableFields jest poprzedzone "#")
		private bool IsNumeric(XmlNode elm)
		{
			return editableFields.Contains("#" + elm.LocalName + ";");
		}
		//Procedura przypisuje polu o podanym id wartość
		//Argumenty:
		//	tag:	identyfikator pola (wartość atrybutu "tag")
		//	value:	nowa zawartość pola
		//Jeżeli nie udało się znaleźć pola - zwraca false.
		public bool SetField(string tag, string value)
		{
			XmlNode node = xml.SelectSingleNode("//*[@tag='" + tag + "']");
			if (node == null) return false;
			if (IsNumeric(node))
			{
				//Kwoty: decimal (bez błędów zaokrągleń i bez zapisu wykładniczego, np. 1E+16, którego nie akceptuje schemat).
				//Usuń z tekstu z przeglądarki ewentualne odstępy (także twarde spacje: &nbsp;) i znaczniki nowej linii:
				string number = value.Replace("&nbsp;", "").Replace(" ", "").Replace(" ", "").Replace("<br>", "").Trim();
				if (Decimal.TryParse(number, NumberStyles.Number, htmlCInfo, out decimal amount))
					node.InnerText = amount.ToString(CultureInfo.InvariantCulture);
				else //Niepoprawna liczba: zapisz ją tak, jak wpisano - weryfikacja ze schematem (Verify()) wskaże to pole jako błędne
					node.InnerText = number;
			}
			else
					node.InnerText = value.Replace("<br>","\r\n");	
			return true;
		}

		//Pomocnicza: usuwa element z atrybutem tag = "error" oraz węzeł Error (o ile istnieją)
		private void ClearErrorInfo()
		{
			if (xmlError != null) xmlError.ParentNode.RemoveChild(xmlError);//Nie wiem dlaczego, ale podstawienie xml.DocumentElement.RemoveChild(xmlError) wywoływało błąd "to nie moje dziecko"
			xmlError = null;
			XmlElement err = (XmlElement) xml.SelectSingleNode(XPath_ErrSource); //element z atrybutem "tag" = "error"
			if (err != null) err.RemoveAttribute("tag");
		}

		//Pomocnicza: tworzy element Error oraz oznacza w dokumencie węzeł (sender) atrybutem "tag" = "error"
		//Argumenty:
		//	ex:	przechwycony wyjątek
		private void ApplyErrorInfo(Exception ex) 
		{ 
			if (ex == null) return;

			//Stwórz nowy element Error:
			XmlNode desc;
			XmlNode src;
			XmlElement error;
			if (xmlError == null)
			{
				error = xml.CreateElement("Error");
				xml.DocumentElement.AppendChild(error);
				AddAttribute(error, "number", "0");
				desc = xml.CreateElement("Description");
				src = xml.CreateElement("Source");
				error.AppendChild(src);
				error.AppendChild(desc);
			}
			else //element Error istnieje 
			{
				error = (XmlElement) xmlError;
				desc = error.SelectSingleNode("Description");
				src = error.SelectSingleNode("Source");
			}
			error.SetAttribute("number", ex.HResult.ToString("X8"));
			desc.InnerText = Program.RemoveNamespacesFromMessage(ex.Message);
			src.InnerText = ex.Source;
			
			xmlError = error;

			//Spróbuj oznaczyć węzeł - przyczynę błędu:
			if (ex is XmlSchemaValidationException)
			{
				object source = ((XmlSchemaValidationException) ex).SourceObject;
				if (source != null && source is XmlNode)
				{
					XmlElement elm;
					if(source is XmlElement) elm = (XmlElement) source;
					else elm = (XmlElement)((XmlNode) source).ParentNode;
					AddAttribute(elm, "tag", "error");
				}

			}
		}

		//Weryfikacja poprawności faktury (za pomocą schematu XSD)
		//Uwaga! usuwa z dokumentu wszystkie atrybuty "tag" z identyfikatorami
		//Jeżeli walidacja się nie powiodła: oznacza węzeł - przyczynę błędu atrybutem "tag" = "error" oraz aktualizuje element <Error>
		public bool Verify()
		{
			ProcessXML(xml.DocumentElement, ClearElement); //Przygotowanie: usuń atrybuty "tag" (za wyjątkiem tagu "error") i puste węzły
			ClearErrorInfo(); //usuń ewentualne: element <Error> oraz tag="error"
			xml.Schemas = xsdSchema;
			try
			{
				xml.Validate(null);
			}
			catch (Exception ex)
			{
				ApplyErrorInfo(ex); //Utwórz nowy węzeł Error, oraz oznacz tagiem "error" element wskazany jako źródło błędu
				return false;
			}

			return true;
		}

		//Zapisanie rezultatów edycji (może zmienić status faktury z OK na Invld, lub z Invld na OK)
		public void ApplyEdits()
		{
			if (!IsEdited) return;
			lastID = 0;
			xml.Save(xmlFilePath);
			try //Na wszelki wypadek, bo to usunięcie nie jest krytyczne. 
			{
				File.Delete(this.PathToHTMLPreview()); 
			}
			catch (Exception ex) //Czasami ten plik był sygnalizowany jako zajęty, dopóki jawnie nie zamknąłem Writera wykorzystywanego w transformacji (por. Program.XmlToHtml).
			{
				MessageBox.Show(ex.Message, ex.Source, MessageBoxButtons.OK, MessageBoxIcon.Warning);
			}
		}

	}
}
