// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using Microsoft.Office.Interop.Outlook;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Data;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net.Configuration;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Windows.Forms.VisualStyles;
using static System.Windows.Forms.VisualStyles.VisualStyleElement;

namespace InvoiceViewer
{
	public partial class MainForm : Form
	{
		public const int DefaultInvoiceListWidth = 100; //Domyślna szerokość listy faktur (px)
		private const int ScrollBarWidth = 18; //szerokość paska przewijania (px)
		//private const int ListIconAreaWidth = 24; //rozmiar obszaru na ikony, występujący na liście faktur
		private const int MenuTitleCharsNumber = 32; //Max. liczba znaków na tytuł menu kontekstowego
		private const string FlipLeftText = "3"; //W Webdings to trójkąt w lewo
		private const string FlipRightText = "4"; //W Webdings to trójkąt w prawo
		private readonly SerializableSettings settings;
		private readonly bool editEnabled = false;
		private readonly bool browserAccKeys = false;
		private readonly bool browserContextMenus = false;
		private readonly bool batchToPDF = false; //wsadowy wydruk plików do PDF

		private string pendingCmd = null; //aktualne polecenie - flaga ustawiana i wyłączana przez kolejne wywołania metody ProceeedExport()
		private string processedPdf = null; //ścieżka do pliku eksportowanego jako PDF. Najpierw ma rozszerzenie *.html, potem *.pdf (to proces dwuetapowy)

		public MainForm(Collection <ListViewItem> invoices, SerializableSettings serializable, VisualSettings options)
		{
			//Pod żadnym pozorem nie ustawiaj w Designerze pól Source przeglądarek - to uruchamia ich przedwczesną inicjalizację!
			InitializeComponent();

			//Zmiana innych ustawień przeglądarek (asynchroniczna!) - zawsze wołać jako pierwsze po InitializeComponent()
			InitializeAsync(webViewPDF);     
			InitializeAsync(webViewHTML);


			settings = serializable;
			editEnabled = options.editEnabled && Invoice.isSchemaLoaded;
			browserAccKeys = options.browserUI;
			browserContextMenus = options.browserUI;
			batchToPDF = options.printToPDF;

			if (settings.ListWidth > 0) //czy mamy zmienić domyślną szerokość listy faktur? (To ustawienie jest "read-only" z pliku konfiguracji)
			{
				this.Header.Width = settings.ListWidth;	//Szerokość kolumny listy (nazwa "Header" została automatycznie nadana przez Designer)
				listInvoices.Width = Header.Width + ScrollBarWidth;
			}

			//przystosowanie etykiet okna do aktualnego języka (jak to dobrze mieć prosty interfejs!):
			buttonNext.Text = Program.Label("Label.buttonNext");
			buttonPrev.Text = Program.Label("Label.buttonPrev");
			buttonEdit.Text = Program.Label("Label.buttonEdit");
			buttonSave.Text = Program.Label("Label.buttonSave");
			buttonCheck.Text = Program.Label("Label.buttonCheck");
			buttonCancel.Text = Program.Label("Label.buttonCancel");
			labelLayout.Text = Program.Label("Label.Layout");

			this.Text = Program.Label("Label.MainForm");
			listInvoices.Columns[0].Text = Program.Label("Label.listHeader");
			//Nazwy poleceń w menu kontekstowym 
			cmdToInvld.Text = Program.Label("Label.cmdToInvld");
			cmdToError.Text = Program.Label("Label.cmdToError");
			cmdDelete.Text = Program.Label("Label.cmdDelete");

			//Wypełnienie listy układów:
			comboLayout.Items.AddRange(Program.LayoutNames());
			comboLayout.SelectedIndex = Program.CurrentLayout;

			//Wypełnij listę:
			listInvoices.Items.Clear();
			foreach (ListViewItem item in invoices) 
			{
				listInvoices.Items.Add(item);
			}

			//Na początku trzeba zaznaczyć pierwszy element listy
			if (listInvoices.Items.Count > 0 ) SelectItem(0);

			//sprawa widoczności:
			panelBottom.Visible = options.buttonsVisible;
			listInvoices.Visible = options.listVisible;
			buttonEdit.Visible = editEnabled && Program.isCurrentLayoutEditable;
			buttonCancel.Visible = false;
			buttonSave.Visible = false;
			buttonCheck.Visible = false;

			if (!settings.IsEmpty) //Nadaj zawartości okna odczytane ustawienia
			{
				var bounds = new Rectangle(settings.Location, settings.Size);
				if (IsVisibleOnScreen(bounds)) //Odtwarzaj geometrię okna tylko wtedy, gdy będzie widoczne (np. po odłączeniu monitora może nie być)
				{
					this.StartPosition = FormStartPosition.Manual; //Bez tego Windows ignoruje Location i ustawia okno w domyślnym miejscu
					this.Size = settings.Size;
					this.Location = settings.Location;
				}

				splitContainer1.SplitterDistance = settings.SplitterPos;
				webViewHTML.ZoomFactor = settings.ZoomHTML;
				webViewPDF.ZoomFactor = settings.ZoomPDF;
			}

			splitContainer1.Panel2Collapsed = settings.noHTML;
			btnFlipHTML.Visible = settings.reversibleHTML;
			btnFlipHTML.Text = settings.noHTML ? FlipLeftText : FlipRightText;
			splitContainer1.Panel1Collapsed = settings.noPDF | batchToPDF;
			btnFlipPDF.Visible = settings.reversiblePDF && !batchToPDF;
			btnFlipPDF.Text = settings.noPDF ? FlipRightText : FlipLeftText;

			//Widoczność przycisków z paska narzędzi:
			SetVisibility(btnPrintHtml, true);
			SetVisibility(btnSaveHtml, false);
			SetVisibility(btnCopyHtml, false);
			SetVisibility(btnSendHtml, false);

			//Jak lista jest niewidoczna - trzeba ręcznie załadować panele fakturą:
			if (!listInvoices.Visible && invoices.Count == 1) ShowInPanes(invoices[0]);

			//inne drobiazgi
			var label = new ToolStripLabel("?"); //Dodaj nagłówek do menu kontekstowego
			label.RightToLeft = RightToLeft.No;
			ctxMenuInvoice.Items.Insert(0, label);
			
			//Ustal widoczność polecenia "Usuń" w tym menu:
			cmdDelete.Visible = settings.allowDeleteCmd;

			//Przepisz z pliku językowego podpowiedzi do kontrolek
			ApplyTooltips(this);

			if (batchToPDF)
			{
				this.WindowState = FormWindowState.Minimized;
				this.ShowInTaskbar = false;
			}
		}

		//Pomocnicza: sprawdza, czy okno o podanej geometrii będzie widoczne na którymś z monitorów
		//Argumenty:
		//	bounds:	położenie i rozmiar okna (np. odczytane z ustawień użytkownika)
		//Zwraca true, gdy okno ma sensowny rozmiar, a jego pasek tytułu (górne 30 px) jest choć częściowo na ekranie
		private static bool IsVisibleOnScreen(Rectangle bounds)
		{
			const int MinWidth = 200, MinHeight = 150, TitleBarHeight = 30, MinVisible = 50;
			if (bounds.Width < MinWidth || bounds.Height < MinHeight) return false; //np. rozmiar zapisany dla okna zminimalizowanego

			var titleBar = new Rectangle(bounds.X, bounds.Y, bounds.Width, TitleBarHeight);
			foreach (var screen in Screen.AllScreens)
			{
				var visible = Rectangle.Intersect(screen.WorkingArea, titleBar);
				if (visible.Width >= MinVisible && visible.Height > 0) return true;
			}
			return false;
		}



		//Pomocnicza: ustala widoczność przycisku z paska narzędzi
		//Argumenty:
		//	ctrl:		przycisk, dla którego ustalamy widoczność
		//	byDefault:	domyślna widoczność (gdy w nie jest określona w pliku konfiguracji)
		private void SetVisibility(Control ctrl, bool byDefault = true)
		{
			ctrl.Visible = (settings.ValueOf(".", "UI/" + ToCmd(ctrl.Name), byDefault ? "1" : "0") == "1");
		}

		//Pomocnicza: dla każdej kontrolki formularza próbuje znaleźć tooltip w pliku językowym.
		//Jak znajdzie - to go przypisze
		private void ApplyTooltips(Control parent)
		{
			foreach(Control ctl in parent.Controls)
			{
				if (ctl.Controls.Count > 0) //Jeżeli to kontener:
				{
					ApplyTooltips(ctl); //Przejdź do jego kontrolek
				}
				else //a jak "liść" tego drzewa - to spróbuj znaleźć jego tooltip.
				{
					try
					{
						toolTips.SetToolTip(ctl, Program.Label("CtrlTooltip." + ctl.Name));
					}
					catch
					{
						Debug.Assert(false, "Problem z tooltip dla kontrolki o nazwie '" + ctl.Name + "' (" + ctl.ToString() + ")");
					}
				}
			}
		}

		//Tworzy panel WebView2 i wskazuje, że ma stworzyć foldery robocze w lokalnym profilu użytkownika, potem nadaje inne ustawienia.
		async private void InitializeAsync(WebView2 webView)
		{
			//Przypiszmy ją do przeglądarki:
			var props = new CoreWebView2CreationProperties(); 
			props.UserDataFolder = Program.UserDataPath(local: true);
			webView.CreationProperties = props;
			await webView.EnsureCoreWebView2Async(null);
			webView.CoreWebView2.Settings.AreBrowserAcceleratorKeysEnabled = browserAccKeys;
			webView.CoreWebView2.Settings.AreDefaultContextMenusEnabled = browserContextMenus;
			webView.CoreWebView2.WebMessageReceived += this.OnMessageReceived;
		}

		//Pomocnicza funkcja - zwraca tzw. "nazwę polecenia", która jest używana w polu pendingCmd
		private string ToCmd(string controlName)
		{
			return controlName.Replace("Html", ""); 
		}

		//Pomocnicza funkcja, zaznaczająca na liście listinvoices nową pozycję
		//Argumenty:
		//	index: numer zaznaczonej pozycji (od 0 do *.Items.Count - 1)
		private void SelectItem(Int32 index)
		{
			ListViewItem item = listInvoices.Items[index];
			item.Focused = true;
			item.Selected = true;
			item.EnsureVisible();	
		}

		//Przesuwa zaznaczenie na liście o 1 pozycję w górę
		private void buttonPrev_Click(object sender, EventArgs e)
		{
			if (listInvoices.SelectedIndices.Count > 0)
			{
				SelectItem(listInvoices.SelectedIndices[0] - 1);
			}
		}

		//Przesuwa zaznaczenie na liście o 1 pozycję w dół
		private void buttonNext_Click(object sender, EventArgs e)
		{
			if (listInvoices.SelectedIndices.Count > 0)
			{
				SelectItem(listInvoices.SelectedIndices[0] + 1);
			}
		}

		//Pomocnicza: pokazuje w paneli HTML tymczasową zawartość, przekazaną jako string (nie związaną z plikiem)
		private void ShowHTMLString(string html)
		{
			settings.ZoomHTML = webViewHTML.ZoomFactor; //Aby wyświetlić w tym samym powiększeniu
			webViewHTML.NavigateToString(html);
		}

		//Pomocnicza: wyświetlenie nowego dokumentu z zachowaniem powiększenia z poprzedniego:
		//Argumenty:
		//	pane:	panel, który ma wyświetlić dokuemnt
		//	doc:	wyświetlany dokument (url)
		private void ShowInPane(WebView2 pane, Uri doc)
		{
			var zoom = pane.ZoomFactor;
			pane.Source = doc;
			pane.ZoomFactor = zoom;
		}

		//Pomocnicza: uaktualnia górną panel w zależności od stanu komunikatu faktury
		//Argumenty:
		//	inv:	wyświetlana faktura
		private void UpdateTopPanel(Invoice inv)
		{
			//Kwestia komunikatu:
			string msg = inv.ErrorMessage;
			if (msg == String.Empty)
			{ //Dla normalnych faktur - ukryj
				textMessage.Text = "";
				btnShow.Visible = false;
				btnHide.Visible = false;
				textMessage.Visible = false;
			}
			else
			{ //dla pozostałych - pokaż błąd
				textMessage.Text = msg;
				btnShow_Click(this, null);
			}
		}
		//Pomocnicza: wyświetlenie dokumentów
		//Argumenty:
		//	inv:	faktura, która należy wyświetlić
		private void ShowInPanes(ListViewItem invoice)
		{
			Invoice inv = (Invoice) invoice;

			//Wypełnij przeglądarki:
			if (!splitContainer1.Panel1Collapsed) ShowInPane(webViewPDF, inv.UrlPDF());
			if (!splitContainer1.Panel2Collapsed)
			{
				ShowInPane(webViewHTML, inv.UrlHTML());
				UpdateTopPanel(inv);
			}
		}

		//Zwraca aktualną (wyświetlaną) fakturę
		private Invoice CurrentInvoice()
		{
			if (listInvoices.Items.Count == 0) return null;
			int curIndex = listInvoices.SelectedIndices.Count > 0 ? listInvoices.SelectedIndices[0] : 0;
			ListViewItem cur = listInvoices.Items[curIndex];
			return (Invoice) cur;	
		}

		private void listInvoices_SelectedIndexChanged(object sender, EventArgs e)
		{
			System.Windows.Forms.ListView.SelectedIndexCollection selected = listInvoices.SelectedIndices;
			Int32 index = selected.Count == 0 ? -1 : selected[0];

			//Ustalenie stanu przycisków
			buttonPrev.Enabled = (index > 0);
			buttonNext.Enabled = (index >= 0 && index < listInvoices.Items.Count-1);

			//W trybie wsadowym pomiń chwilowy stan "nic nie zaznaczono" przy przejściu do kolejnej pozycji
			//(CurrentInvoice() zwróciłaby wtedy pierwszą fakturę i niepotrzebnie odtworzyła jej plik HTML)
			if (batchToPDF && index < 0) return;

			var inv = CurrentInvoice();
			if (inv != null)
			{
				buttonEdit.Enabled = (inv.ImageIndex < 2); //Nie edytujemy pozycji oznaczonych jako "błędne"

				try
				{
					ShowInPanes(inv); //Może zgłosić wyjątek, np. przy błędzie transformacji XSLT
				}
				catch (System.Exception ex)
				{
					if (batchToPDF)
						BatchFailure(inv, ex.Message); //Zgłoś błąd i przejdź do następnej faktury
					else
						MessageBox.Show(ex.Message, Program.Label("Exception.RuntimeError.Caption"), MessageBoxButtons.OK, MessageBoxIcon.Error);
				}
			}
		}

		//Zapisujemy ustawienia programu do pliku konfiguracyjnego:
		private void MainForm_FormClosing(object sender, FormClosingEventArgs e)
		{
			if (batchToPDF) return; //W trybie wsadowym okno jest ukryte (zminimalizowane) - jego geometria nie jest ustawieniem użytkownika

			//Gdy okno jest zminimalizowane lub zmaksymalizowane, zapisz jego "normalną" geometrię
			//(zminimalizowane okno ma położenie -32000, -32000)
			Rectangle bounds = (this.WindowState == FormWindowState.Normal) ? this.Bounds : this.RestoreBounds;
			settings.Save(bounds, splitContainer1.SplitterDistance, webViewPDF.ZoomFactor, webViewHTML.ZoomFactor);
		}

		//Obsługa komunikatów otrzymanych od strony załadowanej do przeglądarki
		/*JScript na stronie powinien posłużyć się wydarzeniem 'input', z przypisana metodą:
					function onChange(e)
					{
						str = 'id:' + e.target.id + ':' + e.target.innerHTML;
						window.chrome.webview.postMessage(str);
					}
		*/
		private void OnMessageReceived(object sender, CoreWebView2WebMessageReceivedEventArgs args)
		{
			string str = args.TryGetWebMessageAsString();
			if(str == null) return;
			//str ma postać: id:<identyfikator>:<wartość>. Wydzielmy z niego interesujące nas pola:
			string[] fields = str.Split(new char[]{ ':'},3);
			//Ignoruj komunikaty w innym formacie (identyfikator pola to zawsze liczba - por. Invoice.AddTagId())
			if (fields.Length < 3 || fields[0] != "id" || !int.TryParse(fields[1], out _)) return;

			Invoice inv = CurrentInvoice();
			if (inv == null) return;

			inv.SetField(fields[1], fields[2]); //Uaktualnij to pole w źródle xml.
		}

		//obsługa wydruku podglądu faktury w HTML
		private void btnPrintHtml_Click(object sender, EventArgs e)
		{
			webViewHTML.CoreWebView2.ShowPrintUI();
		}

		private void btnHide_Click(object sender, EventArgs e)
		{
			textMessage.Visible = false;	
			btnHide.Visible = false;
			btnShow.Visible = true;
		}

		private void btnShow_Click(object sender, EventArgs e)
		{
			textMessage.Visible = true;
			btnHide.Visible = true;
			btnShow.Visible = false;
		}

		//Konwersja ("wydruk") HTML na PDF
		//Argumenty:
		//	path:	ścieżka do docelowego pliku *.pdf (taka sama jak źródłowy *.html, różni się tylko rozszerzeniem)
		private async void PrintToPdfAsync(string path)
		{ 
			CoreWebView2PrintSettings prn = webViewHTML.CoreWebView2.Environment.CreatePrintSettings();

			bool isSuccessful = false;
			string error = null;
			try
			{
				settings.PdfApplyPrintSettings(prn); //może zgłosić wyjątek (np. nieznana nazwa formatu strony w <PageSize>)
				isSuccessful = await webViewHTML.CoreWebView2.PrintToPdfAsync(path, prn); //false: nie udało się utworzyć pliku
				//Dodatkowa kontrola, wspólna dla wszystkich konwerterów: czy plik PDF jest kompletny (zwykle - od razu)
				if (isSuccessful && !Html2Pdf.ExProcessor.WaitForCompletePdf(path, timeoutMiliseconds: 2000, checkMiliseconds: 50))
				{
					isSuccessful = false;
					error = "Plik PDF nie powstał lub jest niekompletny.";
				}
			}
			catch (System.Exception ex) //Wyjątek w metodzie "async void" zamknąłby cały program
			{
				error = ex.Message;
			}

			//OK, mamy PDF-a (albo błąd). Co dalej?
			if (this.batchToPDF)
			{
				//Ewentualnie wyślij o tym wiadomość do programu wywołującego (piszę tylko po polsku, bo to wyłącznie dla logów...)
				if (isSuccessful)
					Program.BatchLogger?.LogSuccess(Path.GetFileName(path), $"Plik PDF został utworzony ('{path}')");
				else
					Program.BatchLogger?.LogFailure(Path.GetFileName(path), $"Nie udało się utworzyć pliku PDF ('{path}')" + (error != null ? $":\n{error}" : ""));

				//Posprzątaj po sobie:
				DeleteFileQuietly(Path.ChangeExtension(path, "html")); //plik źródłowy

				BatchNextOrClose();
			}
			else
			if (!isSuccessful && pendingCmd != null) //Eksport (przyciski Zapisz/Kopiuj/Wyślij) się nie udał
			{
				pendingCmd = null;
				processedPdf = null;
				MessageBox.Show(Program.Label("Message.PdfFailed") + (error != null ? "\r\n" + error : ""),
								Program.Label("Exception.RuntimeError.Caption"), MessageBoxButtons.OK, MessageBoxIcon.Error);
				var inv = CurrentInvoice(); //Przywróć podgląd oryginalnej faktury
				if (inv != null) webViewHTML.CoreWebView2.Navigate(inv.UrlHTML().AbsoluteUri);
			}
			else
			if (pendingCmd != null && processedPdf != null)
			{ //Przywróć podgląd oryginalnej faktury
				var inv = CurrentInvoice();
				if (inv == null) return;
				processedPdf = path; //W tym momencie processedPDF otrzymuje rozszerzenie "*.pdf"
				webViewHTML.CoreWebView2.Navigate(inv.UrlHTML().AbsoluteUri);
			}
		}

		//Tryb wsadowy (toPDF przez WebView2): przechodzi do następnej faktury na liście, a po ostatniej zamyka okno (i program).
		//Wywołanie jest odkładane (BeginInvoke), aby nie zmieniać zaznaczenia listy wewnątrz obsługi innego zdarzenia.
		private void BatchNextOrClose()
		{
			BeginInvoke((System.Action)(() =>
			{
				int index = listInvoices.SelectedIndices.Count > 0 ? listInvoices.SelectedIndices[0] : -1;
				if (index >= 0 && index + 1 < listInvoices.Items.Count)
				{    //Jak jeszcze mamy coś na liście - przejdź do kolejnej faktury
					SelectItem(index + 1);
				}
				else //Jak już dotarliśmy do końca (albo lista jest pusta) - zamknij okno.
				{
					//Na wszelki wypadek usuń ewentualny plik HTML pierwszej faktury
					//(dawniej program odtwarzał go przy przejściu do drugiej pozycji - por. listInvoices_SelectedIndexChanged())
					if (listInvoices.Items.Count > 0) DeleteFileQuietly(((Invoice)listInvoices.Items[0]).PathToHTMLPreview());

					//A potem zamykamy to okno (i cały program)
					this.Close();
				}
			}));
		}

		//Tryb wsadowy: zgłasza błąd przetwarzania bieżącej faktury i przechodzi do następnej
		//Argumenty:
		//	inv:		faktura, której dotyczy błąd (może być null)
		//	message:	opis błędu (do pliku *.fail)
		private void BatchFailure(Invoice inv, string message)
		{
			if (inv != null)
			{
				Program.BatchLogger?.LogFailure(inv.Text + ".pdf", $"Nie udało się utworzyć pliku PDF:\n{message}");
				DeleteFileQuietly(inv.PathToHTMLPreview());
			}
			BatchNextOrClose();
		}

		//Pomocnicza: usuwa plik, ignorując błędy (np. gdy jest jeszcze zajęty)
		private static void DeleteFileQuietly(string path)
		{
			try { if (File.Exists(path)) File.Delete(path); }
			catch (System.Exception) { }
		}

		private void webViewHTML_NavigationCompleted(object sender, CoreWebView2NavigationCompletedEventArgs e)
		{
			if (!e.IsSuccess)
			{
				if (this.batchToPDF) BatchFailure(CurrentInvoice(), $"Błąd wczytywania HTML do przeglądarki (WebErrorStatus: {e.WebErrorStatus})");
				return;
			}
			string fileToPrint = null;

			if (this.batchToPDF)
			{
				var inv = CurrentInvoice();
				if (inv == null) return;
				fileToPrint = inv.PathToHTMLPreview(); //Plik już istnieje (został przed chwilą wyświetlony)
			}
			else	if (pendingCmd != null && this.processedPdf != null)
			{
				if (processedPdf.EndsWith("html")) //Teraz mamy "wydrukować" do PDF
				{
					fileToPrint = processedPdf;
				}
				else 
				if (processedPdf.EndsWith("pdf")) //Już "wydrukowaliśmy" do PDF
				{
					ProceedExport(path: processedPdf); //Dokończ tę operację
					return;
				}
		
			}

			if (fileToPrint != null)
			{
				fileToPrint = Path.ChangeExtension(fileToPrint,"pdf");
				PrintToPdfAsync(fileToPrint);
				return;
			}
		}

		private void listInvoices_MouseClick(object sender, MouseEventArgs e)
		{
			if(e.Button == MouseButtons.Right)
			{
				var focusedItem = listInvoices.FocusedItem as Invoice;
				if (focusedItem != null && focusedItem.Bounds.Contains(e.Location)) 
				{
					var menu = ctxMenuInvoice;
					string title = focusedItem.Text + ":" + new string(' ', MenuTitleCharsNumber);
					menu.Items[0].Text = title.Substring(0, MenuTitleCharsNumber);
					switch (focusedItem.ImageIndex)
					{
						case 0: //Normalny - wszystkie polecenia dostępne
							cmdToInvld.Visible = true;
							cmdToError.Visible = true;
							break;
						case 1: //Invld
							cmdToInvld.Visible = false;
							cmdToError.Visible = true;
							break;
						case 2: //Err
							cmdToInvld.Visible = true;
							cmdToError.Visible = false;
							break;
					}

					menu.Show(Cursor.Position);
				}
			}
		}
		//Polecenia z menu kontekstowego listy faktur
		private void cmdDelete_Click(object sender, EventArgs e)
		{
			var focusedItem = listInvoices.FocusedItem as Invoice;
			if (focusedItem == null) return;
			
			var args = new Program.Args() { {"%filename%", focusedItem.Text} };
			var buttons = MessageBoxButtons.YesNo;
			var icon = MessageBoxIcon.Question;
			if(DialogResult.Yes == MessageBox.Show(Program.Label("Message.BeforeDelete.Text", args),Program.Label("Message.BeforeDelete.Caption", args), buttons,icon) ) 
			{
				int index = -1;
				if (focusedItem.Index < (listInvoices.Items.Count - 1)) 
					index = focusedItem.Index + 1;
				else if (focusedItem.Index > 0)
					index = focusedItem.Index - 1;
					 	
				if (index >= 0) SelectItem(index);

				focusedItem.RemoveFile();
				focusedItem.Remove();

				listInvoices.Refresh();	//Aby nie została na liście "luka" po usuniętym elemencie.
			}
			
		}

		private void cmdToInvld_Click(object sender, EventArgs e)
		{
			var focusedItem = listInvoices.FocusedItem as Invoice;
			if (focusedItem == null) return;
			
			focusedItem.ToInvld();
			buttonEdit.Enabled = true;
			listInvoices.Refresh();   //Aby odświeżyć listę
			
		}

		private void cmdToError_Click(object sender, EventArgs e)
		{
			var focusedItem = listInvoices.FocusedItem as Invoice;
			if (focusedItem == null) return;
			buttonEdit.Enabled = false;
			focusedItem.ToError();
			listInvoices.Refresh();   //Aby odświeżyć listę
		}

		private void buttonEdit_Click(object sender, EventArgs e)
		{
			Invoice inv = CurrentInvoice();
			if (inv == null) return;
			
			inv.Edit(); 
			buttonNext.Enabled = false;
			buttonPrev.Enabled = false;
			buttonEdit.Visible = false;
			buttonSave.Visible = true;
			buttonCheck.Visible = true;
			buttonCancel.Visible = true;
			listInvoices.Visible = false;
			labelLayout.Visible = false;
			comboLayout.Visible = false;
			ShowHTMLString(inv.AsHTML()); //Wyświetlamy fakturę jako tymczasowy string (nie mogłem nadpisać pliku html, bo był "zajęty" przez tę przeglądarkę)
			
		}

		private void buttonSave_Click(object sender, EventArgs e)
		{
			Invoice inv = CurrentInvoice();
			if (inv == null) return;

			if (inv.Verify())
			{
				inv.ToNormal();
			}
			else //wystąpił błąd
			{
				var args = new Program.Args() { { "%filename%", inv.Text } };
				var buttons = MessageBoxButtons.OKCancel;
				var icon = MessageBoxIcon.Question;
				if (DialogResult.OK == MessageBox.Show(Program.Label("Message.BeforeSave.Text", args), Program.Label("Message.BeforeSave.Caption"), buttons, icon))
				{
					inv.ToInvld();
				}
				else //zakończenie jak po naciśnięciu przycisku [Sprawdź]
				{
					UpdateTopPanel(inv);
					inv.Edit(); //nanieś ponownie identyfikatory (atrybuty "tag")
					ShowHTMLString(inv.AsHTML()); //Wyświetlamy fakturę jako tymczasowy string (nie mogłem nadpisać pliku html, bo był "zajęty" przez tę przeglądarkę)
					return;
				}
			}
			//Obsługa wyjścia (niezależnie od wyniku weryfikacji plik ma zostać zapisany)
			inv.ApplyEdits();
			buttonEdit.Visible = true;
			buttonSave.Visible = false;
			buttonCheck.Visible = false;
			buttonCancel.Visible = false;
			listInvoices.Visible = true;
			labelLayout.Visible = true;
			comboLayout.Visible = true;
			listInvoices_SelectedIndexChanged(this, null);
			//listInvoices.Refresh();
		}

		private void buttonCancel_Click(object sender, EventArgs e)
		{
			Invoice inv = CurrentInvoice();
			if (inv == null) return; 
			
			inv.CancelEdits();
			buttonEdit.Visible = true;
			buttonSave.Visible = false;
			buttonCheck.Visible = false; 
			buttonCancel.Visible = false;
			listInvoices.Visible = true;
			labelLayout.Visible = true;
			comboLayout.Visible = true;
			listInvoices_SelectedIndexChanged(this, null);               
			
		}

		private void buttonCheck_Click(object sender, EventArgs e)
		{
			Invoice inv = CurrentInvoice();
			if (inv == null) return;
			if (!inv.IsEdited ) return;

			inv.Verify();
			UpdateTopPanel(inv);
			inv.Edit(); //nanieś ponownie identyfikatory (atrybuty "tag")
			ShowHTMLString(inv.AsHTML()); //Wyświetlamy fakturę jako tymczasowy string (nie mogłem nadpisać pliku html, bo był "zajęty" przez tę przeglądarkę)
		}

		private void comboLayout_SelectedIndexChanged(object sender, EventArgs e)
		{
			Program.CurrentLayout = comboLayout.SelectedIndex; //To usuwa dotychczas wygenerowane pliki HTML, aby wymusić ich odświeżenie
			buttonEdit.Visible = editEnabled && Program.isCurrentLayoutEditable;
			if (webViewHTML.Visible) //Przerysuj aktualną fakturę - o ile nie jest to wywołanie z konstruktora 
			{ 
				listInvoices_SelectedIndexChanged(this, null); 
				webViewHTML.Reload();
			} 
		}

		private void btnFlipHTML_Click(object sender, EventArgs e)
		{
			if (splitContainer1.Panel2Collapsed)
			{
				splitContainer1.Panel2Collapsed = false;
				listInvoices_SelectedIndexChanged(splitContainer1.Panel2, null);
				btnFlipHTML.Text = FlipRightText;
			}
			else
			{
				splitContainer1.Panel2Collapsed = true;
				btnFlipHTML.Text = FlipLeftText;
			}

		}

		private void btnFlipPDF_Click(object sender, EventArgs e)
		{
			if (splitContainer1.Panel1Collapsed)
			{
				splitContainer1.Panel1Collapsed = false;
				listInvoices_SelectedIndexChanged(splitContainer1.Panel1, null);
				btnFlipPDF.Text = FlipLeftText;
			}
			else
			{
				splitContainer1.Panel1Collapsed = true;
				btnFlipPDF.Text = FlipRightText;
			}

		}

		//przenosi plik (*.html lub *.pdf) do wskazanego pliku docelowego
		//Argumenty:
		//	src:	ścieżka do pliku źródłowego (gdzies w lokalnych danych aplikacji)
		private void SaveAs(string src)
		{
			string ext = Path.GetExtension(src).Replace(".",""); //Ta funkcja zwraca rozszerzenie z wiodącą kropką
			string filter = string.Empty;
			string label = string.Empty;
			switch (ext)
			{
				case "html":
					filter = Program.Label("Filters.SaveHtmlFile");
					label = Program.Label("Label.SaveHtmlFile");
					break;
				case "pdf":
					filter = Program.Label("Filters.SavePdfFile");
					label = Program.Label("Label.SaveHtmlFile"); //Na razie to tekst neutralny
					break;
				default:
					Debug.Assert(false, "Nieznane rozszerzenie pliku: '" + ext + "'");
					break;
			}

			var Dlg = new SaveFileDialog
			{
				Filter = filter,
				DefaultExt = ext,
				FileName = Path.GetFileNameWithoutExtension(src),
				Title = label,
				CheckPathExists = true
			};

			if (Dlg.ShowDialog() == DialogResult.OK)
			{
				try
				{
					if (File.Exists(Dlg.FileName)) File.Delete(Dlg.FileName);
					File.Move(src, Dlg.FileName);
				}
				catch (System.Exception ex)
				{
					MessageBox.Show(ex.Message, ex.Source, MessageBoxButtons.OK, MessageBoxIcon.Exclamation);
				}
			}

		}
		private void btnSaveHtml_Click(object sender, EventArgs e)
		{
			var inv = CurrentInvoice();
			if (inv == null) return;
			ProceedExport(cmd: ToCmd(((Control)sender).Name));
		}

		//umieszcza referencję do pliku (*.html lub *.pdf) w schowku
		//Argumenty:
		//	src:	ścieżka do pliku źródłowego (gdzies w lokalnych danych aplikacji)
		private void ToClipboard(string src)
		{
			System.Collections.Specialized.StringCollection paths = new System.Collections.Specialized.StringCollection
			{
				src
			};

			Clipboard.SetFileDropList(paths);
		}

		private void btnCopyHtml_Click(object sender, EventArgs e)
		{
			var inv = CurrentInvoice();
			if (inv == null) return;
			ProceedExport(cmd: ToCmd(((Control)sender).Name));
		}

		//umieszcza plik z załącznikiem (*.html lub *.pdf) w nowej wiadomości Outlook
		//Argumenty:
		//	src:	ścieżka do pliku źródłowego (gdzies w lokalnych danych aplikacji)
		private void SendMail(string src)
		{
			var recipient = settings.ValueOf("to", "UI/btnSend");
			var outl = new Microsoft.Office.Interop.Outlook.Application();
			MailItem mail = outl.CreateItem(OlItemType.olMailItem);
			mail.Subject = CurrentInvoice().ToolTipText;
			if (recipient != null) mail.To = recipient;
			mail.Attachments.Add(src);
			mail.Display(Modal: true);
			outl = null;
		}
#pragma warning disable IDE1006 // Naming Styles
		private void btnSendHtml_Click(object sender, EventArgs e)
#pragma warning restore IDE1006 // Naming Styles
		{
			var inv = CurrentInvoice();
			if (inv == null) return;
			ProceedExport(cmd: ToCmd(((Control)sender).Name));
		}

		//Specjalna, dwuczęściowa metoda do obsługi poleceń eksportu 
		//Argumenty:
		//	cmd:	polecenie (nadawane fladze pendingCmd)
		//	path:	ścieżka do pliku wynikowego (*.html lub *.pdf), z którym coś należy zrobić
		//UWAGA: metoda jest najpierw wołana z argumentem cmd (aby utworzyć plik path), a potem z path (gdy jest gotowy i coś należy z nim zrobić)
		//UWAGA: metoda jest tak podzielona, gdyż utworzenie PDF jest asynchroniczne i związane ze zmianą zawartości okna webViewHtml
		private void ProceedExport(string cmd = null, string path = null)
		{
			if (cmd != null) //Pierwsze wywołanie
			{
				pendingCmd = cmd; //Zapamiętajmy aktualne polecenie
				var toPDF = settings.ValueOf("pdf", "UI/" + cmd, "0") == "1"; //true, gdy w tym elemencie zadeklarowano eksport do PDF:

				if (Program.Cnf("StampedDir", defaultValue:"") != "" && toPDF)
				{
					var srcPath = Program.FullPath(Path.Combine(Program.Cnf("StampedDir"), CurrentInvoice().Text + ".pdf"));
					if (File.Exists(srcPath))
					{
						path = Program.FullPath(Path.Combine(Program.UserDataPath(),CurrentInvoice().Text + ".pdf"));
						if (File.Exists(path)) File.Delete(path); //Na wszelki wypadek - wyczyść
						File.Copy(srcPath, path); //Skopiuj plik PDF ze StampedDir do folderu na pliki tymczasowe
						processedPdf = path; //Zapamiętaj ścieżkę do tego PDF
						ProceedExport(path: path); //Wykona kod poniżej, bez tworzenia nowego PDF z pliku html.
						return;
					}
				}
				path = CurrentInvoice().ExportToHtml(settings);
				if (toPDF) //Gdy w tym elemencie zadeklarowano eksport do PDF:
				{   //Na razie mamy HTML, który chcemy "wydrukować" do PDF:
					processedPdf = path; //Zapamiętaj ścieżkę do tego HTML-a
					Uri uri = new Uri(path);
					webViewHTML.CoreWebView2.Navigate(uri.AbsoluteUri); //Załaduj ten HTML do do prawego panelu
					return; //Ciag dalszy - w obsłudze zdarzenia NavigateCompleted
				}
				else
				{
					ProceedExport(path: path); //Wykona się to, co poniżej (trochę to głupie, ale jest tak z powodu asynchronicznego generowania PDF)
					return;
				}
			}
			else //Drugie wywołanie: zakładam, że path != null
			{
				cmd = pendingCmd; pendingCmd = null; //Wyzerujmy czym prędzej flagę pendingCmd 
				if (processedPdf != null) processedPdf = null;

				//I kończymy wywołane polecenia:
				if (cmd == ToCmd(btnSaveHtml.Name)) SaveAs(path);
				if (cmd == ToCmd(btnCopyHtml.Name)) ToClipboard(path);
				if (cmd == ToCmd(btnSendHtml.Name)) SendMail(path);
			}

		}

		//Koloru nieaktywnego podświetlenia na liście faktur nie można zmienić wprost:
		//Nie chcę implementować OwnerDraw, wiec pozostaje przypisać jej jakiś "lepszy" standardowy styl -  np. Windows Explorer

		[DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
		public static extern int SetWindowTheme(IntPtr hWnd, string pszSubAppName, string pszSubIdList);
		private void MainForm_Load(object sender, EventArgs e)
		{
			// Call this in your Form_Load
			SetWindowTheme(this.listInvoices.Handle, "Explorer", null);

			//Tryb wsadowy bez żadnej faktury do przetworzenia: od razu zakończ (inaczej ukryte okno czekałoby w nieskończoność)
			if (batchToPDF && listInvoices.Items.Count == 0) BatchNextOrClose();
		}
	}
}
