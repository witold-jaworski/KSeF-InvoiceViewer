// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Diagnostics;
using System.IO;
using System.Threading;

namespace InvoiceViewer.Html2Pdf
{
	//Konwersja HTML -> PDF z wykorzystaniem programu wkhtmltopdf.exe
	internal class WkHtmlToPdf : ExProcessor
	{
		protected System.Diagnostics.Process _process = null; //uruchomiony program
		protected readonly ProcessStartInfo _startInfo = null; //informacja, wykorzystywana do uruchomienia programu

		//Zwraca null, gdy plik nie istnieje
		public static string PathToExecutable 
		{ get 
			{
				var path = Program.FullPath("wkhtmltopdf.exe");
				if(File.Exists(path)) return path;
				else return null;
			} 
		}
		//Konstruktor
		//Argumenty:
		//	settings:	obiekt reprezentujący plik konfiguracyjny
		public WkHtmlToPdf(SerializableSettings settings) 
		{
			ReadTimeouts(settings); //Export/CLI/Timeout: IdleSeconds (domyślnie 5), CheckMiliseconds (domyślnie 100)

			_startInfo = new ProcessStartInfo
			{
				FileName = PathToExecutable, // program musi być w ktaogu InvoiceViewer
				Arguments = settings.WkHtmlToPdfPrintSettings(), //Argumenty - wg konfiguracji
				RedirectStandardInput = true,    // Przekieruj strumienień wejściowy
				/* nigdy nie przekieruj strumieni wyjściowych, bo przy --log-level info program się "zacina" przy co piątym pliku (!) */
				//RedirectStandardOutput = true,   
				//RedirectStandardError = true,
				UseShellExecute = false,         // Wymagane przy przekierowaniu
				CreateNoWindow = true            // uruchom proces w tle
			};
		}

		public override void Process(string htmlFilePath)
		{
			string pdfFilePath = Path.ChangeExtension(htmlFilePath, "pdf");
			string args = $"\"{htmlFilePath}\" \"{pdfFilePath}\"".Replace('\\','/'); //wkhtlpdf w trybie "konwersacyjnym" wymaga ścieżek w konwencji Unix-a

			try
			{
				DeleteOldPdf(pdfFilePath); //aby stary plik nie został uznany za wynik tej konwersji
				if (_process == null) _process = System.Diagnostics.Process.Start(_startInfo); //Albo pierwsze wywołanie, albo po błędzie...
				ToConsole(args);
				_process.StandardInput.WriteLine(args);
				_process.StandardInput.Flush(); //na wszelki wypadek
				if (WaitForFile(pdfFilePath)) 
				{
					ToConsole("Done");
					ReportSuccess(pdfFilePath);
				}
				else if (_process.HasExited)
				{
					ToConsole($"Failure: process exit code = {_process.ExitCode}");
					ReportFailure(pdfFilePath, _process.ExitCode);
				}
				else //program działa (albo został zatrzymany), ale nie dokończył pliku PDF
				{
					ToConsole("Failure: incomplete PDF");
					ReportIncomplete(pdfFilePath);
				}
			}
			catch (Exception ex)
			{
				ReportError(pdfFilePath, ex.Message);
			}

			//Gdy program "padł" - to po nim wyczyść:
			if (_process != null && _process.HasExited)
			{
				_process.Dispose();
				_process = null;
			}
		}

		protected override void OnDispose()
		{
			if (_process != null)
			{
				if (_process.HasExited == false)
				{
					_process.StandardInput.Close();
					_process.WaitForExit();
				}
				_process.Dispose();
				_process = null;
			}
		}

		//Czeka na pojawienie się kompletnego pliku PDF (por. IsCompletePdf()), śledząc jednocześnie obciążenie procesu (by wykryć zawieszenia)
		protected bool WaitForFile(string filePath)
		{
			TimeSpan lastProcessorTime = _process.TotalProcessorTime;
			DateTime lastActivityTime = DateTime.Now;

			while (!IsCompletePdf(filePath)) //Nie wystarczy samo pojawienie się pliku: konwerter może go jeszcze zapisywać
			{
				Thread.Sleep(_checkMiliseconds); // Sample every second

				// Refresh the process object to get latest stats
				_process.Refresh();

				TimeSpan currentProcessorTime = _process.TotalProcessorTime;

				// Check if the CPU counter has moved
				if (currentProcessorTime > lastProcessorTime)
				{
					// It's alive! Reset the idle clock
					lastActivityTime = DateTime.Now;
					lastProcessorTime = currentProcessorTime;
					ToConsole($"Working... CPU Time: {currentProcessorTime.TotalSeconds:F2}s");
				}
				else
				{
					// CPU is at 0%. Check how long this has been happening.
					double idleDuration = (DateTime.Now - lastActivityTime).TotalSeconds;
					if (idleDuration > 0.5* _idleLimitSeconds) Console.WriteLine($"Process idle for {idleDuration:F2}s...");

					if (idleDuration >= _idleLimitSeconds)
					{
						ToConsole("TIMEOUT: Process hung (0% CPU).");
						_process.Kill();
						return false;
					}
				}

				// Safety: If the process crashes/closes externally
				if (_process.HasExited) return IsCompletePdf(filePath);
			}

			return true;
		}

		//Pomocnicza funkcja do debugowania
		protected void ToConsole(string message)
		{
#if DEBUG
			Console.WriteLine(message);
#endif
		}
	}
}
