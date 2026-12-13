// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace InvoiceViewer.Html2Pdf
{
	//Klasa, która ma służyć wyłącznie do sygnalizowania błędów - w każdym pliku wpisuje to samo:
	internal class None : ExProcessor
	{
		public override void Process(string htmlFile)
		{
			string pdfFilePath = Path.ChangeExtension(htmlFile, "pdf");
			ReportError(pdfFilePath, "*BRAK programu wkhtmltopdf.exe");
		}
	}
}
