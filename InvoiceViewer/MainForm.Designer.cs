// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

namespace InvoiceViewer
{
	partial class MainForm
	{
		/// <summary>
		/// Required designer variable.
		/// </summary>
		private System.ComponentModel.IContainer components = null;

		/// <summary>
		/// Clean up any resources being used.
		/// </summary>
		/// <param name="disposing">true if managed resources should be disposed; otherwise, false.</param>
		protected override void Dispose(bool disposing)
		{
			if (disposing && (components != null))
			{
				components.Dispose();
			}
			base.Dispose(disposing);
		}

		#region Windows Form Designer generated code

		/// <summary>
		/// Required method for Designer support - do not modify
		/// the contents of this method with the code editor.
		/// </summary>
		private void InitializeComponent()
		{
			this.components = new System.ComponentModel.Container();
			System.ComponentModel.ComponentResourceManager resources = new System.ComponentModel.ComponentResourceManager(typeof(MainForm));
			System.Windows.Forms.ListViewItem listViewItem1 = new System.Windows.Forms.ListViewItem(new string[] {
            "1175514-ZAL"}, 2, System.Drawing.Color.Crimson, System.Drawing.Color.Empty, null);
			System.Windows.Forms.ListViewItem listViewItem2 = new System.Windows.Forms.ListViewItem("Faktura 121", 0);
			System.Windows.Forms.ListViewItem listViewItem3 = new System.Windows.Forms.ListViewItem(new string[] {
            "Faktura_122"}, 1, System.Drawing.Color.SaddleBrown, System.Drawing.Color.Empty, null);
			this.panelBottom = new System.Windows.Forms.Panel();
			this.buttonPrev = new System.Windows.Forms.Button();
			this.buttonCheck = new System.Windows.Forms.Button();
			this.buttonSave = new System.Windows.Forms.Button();
			this.buttonCancel = new System.Windows.Forms.Button();
			this.buttonEdit = new System.Windows.Forms.Button();
			this.buttonNext = new System.Windows.Forms.Button();
			this.splitContainer1 = new System.Windows.Forms.SplitContainer();
			this.btnFlipHTML = new System.Windows.Forms.Button();
			this.webViewPDF = new Microsoft.Web.WebView2.WinForms.WebView2();
			this.btnFlipPDF = new System.Windows.Forms.Button();
			this.webViewHTML = new Microsoft.Web.WebView2.WinForms.WebView2();
			this.panelUpper = new System.Windows.Forms.Panel();
			this.btnHide = new System.Windows.Forms.Button();
			this.btnShow = new System.Windows.Forms.Button();
			this.textMessage = new System.Windows.Forms.TextBox();
			this.btnSendHtml = new System.Windows.Forms.Button();
			this.btnCopyHtml = new System.Windows.Forms.Button();
			this.btnSaveHtml = new System.Windows.Forms.Button();
			this.btnPrintHtml = new System.Windows.Forms.Button();
			this.labelLayout = new System.Windows.Forms.Label();
			this.comboLayout = new System.Windows.Forms.ComboBox();
			this.imageStateIcons = new System.Windows.Forms.ImageList(this.components);
			this.listInvoices = new System.Windows.Forms.ListView();
			this.Header = ((System.Windows.Forms.ColumnHeader)(new System.Windows.Forms.ColumnHeader()));
			this.ctxMenuInvoice = new System.Windows.Forms.ContextMenuStrip(this.components);
			this.toolStripSeparator = new System.Windows.Forms.ToolStripSeparator();
			this.cmdToInvld = new System.Windows.Forms.ToolStripMenuItem();
			this.cmdToError = new System.Windows.Forms.ToolStripMenuItem();
			this.cmdDelete = new System.Windows.Forms.ToolStripMenuItem();
			this.toolTips = new System.Windows.Forms.ToolTip(this.components);
			this.panelBottom.SuspendLayout();
			((System.ComponentModel.ISupportInitialize)(this.splitContainer1)).BeginInit();
			this.splitContainer1.Panel1.SuspendLayout();
			this.splitContainer1.Panel2.SuspendLayout();
			this.splitContainer1.SuspendLayout();
			((System.ComponentModel.ISupportInitialize)(this.webViewPDF)).BeginInit();
			((System.ComponentModel.ISupportInitialize)(this.webViewHTML)).BeginInit();
			this.panelUpper.SuspendLayout();
			this.ctxMenuInvoice.SuspendLayout();
			this.SuspendLayout();
			// 
			// panelBottom
			// 
			this.panelBottom.BackColor = System.Drawing.SystemColors.Control;
			this.panelBottom.Controls.Add(this.buttonPrev);
			this.panelBottom.Controls.Add(this.buttonCheck);
			this.panelBottom.Controls.Add(this.buttonSave);
			this.panelBottom.Controls.Add(this.buttonCancel);
			this.panelBottom.Controls.Add(this.buttonEdit);
			this.panelBottom.Controls.Add(this.buttonNext);
			this.panelBottom.Dock = System.Windows.Forms.DockStyle.Bottom;
			this.panelBottom.Location = new System.Drawing.Point(121, 399);
			this.panelBottom.Name = "panelBottom";
			this.panelBottom.Size = new System.Drawing.Size(679, 51);
			this.panelBottom.TabIndex = 1;
			// 
			// buttonPrev
			// 
			this.buttonPrev.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Left)));
			this.buttonPrev.Enabled = false;
			this.buttonPrev.Location = new System.Drawing.Point(6, 11);
			this.buttonPrev.Name = "buttonPrev";
			this.buttonPrev.Size = new System.Drawing.Size(145, 28);
			this.buttonPrev.TabIndex = 6;
			this.buttonPrev.Text = "<< Poprzedni";
			this.buttonPrev.UseVisualStyleBackColor = true;
			this.buttonPrev.Click += new System.EventHandler(this.buttonPrev_Click);
			// 
			// buttonCheck
			// 
			this.buttonCheck.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Right)));
			this.buttonCheck.Font = new System.Drawing.Font("Microsoft Sans Serif", 9.75F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.buttonCheck.Location = new System.Drawing.Point(258, 13);
			this.buttonCheck.Name = "buttonCheck";
			this.buttonCheck.Size = new System.Drawing.Size(72, 26);
			this.buttonCheck.TabIndex = 5;
			this.buttonCheck.Text = "Sprawdź";
			this.buttonCheck.Click += new System.EventHandler(this.buttonCheck_Click);
			// 
			// buttonSave
			// 
			this.buttonSave.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Right)));
			this.buttonSave.BackColor = System.Drawing.Color.DarkGreen;
			this.buttonSave.FlatAppearance.BorderSize = 0;
			this.buttonSave.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.buttonSave.Font = new System.Drawing.Font("Microsoft Sans Serif", 9.75F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.buttonSave.ForeColor = System.Drawing.Color.White;
			this.buttonSave.Location = new System.Drawing.Point(349, 13);
			this.buttonSave.Name = "buttonSave";
			this.buttonSave.Size = new System.Drawing.Size(65, 26);
			this.buttonSave.TabIndex = 5;
			this.buttonSave.Text = "Zapisz";
			this.buttonSave.UseVisualStyleBackColor = false;
			this.buttonSave.Click += new System.EventHandler(this.buttonSave_Click);
			// 
			// buttonCancel
			// 
			this.buttonCancel.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Right)));
			this.buttonCancel.BackColor = System.Drawing.Color.DarkGreen;
			this.buttonCancel.FlatAppearance.BorderSize = 0;
			this.buttonCancel.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.buttonCancel.Font = new System.Drawing.Font("Microsoft Sans Serif", 9.75F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.buttonCancel.ForeColor = System.Drawing.Color.White;
			this.buttonCancel.Location = new System.Drawing.Point(433, 13);
			this.buttonCancel.Name = "buttonCancel";
			this.buttonCancel.Size = new System.Drawing.Size(65, 26);
			this.buttonCancel.TabIndex = 5;
			this.buttonCancel.Text = "Anuluj";
			this.buttonCancel.UseVisualStyleBackColor = false;
			this.buttonCancel.Click += new System.EventHandler(this.buttonCancel_Click);
			// 
			// buttonEdit
			// 
			this.buttonEdit.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Right)));
			this.buttonEdit.BackColor = System.Drawing.Color.DarkGreen;
			this.buttonEdit.FlatAppearance.BorderSize = 0;
			this.buttonEdit.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.buttonEdit.Font = new System.Drawing.Font("Microsoft Sans Serif", 9.75F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.buttonEdit.ForeColor = System.Drawing.Color.White;
			this.buttonEdit.Location = new System.Drawing.Point(349, 13);
			this.buttonEdit.Name = "buttonEdit";
			this.buttonEdit.Size = new System.Drawing.Size(65, 26);
			this.buttonEdit.TabIndex = 5;
			this.buttonEdit.Text = "Zmień";
			this.buttonEdit.UseVisualStyleBackColor = false;
			this.buttonEdit.Click += new System.EventHandler(this.buttonEdit_Click);
			// 
			// buttonNext
			// 
			this.buttonNext.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Right)));
			this.buttonNext.Enabled = false;
			this.buttonNext.Location = new System.Drawing.Point(522, 11);
			this.buttonNext.Name = "buttonNext";
			this.buttonNext.Size = new System.Drawing.Size(145, 28);
			this.buttonNext.TabIndex = 5;
			this.buttonNext.Text = "Następny >>";
			this.buttonNext.UseVisualStyleBackColor = true;
			this.buttonNext.Click += new System.EventHandler(this.buttonNext_Click);
			// 
			// splitContainer1
			// 
			this.splitContainer1.BorderStyle = System.Windows.Forms.BorderStyle.FixedSingle;
			this.splitContainer1.Dock = System.Windows.Forms.DockStyle.Fill;
			this.splitContainer1.Location = new System.Drawing.Point(121, 0);
			this.splitContainer1.Name = "splitContainer1";
			// 
			// splitContainer1.Panel1
			// 
			this.splitContainer1.Panel1.Controls.Add(this.btnFlipHTML);
			this.splitContainer1.Panel1.Controls.Add(this.webViewPDF);
			// 
			// splitContainer1.Panel2
			// 
			this.splitContainer1.Panel2.Controls.Add(this.btnFlipPDF);
			this.splitContainer1.Panel2.Controls.Add(this.webViewHTML);
			this.splitContainer1.Panel2.Controls.Add(this.panelUpper);
			this.splitContainer1.Size = new System.Drawing.Size(679, 399);
			this.splitContainer1.SplitterDistance = 320;
			this.splitContainer1.TabIndex = 3;
			this.splitContainer1.TabStop = false;
			// 
			// btnFlipHTML
			// 
			this.btnFlipHTML.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Left)));
			this.btnFlipHTML.BackColor = System.Drawing.SystemColors.Control;
			this.btnFlipHTML.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnFlipHTML.Font = new System.Drawing.Font("Webdings", 18F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(2)));
			this.btnFlipHTML.ForeColor = System.Drawing.SystemColors.HotTrack;
			this.btnFlipHTML.ImageAlign = System.Drawing.ContentAlignment.BottomRight;
			this.btnFlipHTML.Location = new System.Drawing.Point(-1, 357);
			this.btnFlipHTML.Margin = new System.Windows.Forms.Padding(0);
			this.btnFlipHTML.Name = "btnFlipHTML";
			this.btnFlipHTML.Size = new System.Drawing.Size(22, 41);
			this.btnFlipHTML.TabIndex = 7;
			this.btnFlipHTML.TabStop = false;
			this.btnFlipHTML.Text = "3";
			this.btnFlipHTML.UseVisualStyleBackColor = false;
			this.btnFlipHTML.Click += new System.EventHandler(this.btnFlipHTML_Click);
			// 
			// webViewPDF
			// 
			this.webViewPDF.AllowExternalDrop = false;
			this.webViewPDF.CreationProperties = null;
			this.webViewPDF.DefaultBackgroundColor = System.Drawing.Color.White;
			this.webViewPDF.Dock = System.Windows.Forms.DockStyle.Fill;
			this.webViewPDF.Location = new System.Drawing.Point(0, 0);
			this.webViewPDF.Name = "webViewPDF";
			this.webViewPDF.Size = new System.Drawing.Size(318, 397);
			this.webViewPDF.TabIndex = 2;
			this.webViewPDF.TabStop = false;
			this.webViewPDF.ZoomFactor = 0.5D;
			// 
			// btnFlipPDF
			// 
			this.btnFlipPDF.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Left)));
			this.btnFlipPDF.BackColor = System.Drawing.SystemColors.Control;
			this.btnFlipPDF.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnFlipPDF.Font = new System.Drawing.Font("Webdings", 18F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(2)));
			this.btnFlipPDF.ForeColor = System.Drawing.SystemColors.HotTrack;
			this.btnFlipPDF.ImageAlign = System.Drawing.ContentAlignment.BottomRight;
			this.btnFlipPDF.Location = new System.Drawing.Point(-1, 357);
			this.btnFlipPDF.Margin = new System.Windows.Forms.Padding(0);
			this.btnFlipPDF.Name = "btnFlipPDF";
			this.btnFlipPDF.Size = new System.Drawing.Size(22, 41);
			this.btnFlipPDF.TabIndex = 6;
			this.btnFlipPDF.TabStop = false;
			this.btnFlipPDF.Text = "4";
			this.btnFlipPDF.UseVisualStyleBackColor = false;
			this.btnFlipPDF.Click += new System.EventHandler(this.btnFlipPDF_Click);
			// 
			// webViewHTML
			// 
			this.webViewHTML.AllowExternalDrop = false;
			this.webViewHTML.CreationProperties = null;
			this.webViewHTML.DefaultBackgroundColor = System.Drawing.Color.White;
			this.webViewHTML.Dock = System.Windows.Forms.DockStyle.Fill;
			this.webViewHTML.Location = new System.Drawing.Point(0, 40);
			this.webViewHTML.Name = "webViewHTML";
			this.webViewHTML.Size = new System.Drawing.Size(353, 357);
			this.webViewHTML.TabIndex = 4;
			this.webViewHTML.ZoomFactor = 1D;
			this.webViewHTML.NavigationCompleted += new System.EventHandler<Microsoft.Web.WebView2.Core.CoreWebView2NavigationCompletedEventArgs>(this.webViewHTML_NavigationCompleted);
			// 
			// panelUpper
			// 
			this.panelUpper.Controls.Add(this.btnHide);
			this.panelUpper.Controls.Add(this.btnShow);
			this.panelUpper.Controls.Add(this.textMessage);
			this.panelUpper.Controls.Add(this.btnSendHtml);
			this.panelUpper.Controls.Add(this.btnCopyHtml);
			this.panelUpper.Controls.Add(this.btnSaveHtml);
			this.panelUpper.Controls.Add(this.btnPrintHtml);
			this.panelUpper.Controls.Add(this.labelLayout);
			this.panelUpper.Controls.Add(this.comboLayout);
			this.panelUpper.Dock = System.Windows.Forms.DockStyle.Top;
			this.panelUpper.ForeColor = System.Drawing.SystemColors.WindowText;
			this.panelUpper.Location = new System.Drawing.Point(0, 0);
			this.panelUpper.Name = "panelUpper";
			this.panelUpper.Size = new System.Drawing.Size(353, 40);
			this.panelUpper.TabIndex = 5;
			// 
			// btnHide
			// 
			this.btnHide.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Bottom | System.Windows.Forms.AnchorStyles.Right)));
			this.btnHide.BackColor = System.Drawing.SystemColors.Info;
			this.btnHide.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnHide.Image = ((System.Drawing.Image)(resources.GetObject("btnHide.Image")));
			this.btnHide.ImageAlign = System.Drawing.ContentAlignment.TopLeft;
			this.btnHide.Location = new System.Drawing.Point(335, 22);
			this.btnHide.Name = "btnHide";
			this.btnHide.Size = new System.Drawing.Size(19, 19);
			this.btnHide.TabIndex = 0;
			this.btnHide.TabStop = false;
			this.btnHide.UseVisualStyleBackColor = false;
			this.btnHide.Click += new System.EventHandler(this.btnHide_Click);
			// 
			// btnShow
			// 
			this.btnShow.BackColor = System.Drawing.SystemColors.Info;
			this.btnShow.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnShow.Image = ((System.Drawing.Image)(resources.GetObject("btnShow.Image")));
			this.btnShow.ImageAlign = System.Drawing.ContentAlignment.BottomRight;
			this.btnShow.Location = new System.Drawing.Point(-1, -1);
			this.btnShow.Name = "btnShow";
			this.btnShow.Size = new System.Drawing.Size(19, 19);
			this.btnShow.TabIndex = 0;
			this.btnShow.TabStop = false;
			this.btnShow.UseVisualStyleBackColor = false;
			this.btnShow.Visible = false;
			this.btnShow.Click += new System.EventHandler(this.btnShow_Click);
			// 
			// textMessage
			// 
			this.textMessage.Anchor = ((System.Windows.Forms.AnchorStyles)((((System.Windows.Forms.AnchorStyles.Top | System.Windows.Forms.AnchorStyles.Bottom) 
            | System.Windows.Forms.AnchorStyles.Left) 
            | System.Windows.Forms.AnchorStyles.Right)));
			this.textMessage.BackColor = System.Drawing.SystemColors.Info;
			this.textMessage.BorderStyle = System.Windows.Forms.BorderStyle.FixedSingle;
			this.textMessage.Font = new System.Drawing.Font("Microsoft Sans Serif", 9F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.textMessage.Location = new System.Drawing.Point(-1, -1);
			this.textMessage.Multiline = true;
			this.textMessage.Name = "textMessage";
			this.textMessage.ReadOnly = true;
			this.textMessage.Size = new System.Drawing.Size(356, 41);
			this.textMessage.TabIndex = 1;
			this.textMessage.Text = "Content for element \'Zamowienie\' is incomplete according to the DTD/Schema. Expec" +
    "ting: ZamowienieWiersz. [Element ZamowienieWiersz]";
			this.textMessage.Visible = false;
			// 
			// btnSendHtml
			// 
			this.btnSendHtml.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Top | System.Windows.Forms.AnchorStyles.Right)));
			this.btnSendHtml.FlatAppearance.BorderSize = 0;
			this.btnSendHtml.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnSendHtml.Image = ((System.Drawing.Image)(resources.GetObject("btnSendHtml.Image")));
			this.btnSendHtml.Location = new System.Drawing.Point(139, 2);
			this.btnSendHtml.Name = "btnSendHtml";
			this.btnSendHtml.Size = new System.Drawing.Size(43, 31);
			this.btnSendHtml.TabIndex = 4;
			this.btnSendHtml.TabStop = false;
			this.btnSendHtml.UseVisualStyleBackColor = true;
			this.btnSendHtml.Click += new System.EventHandler(this.btnSendHtml_Click);
			// 
			// btnCopyHtml
			// 
			this.btnCopyHtml.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Top | System.Windows.Forms.AnchorStyles.Right)));
			this.btnCopyHtml.FlatAppearance.BorderSize = 0;
			this.btnCopyHtml.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnCopyHtml.Image = ((System.Drawing.Image)(resources.GetObject("btnCopyHtml.Image")));
			this.btnCopyHtml.Location = new System.Drawing.Point(188, 3);
			this.btnCopyHtml.Name = "btnCopyHtml";
			this.btnCopyHtml.Size = new System.Drawing.Size(43, 31);
			this.btnCopyHtml.TabIndex = 0;
			this.btnCopyHtml.TabStop = false;
			this.btnCopyHtml.UseVisualStyleBackColor = true;
			this.btnCopyHtml.Click += new System.EventHandler(this.btnCopyHtml_Click);
			// 
			// btnSaveHtml
			// 
			this.btnSaveHtml.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Top | System.Windows.Forms.AnchorStyles.Right)));
			this.btnSaveHtml.FlatAppearance.BorderSize = 0;
			this.btnSaveHtml.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnSaveHtml.Image = ((System.Drawing.Image)(resources.GetObject("btnSaveHtml.Image")));
			this.btnSaveHtml.Location = new System.Drawing.Point(237, 4);
			this.btnSaveHtml.Name = "btnSaveHtml";
			this.btnSaveHtml.Size = new System.Drawing.Size(43, 31);
			this.btnSaveHtml.TabIndex = 0;
			this.btnSaveHtml.TabStop = false;
			this.btnSaveHtml.UseVisualStyleBackColor = true;
			this.btnSaveHtml.Click += new System.EventHandler(this.btnSaveHtml_Click);
			// 
			// btnPrintHtml
			// 
			this.btnPrintHtml.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Top | System.Windows.Forms.AnchorStyles.Right)));
			this.btnPrintHtml.FlatAppearance.BorderSize = 0;
			this.btnPrintHtml.FlatStyle = System.Windows.Forms.FlatStyle.Flat;
			this.btnPrintHtml.Image = ((System.Drawing.Image)(resources.GetObject("btnPrintHtml.Image")));
			this.btnPrintHtml.Location = new System.Drawing.Point(286, 5);
			this.btnPrintHtml.Name = "btnPrintHtml";
			this.btnPrintHtml.Size = new System.Drawing.Size(43, 31);
			this.btnPrintHtml.TabIndex = 0;
			this.btnPrintHtml.TabStop = false;
			this.btnPrintHtml.UseVisualStyleBackColor = true;
			this.btnPrintHtml.Click += new System.EventHandler(this.btnPrintHtml_Click);
			// 
			// labelLayout
			// 
			this.labelLayout.AutoSize = true;
			this.labelLayout.Font = new System.Drawing.Font("Microsoft Sans Serif", 9.75F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.labelLayout.Location = new System.Drawing.Point(28, 11);
			this.labelLayout.Name = "labelLayout";
			this.labelLayout.Size = new System.Drawing.Size(49, 16);
			this.labelLayout.TabIndex = 3;
			this.labelLayout.Text = "Układ:";
			// 
			// comboLayout
			// 
			this.comboLayout.DropDownStyle = System.Windows.Forms.ComboBoxStyle.DropDownList;
			this.comboLayout.Font = new System.Drawing.Font("Microsoft Sans Serif", 9.75F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.comboLayout.FormattingEnabled = true;
			this.comboLayout.Location = new System.Drawing.Point(83, 6);
			this.comboLayout.Name = "comboLayout";
			this.comboLayout.Size = new System.Drawing.Size(204, 24);
			this.comboLayout.TabIndex = 2;
			this.comboLayout.SelectedIndexChanged += new System.EventHandler(this.comboLayout_SelectedIndexChanged);
			// 
			// imageStateIcons
			// 
			this.imageStateIcons.ImageStream = ((System.Windows.Forms.ImageListStreamer)(resources.GetObject("imageStateIcons.ImageStream")));
			this.imageStateIcons.TransparentColor = System.Drawing.Color.Transparent;
			this.imageStateIcons.Images.SetKeyName(0, "bullet_tick.png");
			this.imageStateIcons.Images.SetKeyName(1, "application_edit.png");
			this.imageStateIcons.Images.SetKeyName(2, "cancel.png");
			// 
			// listInvoices
			// 
			this.listInvoices.Activation = System.Windows.Forms.ItemActivation.OneClick;
			this.listInvoices.BorderStyle = System.Windows.Forms.BorderStyle.FixedSingle;
			this.listInvoices.Columns.AddRange(new System.Windows.Forms.ColumnHeader[] {
            this.Header});
			this.listInvoices.Dock = System.Windows.Forms.DockStyle.Left;
			this.listInvoices.Font = new System.Drawing.Font("Microsoft Sans Serif", 8.25F, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, ((byte)(238)));
			this.listInvoices.HeaderStyle = System.Windows.Forms.ColumnHeaderStyle.Nonclickable;
			this.listInvoices.HideSelection = false;
			listViewItem1.ToolTipText = "FV 123/2023 z 2023-05-16 (wystapił błąd)";
			listViewItem2.ToolTipText = "FV 121/2023 z 2023-05-11";
			listViewItem3.ToolTipText = "FV 122/2023 z 2023-05-13 (wymaga poprawy)";
			this.listInvoices.Items.AddRange(new System.Windows.Forms.ListViewItem[] {
            listViewItem1,
            listViewItem2,
            listViewItem3});
			this.listInvoices.LabelWrap = false;
			this.listInvoices.Location = new System.Drawing.Point(0, 0);
			this.listInvoices.MultiSelect = false;
			this.listInvoices.Name = "listInvoices";
			this.listInvoices.ShowItemToolTips = true;
			this.listInvoices.Size = new System.Drawing.Size(121, 450);
			this.listInvoices.SmallImageList = this.imageStateIcons;
			this.listInvoices.TabIndex = 1;
			this.listInvoices.UseCompatibleStateImageBehavior = false;
			this.listInvoices.View = System.Windows.Forms.View.Details;
			this.listInvoices.SelectedIndexChanged += new System.EventHandler(this.listInvoices_SelectedIndexChanged);
			this.listInvoices.MouseClick += new System.Windows.Forms.MouseEventHandler(this.listInvoices_MouseClick);
			// 
			// Header
			// 
			this.Header.Text = "Pliki wynikowe";
			this.Header.Width = 100;
			// 
			// ctxMenuInvoice
			// 
			this.ctxMenuInvoice.ImageScalingSize = new System.Drawing.Size(20, 20);
			this.ctxMenuInvoice.Items.AddRange(new System.Windows.Forms.ToolStripItem[] {
            this.toolStripSeparator,
            this.cmdToInvld,
            this.cmdToError,
            this.cmdDelete});
			this.ctxMenuInvoice.Name = "ctxMenuInvoice";
			this.ctxMenuInvoice.RightToLeft = System.Windows.Forms.RightToLeft.Yes;
			this.ctxMenuInvoice.Size = new System.Drawing.Size(183, 76);
			// 
			// toolStripSeparator
			// 
			this.toolStripSeparator.Name = "toolStripSeparator";
			this.toolStripSeparator.Size = new System.Drawing.Size(179, 6);
			// 
			// cmdToInvld
			// 
			this.cmdToInvld.Image = ((System.Drawing.Image)(resources.GetObject("cmdToInvld.Image")));
			this.cmdToInvld.ImageScaling = System.Windows.Forms.ToolStripItemImageScaling.None;
			this.cmdToInvld.Name = "cmdToInvld";
			this.cmdToInvld.RightToLeft = System.Windows.Forms.RightToLeft.No;
			this.cmdToInvld.Size = new System.Drawing.Size(182, 22);
			this.cmdToInvld.Text = "Zaznacz do poprawy";
			this.cmdToInvld.Click += new System.EventHandler(this.cmdToInvld_Click);
			// 
			// cmdToError
			// 
			this.cmdToError.Image = ((System.Drawing.Image)(resources.GetObject("cmdToError.Image")));
			this.cmdToError.ImageScaling = System.Windows.Forms.ToolStripItemImageScaling.None;
			this.cmdToError.Name = "cmdToError";
			this.cmdToError.RightToLeft = System.Windows.Forms.RightToLeft.No;
			this.cmdToError.Size = new System.Drawing.Size(182, 22);
			this.cmdToError.Text = "Zaznacz jako błędny";
			this.cmdToError.TextAlign = System.Drawing.ContentAlignment.MiddleRight;
			this.cmdToError.Click += new System.EventHandler(this.cmdToError_Click);
			// 
			// cmdDelete
			// 
			this.cmdDelete.Image = ((System.Drawing.Image)(resources.GetObject("cmdDelete.Image")));
			this.cmdDelete.ImageScaling = System.Windows.Forms.ToolStripItemImageScaling.None;
			this.cmdDelete.Name = "cmdDelete";
			this.cmdDelete.RightToLeft = System.Windows.Forms.RightToLeft.No;
			this.cmdDelete.Size = new System.Drawing.Size(182, 22);
			this.cmdDelete.Text = "Usuń";
			this.cmdDelete.TextAlign = System.Drawing.ContentAlignment.MiddleRight;
			this.cmdDelete.Click += new System.EventHandler(this.cmdDelete_Click);
			// 
			// MainForm
			// 
			this.AutoScaleDimensions = new System.Drawing.SizeF(6F, 13F);
			this.AutoScaleMode = System.Windows.Forms.AutoScaleMode.Font;
			this.ClientSize = new System.Drawing.Size(800, 450);
			this.Controls.Add(this.splitContainer1);
			this.Controls.Add(this.panelBottom);
			this.Controls.Add(this.listInvoices);
			this.Icon = ((System.Drawing.Icon)(resources.GetObject("$this.Icon")));
			this.MinimumSize = new System.Drawing.Size(500, 198);
			this.Name = "MainForm";
			this.Text = "Podgląd faktur";
			this.FormClosing += new System.Windows.Forms.FormClosingEventHandler(this.MainForm_FormClosing);
			this.Load += new System.EventHandler(this.MainForm_Load);
			this.panelBottom.ResumeLayout(false);
			this.splitContainer1.Panel1.ResumeLayout(false);
			this.splitContainer1.Panel2.ResumeLayout(false);
			((System.ComponentModel.ISupportInitialize)(this.splitContainer1)).EndInit();
			this.splitContainer1.ResumeLayout(false);
			((System.ComponentModel.ISupportInitialize)(this.webViewPDF)).EndInit();
			((System.ComponentModel.ISupportInitialize)(this.webViewHTML)).EndInit();
			this.panelUpper.ResumeLayout(false);
			this.panelUpper.PerformLayout();
			this.ctxMenuInvoice.ResumeLayout(false);
			this.ResumeLayout(false);

		}

		#endregion
		private System.Windows.Forms.Panel panelBottom;
		private System.Windows.Forms.SplitContainer splitContainer1;
		private System.Windows.Forms.ImageList imageStateIcons;
		private System.Windows.Forms.ListView listInvoices;
		private System.Windows.Forms.Button buttonPrev;
		private System.Windows.Forms.Button buttonNext;
		private System.Windows.Forms.ColumnHeader Header;
		private Microsoft.Web.WebView2.WinForms.WebView2 webViewPDF;
		private Microsoft.Web.WebView2.WinForms.WebView2 webViewHTML;
		private System.Windows.Forms.Panel panelUpper;
		private System.Windows.Forms.Button btnPrintHtml;
		private System.Windows.Forms.Button btnShow;
		private System.Windows.Forms.TextBox textMessage;
		private System.Windows.Forms.Button btnHide;
		private System.Windows.Forms.ContextMenuStrip ctxMenuInvoice;
		private System.Windows.Forms.ToolStripMenuItem cmdToInvld;
		private System.Windows.Forms.ToolStripMenuItem cmdToError;
		private System.Windows.Forms.ToolStripMenuItem cmdDelete;
		private System.Windows.Forms.ToolStripSeparator toolStripSeparator;
		private System.Windows.Forms.Button buttonEdit;
		private System.Windows.Forms.Button buttonCancel;
		private System.Windows.Forms.Button buttonSave;
		private System.Windows.Forms.Button buttonCheck;
		private System.Windows.Forms.ComboBox comboLayout;
		private System.Windows.Forms.Label labelLayout;
		private System.Windows.Forms.Button btnFlipPDF;
		private System.Windows.Forms.Button btnFlipHTML;
		private System.Windows.Forms.Button btnSaveHtml;
		private System.Windows.Forms.Button btnCopyHtml;
		private System.Windows.Forms.ToolTip toolTips;
		private System.Windows.Forms.Button btnSendHtml;
	}
}

