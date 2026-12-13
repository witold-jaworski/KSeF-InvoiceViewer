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
using static InvoiceViewer.Program;

namespace InvoiceViewer.Html2Pdf
{
	internal class External : ExProcessor
	{
		private readonly string _exePath; //ścieżka do programu wykonalnego
		private readonly string _args; //szablon linii argumentów (elementy zmienne w "[* ... *]"
		//Tworzy procesor na podstawie argumentu z linii poleceń InvoiceViewer
		//Argumenty:
		//	htmlToPdfCmd: "ścieżka do programu[;opcjonalne, stałe argumenty]"
		public External(string htmlToPdfCmd) 
		{
			//Przygotowanie parametrów wywołania programu:
			var cmds = htmlToPdfCmd.Split(';');
			_exePath = cmds[0];
			var args = cmds.Length > 1 ? cmds[1] : "";
			//Uzupełnij listę argumentów:
			if (!args.Contains("'*html*'")) args += " '*html*'";
			if (!args.Contains("'*pdf*'")) args += " '*pdf*'";
			_args = args.Replace('\'', '"'); //zastępujemy w liście apostrofy cudzysłowami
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
				using (Process process = System.Diagnostics.Process.Start(startInfo))
				{
					process.WaitForExit();

					if (process.ExitCode == 0)
						ReportSuccess(pdfFilePath);
					else
						ReportFailure(pdfFilePath, process.ExitCode);
				}
			}
			catch (Exception ex)
			{
				ReportError(pdfFilePath, ex.Message);
			}
		}
	}
}
