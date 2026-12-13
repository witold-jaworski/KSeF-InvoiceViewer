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
