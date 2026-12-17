// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Diagnostics;
using System.IO;

namespace InvoiceViewer.Html2Pdf
{
	//Zewnętrzny konwerter, uruchamiany osobno dla każdego pliku: <program.exe> [argumenty] <plik.html> <plik.pdf>
	internal class External : ExProcessor
	{
		private readonly string _exePath; //ścieżka do programu wykonalnego
		private readonly string _args; //szablon linii argumentów (miejsca na ścieżki plików: "*html*", "*pdf*")

		//Tworzy procesor
		//Argumenty:
		//	profile:	ustawienia konwertera z konfiguracji (argumenty z kontenera Export/CLI/<nazwa programu>, limity czasu)
		//	cmdArgs:	opcjonalne argumenty z linii poleceń InvoiceViewer (htmlToPdfCmd "program.exe;argumenty"),
		//				umieszczane za argumentami z konfiguracji (aby mogły je nadpisać)
		public External(ConverterProfile profile, string cmdArgs)
		{
			SetTimeouts(profile);
			_exePath = profile.ExePath;

			//Uzupełnij listę argumentów:
			var args = cmdArgs ?? "";
			if (!args.Contains("'*html*'")) args += " '*html*'";
			if (!args.Contains("'*pdf*'")) args += " '*pdf*'";
			args = args.Replace('\'', '"'); //zastępujemy w liście apostrofy cudzysłowami
			_args = (profile.Arguments + " " + args).Trim();
		}

		public override void Process(string htmlFilePath)
		{
			string pdfFilePath = Path.ChangeExtension(htmlFilePath, "pdf");
			string args = _args.Replace("*html*", htmlFilePath).Replace("*pdf*", pdfFilePath);

			var startInfo = new ProcessStartInfo
				{
					FileName = _exePath,
					Arguments = args,
					UseShellExecute = true,
					WindowStyle = ProcessWindowStyle.Hidden
				};

			try
			{
				DeleteOldPdf(pdfFilePath); //aby stary plik nie został uznany za wynik tej konwersji
				using (Process process = System.Diagnostics.Process.Start(startInfo))
				{
					process.WaitForExit();

					if (process.ExitCode != 0)
						ReportFailure(pdfFilePath, process.ExitCode);
					//Kod 0 nie wystarczy: plik PDF musi być kompletny. Gdy nie jest - czekamy na niego co najwyżej <Timeout> sekund
					//(np. gdy wywołany program to skrypt *.cmd, który zakończył się przed właściwym konwerterem)
					else if (WaitForCompletePdf(pdfFilePath, _idleLimitSeconds * 1000, _checkMiliseconds))
						ReportSuccess(pdfFilePath);
					else
						ReportIncomplete(pdfFilePath);
				}
			}
			catch (Exception ex)
			{
				ReportError(pdfFilePath, ex.Message);
			}
		}
	}
}
