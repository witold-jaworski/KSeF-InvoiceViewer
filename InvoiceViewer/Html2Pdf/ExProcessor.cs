// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace InvoiceViewer.Html2Pdf
{
	//Zewnętrzny konwerter plików HTML na PDF
	internal abstract class ExProcessor : IDisposable
	{
		//Tworzy z pliku HTML plik PDF o tej samej nazwie, ale rozszerzeniu *.pdf i w innym folderze 
		public abstract void Process(string htmlFile);

		//true, jeżeli plik HTML jest wynikiem przetwarzania i nie należy go usuwać (por. HtmlOnly)
		public virtual bool KeepsHtml => false;

		public void Dispose()
		{
			OnDispose();
		}
		protected virtual void OnDispose() {}

		protected void ReportSuccess(string pdfFilePath)
		{
			var output = $"Plik PDF został utworzony ('{Path.GetFileName(pdfFilePath)}')";
			Program.BatchLogger?.LogSuccess(Path.GetFileName(pdfFilePath), output);
		}
		protected void ReportFailure(string pdfFilePath, int exitCode)
		{
			Program.BatchLogger?.LogFailure(Path.GetFileName(pdfFilePath), $"Nie udało się stworzyć pliku '{Path.GetFileName(pdfFilePath)}' (program exit code: {exitCode}).");
		}

		protected void ReportError(string pdfFilePath, string message)
		{
			Program.BatchLogger?.LogFailure(Path.GetFileName(pdfFilePath), $"Błąd podczas przetwarzania:\n{message}");
		}

		//Zgłasza przypadek, gdy konwerter nie zgłosił błędu, ale plik PDF nie powstał (lub nie został dokończony)
		protected void ReportIncomplete(string pdfFilePath)
		{
			Program.BatchLogger?.LogFailure(Path.GetFileName(pdfFilePath), $"Plik '{Path.GetFileName(pdfFilePath)}' nie powstał lub jest niekompletny.");
		}

		//Limity czasu oczekiwania na wynik konwertera (z konfiguracji: Export/CLI/Timeout)
		protected int _idleLimitSeconds = 5;	//Limit bezczynności (po tym czasie uznajemy, że konwerter się zawiesił, lub że plik PDF już nie powstanie)
		protected int _checkMiliseconds = 100;	//interwał sprawdzania rezultatów działania (pliku *.pdf)

		//Wczytuje limity czasu oczekiwania z konfiguracji programu
		protected void ReadTimeouts(SerializableSettings settings)
		{
			_idleLimitSeconds = Convert.ToInt32(settings.ValueOf(".", "Export/CLI/Timeout/IdleSeconds", _idleLimitSeconds.ToString()));
			_checkMiliseconds = Convert.ToInt32(settings.ValueOf(".", "Export/CLI/Timeout/CheckMiliseconds", _checkMiliseconds.ToString()));
		}

		//Usuwa ewentualny plik PDF z poprzedniego przebiegu, aby nie został uznany za wynik bieżącej konwersji
		//(gdy pliku nie da się usunąć - zgłasza wyjątek)
		protected static void DeleteOldPdf(string pdfFilePath)
		{
			if (File.Exists(pdfFilePath)) File.Delete(pdfFilePath);
		}

		//Sprawdza, czy wskazany plik PDF jest kompletny:
		//	- konwerter już go zamknął (można go otworzyć na wyłączność),
		//	- zaczyna się od nagłówka "%PDF-",
		//	- w ostatnim 1 KB zawiera znacznik końca pliku "%%EOF" (zapisywany jako ostatni).
		//Koszt: otwarcie pliku i odczyt ok. 1 KB
		internal static bool IsCompletePdf(string pdfFilePath)
		{
			try
			{
				using (var stream = new FileStream(pdfFilePath, FileMode.Open, FileAccess.Read, FileShare.None))
				{
					const int tailSize = 1024;
					if (stream.Length < 16) return false;

					var buffer = new byte[tailSize];
					stream.Read(buffer, 0, 5);
					if (Encoding.ASCII.GetString(buffer, 0, 5) != "%PDF-") return false;

					int count = (int)Math.Min(tailSize, stream.Length);
					stream.Seek(-count, SeekOrigin.End);
					count = stream.Read(buffer, 0, count);
					return Encoding.ASCII.GetString(buffer, 0, count).Contains("%%EOF");
				}
			}
			catch (Exception) //plik nie istnieje, albo jest jeszcze otwarty przez konwerter
			{
				return false;
			}
		}

		//Czeka (co najwyżej timeoutMiliseconds), aż wskazany plik PDF będzie kompletny (por. IsCompletePdf())
		//W typowym przypadku (plik już jest gotowy) zwraca true natychmiast, po pierwszym sprawdzeniu
		internal static bool WaitForCompletePdf(string pdfFilePath, int timeoutMiliseconds, int checkMiliseconds)
		{
			var watch = Stopwatch.StartNew();
			while (!IsCompletePdf(pdfFilePath))
			{
				if (watch.ElapsedMilliseconds >= timeoutMiliseconds) return false;
				System.Threading.Thread.Sleep(checkMiliseconds);
			}
			return true;
		}
	}
}
