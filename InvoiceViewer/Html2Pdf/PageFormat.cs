// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Collections.Generic;
using System.Globalization;
using System.Xml;

namespace InvoiceViewer.Html2Pdf
{
	//Rozmiar strony PDF z sekcji <Export> konfiguracji, wspólny dla wszystkich konwerterów:
	//	- <PageWidth> i <PageHeight> (oba większe od zera, w calach): format niestandardowy,
	//	- w przeciwnym razie <PageSize>: nazwa formatu (np. A4, Letter; wielkość liter bez znaczenia), domyślnie A4.
	//WebView2 nie ma ustawienia rozmiaru strony nazwą formatu (tylko PageWidth i PageHeight), więc ta klasa "tłumaczy" nazwę na wymiary.
	//Konwertery zewnętrzne dostają nazwę formatu (pole {PageSize}) albo wymiary (pola {PageWidth}, {PageHeight}) - zawsze tylko jedno z nich.
	internal class PageFormat
	{
		public const string DefaultName = "A4";

		//Nazwa formatu (null dla formatu niestandardowego)
		public string Name { get; private set; }
		//Wymiary strony w orientacji pionowej, w calach (null: nieznana nazwa formatu)
		public double? Width { get; private set; }
		public double? Height { get; private set; }
		//true: format niestandardowy (wymiary z <PageWidth> i <PageHeight>)
		public bool IsCustom => Name == null;

		//Znane formaty: wymiary w milimetrach (ISO 216) lub w calach (formaty amerykańskie).
		//Tylko te, które wkhtmltopdf i Html2Pdf (CSS) rozumieją tak samo (bez np. Executive i Ledger).
		private static readonly Dictionary<string, double[]> Known = CreateTable();

		private static Dictionary<string, double[]> CreateTable()
		{
			const double mm = 1 / 25.4;
			var table = new Dictionary<string, double[]>(StringComparer.OrdinalIgnoreCase);
			int[,] a = { { 841, 1189 }, { 594, 841 }, { 420, 594 }, { 297, 420 }, { 210, 297 }, { 148, 210 },
						 { 105, 148 }, { 74, 105 }, { 52, 74 }, { 37, 52 }, { 26, 37 } };
			int[,] b = { { 1000, 1414 }, { 707, 1000 }, { 500, 707 }, { 353, 500 }, { 250, 353 }, { 176, 250 },
						 { 125, 176 }, { 88, 125 }, { 62, 88 }, { 44, 62 }, { 31, 44 } };
			for (int i = 0; i <= 10; i++)
			{
				table["A" + i] = new[] { a[i, 0] * mm, a[i, 1] * mm };
				table["B" + i] = new[] { b[i, 0] * mm, b[i, 1] * mm };
			}
			table["Letter"] = new[] { 8.5, 11.0 };
			table["Legal"] = new[] { 8.5, 14.0 };
			table["Tabloid"] = new[] { 11.0, 17.0 };
			return table;
		}

		//Odczytuje rozmiar strony z sekcji <Export> (export == null: wartości domyślne)
		public static PageFormat FromExport(XmlElement export)
		{
			double? width = ParseInches(export?.SelectSingleNode("PageWidth")?.InnerText);
			double? height = ParseInches(export?.SelectSingleNode("PageHeight")?.InnerText);
			if (width > 0 && height > 0) return new PageFormat { Width = width, Height = height };

			string name = export?.SelectSingleNode("PageSize")?.InnerText.Trim();
			if (string.IsNullOrEmpty(name)) name = DefaultName;
			var format = new PageFormat { Name = name };
			if (Known.TryGetValue(name, out double[] size))
			{
				format.Width = size[0];
				format.Height = size[1];
			}
			return format;
		}

		private static double? ParseInches(string text)
		{
			if (string.IsNullOrWhiteSpace(text)) return null;
			if (double.TryParse(text.Trim().Replace(',', '.'), NumberStyles.Float, CultureInfo.InvariantCulture, out double value)) return value;
			return null;
		}
	}
}