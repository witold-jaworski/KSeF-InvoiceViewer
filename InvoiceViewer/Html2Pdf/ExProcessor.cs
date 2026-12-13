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
	}
}
