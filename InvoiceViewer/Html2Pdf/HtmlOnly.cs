// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System.IO;

namespace InvoiceViewer.Html2Pdf
{
	//"Procesor" dla argumentu toHtml: wynikiem jest sam plik HTML (ten sam, z którego toPDF utworzyłby plik PDF).
	//Plik już istnieje (utworzyła go pętla w Converter.ToPdf()), więc pozostaje tylko zgłosić sukces.
	internal class HtmlOnly : ExProcessor
	{
		public override bool KeepsHtml => true;

		public override void Process(string htmlFile)
		{
			if (File.Exists(htmlFile))
				Program.BatchLogger?.LogSuccess(Path.GetFileName(htmlFile), $"Plik HTML został utworzony ('{Path.GetFileName(htmlFile)}')");
			else
				Program.BatchLogger?.LogFailure(Path.GetFileName(htmlFile), $"Plik '{Path.GetFileName(htmlFile)}' nie powstał.");
		}
	}
}
