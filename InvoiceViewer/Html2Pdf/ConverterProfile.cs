// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml;

namespace InvoiceViewer.Html2Pdf
{
	//Opis wywołania zewnętrznego konwertera HTML -> PDF, odczytany z konfiguracji programu:
	//sekcja Export/CLI oraz jej kontener nazwany tak jak plik *.exe konwertera (np. <wkhtmltopdf>)
	internal sealed class ConverterProfile
	{
		//Ścieżka do programu konwertera
		public string ExePath { get; private set; }

		//Nazwa kontenera z ustawieniami konwertera: nazwa pliku *.exe bez rozszerzenia, małymi literami, ze spacjami zamienionymi na "_"
		public string Name { get; private set; }

		//Argumenty z elementu <Arguments> kontenera (bez komentarzy, w jednej linii, z wypełnionymi polami {...})
		public string Arguments { get; private set; } = "";

		//true, gdy kontener zawiera element <SessionMode>: konwerter działa w trybie responsywnym stdin
		//(jeden proces dla wielu plików, polecenia przekazywane przez standardowe wejście)
		public bool SessionMode { get; private set; }

		//Argumenty uruchamiające tryb responsywny stdin (<SessionMode>/<ArgsPrefix>), po przetworzeniu jak <Arguments>
		public string ArgsPrefix { get; private set; } = "";

		//Kodowanie linii poleceń i komunikatów konwertera (<SessionMode>/<Encoding>)
		public Encoding Encoding { get; private set; } = new UTF8Encoding(false);

		//Wzorce komunikatów konwertera (<SessionMode>/<Patterns>); null = konwerter nie wypisuje takiego komunikatu
		public Regex ReadyPattern { get; private set; } //gotowy do wczytania pierwszej linii poleceń
		public Regex DonePattern { get; private set; }  //konwersja wykonana
		public Regex ErrorPattern { get; private set; } //błąd konwersji (konwerter czeka na następne polecenie)

		//Limit bezczynności konwertera w sekundach (Export/CLI/Timeout)
		public int TimeoutSeconds { get; private set; } = 5;

		//Interwał sprawdzania stanu konwertera / pliku PDF w milisekundach (Export/CLI/CheckInterval; starszy zapis: Export/CLI/Timeout/CheckMiliseconds)
		public int CheckMiliseconds { get; private set; } = 50;

		//Wbudowane ustawienia wkhtmltopdf.exe: używane, gdy w konfiguracji nie ma kontenera <wkhtmltopdf>
		//(takie same jak w przykładowym pliku Config.xml)
		private const string DefaultWkHtmlToPdf = @"
			<wkhtmltopdf>
				<ScaleCorrection>1.27</ScaleCorrection>
				<Arguments>
					--page-size {PageSize}
					--page-width {PageWidth}in
					--page-height {PageHeight}in
					--orientation {Orientation}
					--zoom {Zoom}
					--margin-top {MarginTop}in
					--margin-bottom {MarginBottom}in
					--margin-left {MarginLeft}in
					--margin-right {MarginRight}in
					--header-spacing 8
					--header-center ""[doctitle]""
					--header-font-size 8
					--footer-spacing 5
					--footer-right ""[page]/[topage]""
					--footer-font-size 10
					--javascript-delay 0
				</Arguments>
				<SessionMode>
					<ArgsPrefix>--read-args-from-stdin --log-level info</ArgsPrefix>
					<Encoding>ANSI</Encoding>
					<Patterns>
						<Done>^Done$</Done>
					</Patterns>
				</SessionMode>
			</wkhtmltopdf>";

		private ConverterProfile() { }

		//Zwraca nazwę kontenera ustawień dla wskazanego pliku *.exe
		public static string ContainerName(string exePath)
		{
			return Path.GetFileNameWithoutExtension(exePath.Trim().Trim('"')).ToLowerInvariant().Replace(' ', '_');
		}

		//Tworzy opis konwertera na podstawie konfiguracji programu
		//Argumenty:
		//	exePath:	ścieżka do programu konwertera
		//	settings:	obiekt reprezentujący plik konfiguracyjny
		//Zgłasza wyjątek ArgumentException, gdy w konfiguracji jest błąd (np. niepoprawne wyrażenie regularne lub nazwa kodowania)
		public static ConverterProfile Load(string exePath, SerializableSettings settings)
		{
			var profile = new ConverterProfile { ExePath = exePath.Trim().Trim('"'), Name = ContainerName(exePath) };

			XmlElement export = settings.Element("Export");
			XmlElement cli = settings.Element("Export/CLI");

			//Limit bezczynności: <Timeout>5</Timeout>, albo (starszy format) <Timeout><IdleSeconds>5</IdleSeconds></Timeout>
			var timeout = cli?.SelectSingleNode("Timeout") as XmlElement;
			if (timeout != null)
			{
				string seconds = timeout.SelectSingleNode("IdleSeconds")?.InnerText ?? (timeout.SelectSingleNode("*") == null ? timeout.InnerText : null);
				double? value = ParseNumber(seconds);
				if (value.HasValue && value.Value > 0) profile.TimeoutSeconds = (int)Math.Ceiling(value.Value);
			}

			//Interwał sprawdzania: <CheckInterval>50</CheckInterval>, albo (starszy format) <Timeout><CheckMiliseconds>50</CheckMiliseconds></Timeout>
			//(zaokrąglany w górę: wartość 0 oznaczałaby sprawdzanie bez przerw, obciążające procesor)
			double? interval = ParseNumber(cli?.SelectSingleNode("CheckInterval")?.InnerText)
							?? ParseNumber(cli?.SelectSingleNode("Timeout/CheckMiliseconds")?.InnerText);
			if (interval.HasValue && interval.Value > 0) profile.CheckMiliseconds = (int)Math.Ceiling(interval.Value);

			//Kontener z ustawieniami konwertera (szukany po nazwie lokalnej, bez XPath: nazwa pliku nie musi być poprawną nazwą XML)
			XmlElement container = null;
			if (cli != null)
			{
				foreach (XmlNode node in cli.ChildNodes)
				{
					if (node is XmlElement element && element.LocalName == profile.Name) { container = element; break; }
				}
			}
			if (container == null && profile.Name == "wkhtmltopdf")
			{
				var doc = new XmlDocument();
				doc.LoadXml(DefaultWkHtmlToPdf);
				container = doc.DocumentElement;
			}
			if (container == null) return profile; //zwykły program zewnętrzny, bez dodatkowych ustawień

			var fields = Fields(export, container);
			profile.Arguments = ExpandArguments(container.SelectSingleNode("Arguments")?.InnerText, fields);

			var session = container.SelectSingleNode("SessionMode") as XmlElement;
			if (session != null)
			{
				profile.SessionMode = true;
				profile.ArgsPrefix = ExpandArguments(session.SelectSingleNode("ArgsPrefix")?.InnerText, fields);
				profile.Encoding = ParseEncoding(session.SelectSingleNode("Encoding")?.InnerText);
				profile.ReadyPattern = ParsePattern(session, "Patterns/Ready");
				profile.DonePattern = ParsePattern(session, "Patterns/Done");
				profile.ErrorPattern = ParsePattern(session, "Patterns/Error");
			}
			return profile;
		}

		//Wartości pól, które można użyć w <Arguments> i <ArgsPrefix> (null = brak wartości w konfiguracji)
		private static Dictionary<string, string> Fields(XmlElement export, XmlElement container)
		{
			var fields = new Dictionary<string, string>(StringComparer.Ordinal);
			foreach (var name in new[] { "MarginTop", "MarginBottom", "MarginLeft", "MarginRight" })
			{
				fields[name] = FormatNumber(ParseNumber(export?.SelectSingleNode(name)?.InnerText));
			}

			//Rozmiar strony: albo nazwa formatu ({PageSize}), albo wymiary ({PageWidth}, {PageHeight}) - drugie pozostają bez wartości,
			//więc linie <Arguments> z nimi są pomijane (można więc umieścić w <Arguments> oba warianty)
			var format = PageFormat.FromExport(export);
			fields["PageSize"] = format.Name;
			fields["PageWidth"] = format.IsCustom ? FormatNumber(format.Width) : null;
			fields["PageHeight"] = format.IsCustom ? FormatNumber(format.Height) : null;

			double scale = ParseNumber(export?.SelectSingleNode("ScaleFactor")?.InnerText) ?? 1.0;
			double correction = ParseNumber(container.SelectSingleNode("ScaleCorrection")?.InnerText) ?? 1.0;
			fields["Zoom"] = FormatNumber(Math.Round(scale * correction, 2));

			fields["Orientation"] = export?.SelectSingleNode("Landscape")?.InnerText.Trim() == "1" ? "landscape" : "portrait";
			return fields;
		}

		//Przetwarza tekst elementu <Arguments> (lub <ArgsPrefix>) na pojedynczą linię argumentów:
		//	- pomija komentarze: od "//" do końca linii (gdy "//" zaczyna linię, albo poprzedza je odstęp, poza cudzysłowem),
		//	- pomija znaki nowej linii, tabulacje i odstępy na początku i końcu linii,
		//	- wypełnia pola {Nazwa} (wielkość liter ma znaczenie; nieznane pola, np. {page}, pozostają bez zmian),
		//	- pomija całą linię, gdy zawiera pole, dla którego w konfiguracji nie ma wartości (np. usunięty element <MarginTop>),
		//	- zastępuje pole {Path:ścieżka} pełną ścieżką: jak wszędzie w konfiguracji, ścieżka względna jest liczona od folderu programu,
		//	  można w niej używać zmiennych środowiskowych (np. %temp%). Wynik jest znormalizowany (bez "..\"). Ścieżka nie może zawierać "}".
		internal static string ExpandArguments(string text, IDictionary<string, string> fields)
		{
			if (string.IsNullOrWhiteSpace(text)) return "";

			var result = new List<string>();
			foreach (string rawLine in text.Split(new[] { "\r\n", "\n", "\r" }, StringSplitOptions.None))
			{
				string line = RemoveComment(rawLine).Replace('\t', ' ').Trim();
				if (line.Length == 0) continue;

				bool missing = false;
				//Jedno wyrażenie dla obu rodzajów pól, aby tekst wstawionej ścieżki nie był ponownie przeszukiwany
				line = Regex.Replace(line, @"\{Path:([^}]+)\}|\{(\w+)\}", match =>
				{
					if (match.Groups[1].Success) return ExpandPath(match.Groups[1].Value);
					if (!fields.TryGetValue(match.Groups[2].Value, out string value)) return match.Value; //nie nasze pole
					if (value == null) { missing = true; return ""; }
					return value;
				});
				if (!missing) result.Add(line);
			}
			return string.Join(" ", result);
		}

		//Pomocnicze: wartość pola {Path:ścieżka} (por. ExpandArguments()) - pełna, znormalizowana ścieżka
		//Nie sprawdza, czy plik istnieje: brak pliku zgłasza (lub pomija) sam konwerter
		private static string ExpandPath(string path)
		{
			path = path.Trim();
			try
			{
				return Path.GetFullPath(Program.FullPath(path));
			}
			catch (Exception ex) when (ex is ArgumentException || ex is NotSupportedException || ex is PathTooLongException)
			{
				throw new ArgumentException(Program.Label("Exception.InvalidPathField", new Program.Args { { "%path%", path }, { "%message%", ex.Message } }), ex);
			}
		}

		//Usuwa z linii komentarz (por. ExpandArguments())
		private static string RemoveComment(string line)
		{
			bool inQuotes = false;
			for (int i = 0; i < line.Length - 1; i++)
			{
				char c = line[i];
				if (c == '"') inQuotes = !inQuotes;
				else if (!inQuotes && c == '/' && line[i + 1] == '/' && (i == 0 || char.IsWhiteSpace(line[i - 1])))
					return line.Substring(0, i);
			}
			return line;
		}

		//Zwraca liczbę z tekstu konfiguracji (separator dziesiętny: kropka lub przecinek), null gdy tekst jest pusty lub niepoprawny
		private static double? ParseNumber(string text)
		{
			if (string.IsNullOrWhiteSpace(text)) return null;
			if (double.TryParse(text.Trim().Replace(',', '.'), NumberStyles.Float, CultureInfo.InvariantCulture, out double value)) return value;
			return null;
		}

		private static string FormatNumber(double? value)
		{
			return value?.ToString(CultureInfo.InvariantCulture);
		}

		//Kodowanie wg <Encoding>: puste = UTF-8 (bez BOM), "ANSI" = domyślna strona kodowa Windows dla programów nie używających Unicode
		private static Encoding ParseEncoding(string name)
		{
			name = name?.Trim();
			if (string.IsNullOrEmpty(name)) return new UTF8Encoding(false);
			if (string.Equals(name, "ANSI", StringComparison.OrdinalIgnoreCase)) return Encoding.Default;
			Encoding encoding;
			try
			{
				encoding = Encoding.GetEncoding(name);
			}
			catch (ArgumentException)
			{
				throw new ArgumentException($"Nieznane kodowanie znaków w konfiguracji konwertera (Export/CLI/.../SessionMode/Encoding): '{name}'");
			}
			return encoding is UTF8Encoding ? new UTF8Encoding(false) : encoding; //bez BOM przed pierwszą linią poleceń
		}

		//Wyrażenie regularne z elementu wzorca (null, gdy elementu nie ma lub jest pusty)
		private static Regex ParsePattern(XmlElement session, string xPath)
		{
			string text = session.SelectSingleNode(xPath)?.InnerText;
			if (string.IsNullOrEmpty(text)) return null;
			try
			{
				return new Regex(text);
			}
			catch (ArgumentException ex)
			{
				throw new ArgumentException($"Niepoprawne wyrażenie regularne w konfiguracji konwertera (Export/CLI/.../SessionMode/{xPath}): '{text}'. {ex.Message}");
			}
		}
	}
}
