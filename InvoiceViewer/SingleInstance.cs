// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace InvoiceViewer
{
	//Tryb interaktywny: blokada ponownego uruchomienia programu z identycznymi argumentami w tej samej sesji Windows.
	//(U niektórych Klientów program ładuje się kilka-kilkanaście sekund. Użytkownik, który nie widzi reakcji, klika w przycisk
	//front-endu jeszcze raz - i otwierały się dwa okna, a druga instancja usuwała przy starcie pliki HTML, z których korzystała pierwsza).
	//Pierwsza instancja tworzy nazwany Mutex (przestrzeń "Local\" - osobna dla każdej sesji Windows), o nazwie ze skrótu ścieżki programu
	//i jego argumentów. Kolejna instancja z tymi samymi argumentami sygnalizuje pierwszej (nazwane zdarzenie), aby wysunęła swoje okno
	//na wierzch, i kończy działanie. Wywołania z innymi argumentami (np. open z inną fakturą, inna konfiguracja) działają jak dotąd.
	internal static class SingleInstance
	{
		private static Mutex instanceMutex = null;			//istnieje, dopóki działa pierwsza instancja (pole statyczne: nie zwolni go GC)
		private static EventWaitHandle activateEvent = null; //sygnał od kolejnej instancji: "wysuń okno na wierzch"

		//Zwraca true, gdy to pierwsza instancja z tymi argumentami (program ma działać dalej). Zwraca false, gdy taka instancja
		//już działa - wtedy prosi ją o wysunięcie okna na wierzch (wywołujący powinien zakończyć program, niczego nie zmieniając).
		//Argumenty:
		//	args:	argumenty wywołania programu
		public static bool Acquire(string[] args)
		{
			string key = Application.ExecutablePath + "\n" + String.Join("\n", args);
			string hash;
			using (var sha = SHA256.Create())
			{
				hash = BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(key.ToUpperInvariant()))).Replace("-", "").Substring(0, 32);
			}
			string name = @"Local\InvoiceViewer-" + hash;
			instanceMutex = new Mutex(false, name, out bool createdNew);
			activateEvent = new EventWaitHandle(false, EventResetMode.AutoReset, name + "-activate");
			if (createdNew) return true;

			//Ta instancja została uruchomiona przez użytkownika, więc może przekazać prawo do zmiany aktywnego okna:
			AllowSetForegroundWindow(ASFW_ANY);
			activateEvent.Set();
			return false;
		}

		//Pierwsza instancja: uruchamia wątek, który na sygnał od kolejnej instancji wysuwa okno form na wierzch.
		//Wywołuj po wyświetleniu okna (np. w zdarzeniu Shown). Sygnał wysłany wcześniej czeka (zdarzenie pozostaje ustawione).
		//Argumenty:
		//	form:	główne okno programu
		public static void ListenForActivation(Form form)
		{
			if (activateEvent == null) return;
			var thread = new Thread(() =>
			{
				while (activateEvent.WaitOne())
				{
					try
					{
						form.BeginInvoke((Action)(() =>
						{
							if (IsIconic(form.Handle)) ShowWindow(form.Handle, SW_RESTORE); //przywraca poprzedni stan (także zmaksymalizowany)
							form.Activate();
						}));
					}
					catch (Exception) { return; } //okno już zamknięte
				}
			})
			{ IsBackground = true, Name = "SingleInstance" };
			thread.Start();
		}

		private const int ASFW_ANY = -1;
		private const int SW_RESTORE = 9;
		[DllImport("user32.dll")] private static extern bool AllowSetForegroundWindow(int dwProcessId);
		[DllImport("user32.dll")] private static extern bool IsIconic(IntPtr hWnd);
		[DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
	}
}
