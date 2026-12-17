// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Copyright (c) 2023-2026 Witold Jaworski

using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace InvoiceViewer.Html2Pdf
{
	//Zewnętrzny konwerter w trybie responsywnym stdin (sesja poleceń): jeden proces dla wielu plików.
	//Każda linia wpisana na standardowe wejście konwertera to jedno polecenie ("<plik.html>" "<plik.pdf>"),
	//które konwerter wykonuje, wypisując komunikaty na standardowe wyjście (stdout/stderr), zanim wczyta następną linię.
	//Zamknięcie standardowego wejścia kończy sesję. Sposób rozpoznawania komunikatów opisuje ConverterProfile (<SessionMode>).
	//Krok (konwersja jednego pliku) kończy się, gdy:
	//	- linia komunikatu pasuje do wzorca <Done> (sukces) lub <Error> (błąd; konwerter czeka na następne polecenie),
	//	- gdy nie ma wzorca <Done>: plik PDF jest kompletny,
	//	- proces się zakończył (np. wkhtmltopdf kończy działanie po pierwszym błędzie) - następny plik uruchomi nowy proces,
	//	- konwerter był bezczynny (brak komunikatów i wzrostu czasu procesora) dłużej niż <Timeout>: wtedy proces jest zatrzymywany.
	internal class ExternalSession : ExProcessor
	{
		private readonly ConverterProfile _profile;
		private readonly string _arguments; //argumenty uruchomienia procesu

		private Process _process = null;	//uruchomiony konwerter (null: jeszcze nie uruchomiony, albo zakończył działanie)
		private StreamWriter _input = null; //standardowe wejście konwertera
		private BlockingCollection<OutputEvent> _events = null; //komunikaty konwertera (z obydwu strumieni wyjściowych)
		private int _openStreams = 0; //liczba jeszcze otwartych strumieni wyjściowych procesu

		//Tworzy procesor (sam proces konwertera jest uruchamiany przy pierwszym pliku)
		//Argumenty:
		//	profile:	ustawienia konwertera z konfiguracji
		//	cmdArgs:	opcjonalne argumenty z linii poleceń InvoiceViewer (htmlToPdfCmd "program.exe;argumenty"),
		//				umieszczane za argumentami z konfiguracji (aby mogły je nadpisać)
		public ExternalSession(ConverterProfile profile, string cmdArgs)
		{
			_profile = profile;
			SetTimeouts(profile);

			//W sesji poleceń ścieżki plików są przekazywane przez stdin: usuń ewentualne znaczniki '*html*', '*pdf*'
			var args = (cmdArgs ?? "").Replace("'*html*'", "").Replace("'*pdf*'", "").Replace('\'', '"').Trim();
			_arguments = string.Join(" ", new[] { profile.ArgsPrefix, profile.Arguments, args }).Trim();
		}

		public override void Process(string htmlFilePath)
		{
			string pdfFilePath = Path.ChangeExtension(htmlFilePath, "pdf");
			string command = FormatCommand(htmlFilePath, pdfFilePath);
			var lines = new List<string>(); //komunikaty konwertera dotyczące tego pliku

			try
			{
				//Znak, którego nie ma w stronie kodowej, zmieniłby się w '?': konwerter szukałby innego pliku
				var encoding = _profile.Encoding;
				if (encoding.GetString(encoding.GetBytes(command)) != command)
				{
					ReportError(pdfFilePath, $"Ścieżki pliku nie można zapisać w kodowaniu konwertera ({encoding.WebName}).");
					return;
				}

				DeleteOldPdf(pdfFilePath); //aby stary plik nie został uznany za wynik tej konwersji

				if (_process == null) //Albo pierwszy plik, albo poprzedni proces się zakończył
				{
					var outcome = Start(lines);
					if (outcome != Outcome.Done)
					{
						ReportError(pdfFilePath, Describe(outcome, "Konwerter nie zgłosił gotowości do pracy", lines));
						return;
					}
					lines.Clear(); //komunikaty startowe (np. nagłówek programu) nie dotyczą pliku
				}

				ToConsole("> " + command);
				try
				{
					_input.WriteLine(command);
				}
				catch (IOException) { } //proces właśnie się zakończył - powód będzie w jego komunikatach (poniżej)

				switch (Collect(lines, _profile.DonePattern, _profile.ErrorPattern, pdfFilePath))
				{
					case Outcome.Done:
						//Na wszelki wypadek: komunikat o sukcesie mógł się pojawić tuż przed zamknięciem pliku
						if (WaitForCompletePdf(pdfFilePath, _idleLimitSeconds * 1000, _checkMiliseconds)) ReportSuccess(pdfFilePath);
						else ReportIncomplete(pdfFilePath);
						break;
					case Outcome.Error:
						ReportError(pdfFilePath, Describe(Outcome.Error, "Konwerter zgłosił błąd", lines));
						break;
					case Outcome.Exited:
						ReportError(pdfFilePath, Describe(Outcome.Exited, "Konwerter zakończył działanie", lines));
						break;
					case Outcome.Timeout:
						ReportError(pdfFilePath, Describe(Outcome.Timeout, "Konwerter nie odpowiada", lines));
						break;
				}
			}
			catch (Exception ex)
			{
				ReportError(pdfFilePath, ex.Message);
			}
			finally
			{
				//Gdy proces się zakończył - posprzątaj po nim (następny plik uruchomi nowy)
				if (_process != null && _openStreams == 0) ReleaseProcess();
			}
		}

		protected override void OnDispose()
		{
			if (_process == null) return;
			if (_openStreams > 0) //proces działa: zakończ sesję poleceń
			{
				try
				{
					_input.Close();
				}
				catch (IOException) { }
				if (!_process.WaitForExit(_idleLimitSeconds * 1000)) Kill();
			}
			ReleaseProcess();
		}

		//Możliwe zakończenia oczekiwania na komunikat konwertera
		private enum Outcome { Done, Error, Exited, Timeout }

		//Uruchamia proces konwertera i czeka na jego gotowość (o ile jest wzorzec <Ready>)
		//Argumenty:
		//	lines: lista, do której są dopisywane komunikaty konwertera
		private Outcome Start(List<string> lines)
		{
			var encoding = _profile.Encoding;
			var startInfo = new ProcessStartInfo(_profile.ExePath, _arguments)
			{
				UseShellExecute = false,         // Wymagane przy przekierowaniu strumieni
				CreateNoWindow = true,           // uruchom proces w tle
				RedirectStandardInput = true,
				//Strumienie wyjściowe są czytane w osobnych wątkach - nigdy nie zapełnią się ich bufory
				//(nieczytany bufor stdout powodował "zacinanie się" wkhtmltopdf przy --log-level info)
				RedirectStandardOutput = true,
				RedirectStandardError = true,
				StandardOutputEncoding = encoding,
				StandardErrorEncoding = encoding,
			};

			_events = new BlockingCollection<OutputEvent>();
			_openStreams = 2;
			AvoidByteOrderMark();
			ToConsole($"{startInfo.FileName} {startInfo.Arguments}");
			_process = System.Diagnostics.Process.Start(startInfo);

			//.NET Framework nie ma StandardInputEncoding: zapisujemy przez własny StreamWriter (bez BOM)
			_input = new StreamWriter(_process.StandardInput.BaseStream, encoding) { NewLine = "\n", AutoFlush = true };

			StartReader(_process.StandardOutput, "stdout");
			StartReader(_process.StandardError, "stderr");

			if (_profile.ReadyPattern == null) return Outcome.Done;
			return Collect(lines, _profile.ReadyPattern, null, null);
		}

		//Zbiera komunikaty konwertera, aż linia pasuje do wzorca success lub failure, proces się zakończy,
		//albo przekroczony zostanie limit bezczynności
		//Argumenty:
		//	lines:			lista, do której są dopisywane komunikaty
		//	success:		wzorzec komunikatu oznaczającego sukces (null: sukcesem jest kompletny plik pdfFilePath)
		//	failure:		wzorzec komunikatu oznaczającego błąd (może być null)
		//	pdfFilePath:	ścieżka do oczekiwanego pliku PDF (null, gdy na niego nie czekamy)
		private Outcome Collect(List<string> lines, Regex success, Regex failure, string pdfFilePath)
		{
			var idle = Stopwatch.StartNew();		//czas od ostatniej aktywności konwertera
			TimeSpan processorTime = ProcessorTime();
			while (true)
			{
				if (_events.TryTake(out OutputEvent output, _checkMiliseconds))
				{
					idle.Restart();
					if (output.Kind == OutputKind.Line)
					{
						lines.Add(output.Text);
						ToConsole(output.Text);
						if (success != null && success.IsMatch(output.Text)) return Outcome.Done;
						if (failure != null && failure.IsMatch(output.Text)) return Outcome.Error;
					}
					else if (output.Kind == OutputKind.End && --_openStreams == 0) //proces zakończył działanie
					{
						_process.WaitForExit();
						return (success == null && pdfFilePath != null && IsCompletePdf(pdfFilePath)) ? Outcome.Done : Outcome.Exited;
					}
				}
				else //brak komunikatów: czy konwerter jeszcze pracuje?
				{
					TimeSpan current = ProcessorTime();
					if (current > processorTime)
					{
						processorTime = current;
						idle.Restart();
					}
					else if (idle.Elapsed.TotalSeconds >= _idleLimitSeconds)
					{
						ToConsole($"TIMEOUT: brak aktywności konwertera przez {_idleLimitSeconds} s");
						Kill();
						CollectRest(lines);
						return Outcome.Timeout;
					}
				}

				//Konwerter bez komunikatu o sukcesie: sukcesem jest kompletny plik PDF
				if (success == null && pdfFilePath != null && IsCompletePdf(pdfFilePath)) return Outcome.Done;
			}
		}

		//Po zatrzymaniu procesu: zbiera ostatnie komunikaty, aż oba strumienie wyjściowe zostaną zamknięte
		private void CollectRest(List<string> lines)
		{
			while (_openStreams > 0 && _events.TryTake(out OutputEvent output, 5000))
			{
				if (output.Kind == OutputKind.Line) lines.Add(output.Text);
				else if (output.Kind == OutputKind.End) _openStreams--;
			}
			_openStreams = 0;
		}

		//Tworzy opis błędu dla raportu "krok po kroku"
		private string Describe(Outcome outcome, string title, List<string> lines)
		{
			var text = new StringBuilder(title);
			if (outcome == Outcome.Exited && _process != null && _process.HasExited) text.Append($" (program exit code: {_process.ExitCode})");
			if (outcome == Outcome.Timeout) text.Append($" (brak aktywności przez {_idleLimitSeconds} s) - proces został zatrzymany");
			text.Append('.');
			if (lines.Count > 0) text.Append("\nKomunikaty konwertera:\n").Append(string.Join("\n", lines));
			return text.ToString();
		}

		//Linia polecenia dla konwertera: obie ścieżki w cudzysłowach, z "/" zamiast "\"
		//(wkhtmltopdf traktuje "\" jako znak ucieczki; Windows akceptuje oba separatory)
		private static string FormatCommand(string htmlFilePath, string pdfFilePath)
		{
			return $"\"{htmlFilePath.Replace('\\', '/')}\" \"{pdfFilePath.Replace('\\', '/')}\"";
		}

		//Czas procesora zużyty przez konwerter (do wykrywania zawieszenia)
		private TimeSpan ProcessorTime()
		{
			try
			{
				_process.Refresh();
				return _process.TotalProcessorTime;
			}
			catch (Exception) //proces już się zakończył
			{
				return TimeSpan.Zero;
			}
		}

		private void Kill()
		{
			try
			{
				_process.Kill();
			}
			catch (Exception) { } //już się zakończył lub właśnie się kończy
		}

		//Zwalnia zakończony proces (następny plik uruchomi nowy)
		private void ReleaseProcess()
		{
			try
			{
				_input?.Dispose();
			}
			catch (IOException) { }
			_input = null;
			_process?.Dispose();
			_process = null;
			_events?.Dispose();
			_events = null;
			_openStreams = 0;
		}

		//.NET Framework opakowuje standardowe wejście procesu w obiekt z Console.InputEncoding i od razu go "spłukuje":
		//gdy strona kodowa konsoli to UTF-8 (65001), do strumienia trafia znacznik BOM, przed pierwszą linią poleceń
		//(wkhtmltopdf uznałby go za część ścieżki pliku). Ta sama strona kodowa bez BOM nie zmienia działania konsoli.
		private static void AvoidByteOrderMark()
		{
			try
			{
				Encoding consoleInput = Console.InputEncoding;
				if (consoleInput.CodePage == Encoding.UTF8.CodePage && consoleInput.GetPreamble().Length > 0)
					Console.InputEncoding = new UTF8Encoding(false);
			}
			catch (Exception) { } //brak konsoli: .NET używa wtedy strony kodowej ANSI (bez BOM)
		}

		//Uruchamia wątek czytający wskazany strumień wyjściowy konwertera
		private void StartReader(StreamReader reader, string name)
		{
			var events = _events; //każdy proces ma własną kolejkę komunikatów
			var thread = new Thread(() => Read(reader, events)) { IsBackground = true, Name = name };
			thread.Start();
		}

		//Dzieli strumień wyjściowy na linie. wkhtmltopdf rysuje pasek postępu, kończąc go samym znakiem CR:
		//taki tekst jest zgłaszany jako "postęp" (tylko podtrzymuje aktywność), a nie jako linia komunikatu.
		private static void Read(StreamReader reader, BlockingCollection<OutputEvent> events)
		{
			var text = new StringBuilder();
			var buffer = new char[4096];
			bool carriageReturn = false; //ostatni znak to CR
			int count;
			try
			{
				while ((count = reader.Read(buffer, 0, buffer.Length)) > 0)
				{
					for (int i = 0; i < count; i++)
					{
						char c = buffer[i];
						if (carriageReturn)
						{
							carriageReturn = false;
							if (c == '\n')
							{
								Add(events, OutputKind.Line, text);
								continue;
							}
							Add(events, OutputKind.Progress, text);
						}

						if (c == '\r') carriageReturn = true;
						else if (c == '\n') Add(events, OutputKind.Line, text);
						else text.Append(c);
					}
					if (carriageReturn) Add(events, OutputKind.Progress, new StringBuilder()); //pasek postępu - sygnał aktywności
				}
				if (text.Length > 0) Add(events, OutputKind.Line, text);
			}
			catch (Exception) { } //strumień zamknięty
			finally
			{
				try
				{
					events.Add(new OutputEvent(OutputKind.End, null));
				}
				catch (Exception) { } //kolejka już zwolniona
			}
		}

		private static void Add(BlockingCollection<OutputEvent> events, OutputKind kind, StringBuilder text)
		{
			string line = text.ToString().TrimEnd(); //wkhtmltopdf dopełnia linie spacjami (zamazując pasek postępu)
			text.Clear();
			if (line.Length > 0 || kind == OutputKind.Progress)
			{
				try
				{
					events.Add(new OutputEvent(kind, line));
				}
				catch (Exception) { } //kolejka już zwolniona
			}
		}

		private enum OutputKind { Line, Progress, End }

		private struct OutputEvent
		{
			public OutputEvent(OutputKind kind, string text)
			{
				Kind = kind;
				Text = text;
			}
			public OutputKind Kind { get; }
			public string Text { get; }
		}

		//Pomocnicza funkcja do debugowania
		private static void ToConsole(string message)
		{
#if DEBUG
			Console.WriteLine(message);
#endif
		}
	}
}
