// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using InvoiceViewer;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace InvoiceViewer.Html2Pdf
{
	//Konwersja listy faktur z XML na PDF
	internal class Converter
	{
		protected ExProcessor _processor = null; //Procesor, który ma być użyty

		//Tworzy nową instancję konwertera, na podstawie argumentów prorgamu i konfiguracji dobiera odpowiedni procesor
		//Argumenty:
		//	htmlOnly:	true dla argumentu toHtml: pliki HTML pozostają w folderze wynikowym, bez konwersji na PDF
		public Converter(Program.Args progArgs, SerializableSettings settings, bool htmlOnly = false)
		{
			if (htmlOnly) //Żaden konwerter na PDF nie jest potrzebny (nie jest też potrzebne okno z WebView2)
			{
				_processor = new HtmlOnly();
				return;
			}

			if (Program.runningAsSystemUser) _processor = new None(); //w tym przypadku każda metoda jest dobra, aby zablokować użycie formularza z WebView2
																	  //Jeżeli w argumentach wskazano zewnętrzny program:
			//Zewnętrzny konwerter: wskazany w argumencie htmlToPdfCmd "program.exe[;argumenty]", albo wkhtmltopdf.exe obok InvoiceViewer.exe
			string exePath = null, cmdArgs = "";
			if (progArgs.ContainsKey("htmlToPdfCmd"))
			{
				var cmd = progArgs["htmlToPdfCmd"];
				int separator = cmd.IndexOf(';');
				exePath = separator < 0 ? cmd : cmd.Substring(0, separator);
				if (separator >= 0) cmdArgs = cmd.Substring(separator + 1);
			}
			else if (File.Exists(Program.FullPath("wkhtmltopdf.exe")))
			{
				exePath = Program.FullPath("wkhtmltopdf.exe");
			}

			if (exePath != null)
			{
				//Ustawienia z kontenera Export/CLI/<nazwa programu>: gdy zawiera <SessionMode> - tryb responsywny stdin (jeden proces dla wszystkich plików)
				var profile = ConverterProfile.Load(exePath, settings);
				if (profile.SessionMode) _processor = new ExternalSession(profile, cmdArgs);
				else _processor = new External(profile, cmdArgs);
			}
			//gdy żaden z powyższych - to _processor pozostanie == null, i .Enabled będzie zwracać False
		}

		//true, gdy należy zastosować zamiast domyślnego przetwarzania opartego o formularz i WebView2.PrintToPdfAsync()
		public bool Enabled => _processor != null;

		//Przetwarza pliki faktur
		//Argumenty:
		//	invices:	lista faktur (taka, jak do wyświetlenia na liście na formularzu)
		public void ToPdf(Collection<ListViewItem> invoices)
		{
			using (_processor) 
			{
				for (int i = 0; i < invoices.Count; i++)
				{
					var invoice = invoices[i] as Invoice;
					string htmlFilePath;
					try
					{
						htmlFilePath = invoice.UrlHTML().LocalPath; //Tworzy plik *.html i zwraca jego ścieżkę
					}
					catch (Exception ex) //np. błąd transformacji XSLT: zgłoś go i przejdź do następnej faktury
					{
						Program.BatchLogger?.LogFailure(invoice.Text + ".xml", $"Błąd podczas tworzenia pliku HTML:\n{ex.Message}");
						Console.WriteLine($"{invoice.Text}: {ex.Message}");
						continue;
					}
					_processor.Process(htmlFilePath);
					//Posprzątaj po sobie (na wszelki wypadek daj programowi czas na "odczepienie" się od pliku źródłowego)
					if (!_processor.KeepsHtml) WaitForDelete(htmlFilePath);
				}
			}
		}

		//Pomocnicza procedura, próbująca w sposób "wyrozumiały" usunąć plik
		//Argumenty:
		//	path:				ścieżka do usuwanego pliku
		//	timeoutSeconds:		max. czas, jaki przeznaczamy na tę operację (sekundy). Domyślnie: 5
		//	checkMiliseconds:	interwał ponawiania próby (milisekundy). Domyślnie: 50
		static protected bool WaitForDelete(string path, int timeoutSeconds = 5, int checkMiliseconds = 50)
		{
			DateTime startTime = DateTime.Now;

			while (((DateTime.Now - startTime).TotalSeconds < timeoutSeconds) && File.Exists(path))
			{
				// Check if the file is still being written to (lock check)
				if (TryDeleteFile(path)) return true;

				// Don't burn the CPU - wait a bit before checking again
				Thread.Sleep(checkMiliseconds);
			}

			return false; // Timeout reached
		}

		//Pomocnicza: próbuje usunąć plik
		//Argumenty:
		//	filePath: ścieżka do usuwanego pliku
		//Zwraca true, gdy się udało
		static private bool TryDeleteFile(string filePath)
		{
			try
			{
				File.Delete(filePath);
			}
			catch (IOException)
			{
				return false; // File is still being used by the worker
			}
			return true;
		}
	}
}
