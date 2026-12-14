<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:tns="http://crd.gov.pl/wzor/2025/06/25/13775/" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:msxml="urn:schemas-microsoft-com:xslt" version="1.0">
				
	<xsl:output method="html" encoding="UTF-8" indent="yes"/> 
	<!-- <xsl:output method="html" encoding="UTF-8" indent="yes" version="4.01" doctype-public="-//W3C//DTD HTML 4.01//EN" doctype-system="http://www.w3.org/TR/html4/strict.dtd"/> -->
	<!-- skomentowany xsl:output z doctype xhtml powoduje inny spacing sekcji (inaczej są traktowane marginesy), dlatego zamieniłem to na DOCTYPE html (por. poniżej) -->
	
	<xsl:param name="mniejszy-PDF" select="0"/>  <!-- WYCOFANY.  (Gdy = 1, upraszczał ustawienia czcionek, by zmniejszyć rozmiar pliku PDF generowanego przez WebView2) -->	
	<xsl:param name="miejsce-na-QR" select="0"/> <!-- Opcjonalny. Ustaw na wysokość (w punktach), jezeli w nagłowku wynikowego PDF ma powstać dodatkowa przestrzeń na obraz z kodem QR -->	
	<xsl:param name="label-za-QR" select="0"/> <!-- Opcjonalny. 1, jeżeli po prawej stronie nagłówka powiększonego na kod QR (gdy miejsce-na-QR większe od 0) należy umieścić etykietę "Wprowadzono do KSeF". -->	
	<xsl:param name="bez-skryptu" select="0"/> <!-- Opcjonalny. Ustaw na 1, jeżeli ma być wygenerowany HTML bez skryptu -->	
	<xsl:param name="opisy-na-dole" select="1"/> <!-- Opcjonalny. 1, jeżeli sekcja "Dodatkowe informacje" ma się pojawić pod podsumowaniem stawek VAT -->	
	<xsl:param name="numer-KSeF"/>		<!-- Opcjonalny. tym parametrem program wywołujący może przekazać numer KSeF, przypisany do faktury -->	
	<xsl:param name="schema-krajow" select="'slownik/KodyKrajow.xsd'"/> <!-- plik ze schemą (spisem) dopuszczalnych kodów krajów - np. KodyKrajow_v10-0E.xsd. Program używa nazw krajów z elementów xsd:documentation -->
	<xsl:param name="plik-logo" select="'images/logo.html'"/> <!-- plik z logo KSeF (SVG enkodowany w Base64), 23kB  -->
	  
	<xsl:decimal-format name="PL" decimal-separator="," grouping-separator=" "/> 
	
	<xsl:variable name="wersja">1.36</xsl:variable> <!-- numer wersji tego arkusza XSLT -->
	
	<!-- 	Szablon tworzący plik HTML o układzie zbliżonym do układu pliku wizualizacji HTML tworzonych przez Aplikację Podatnika (określaną dalej jako "AP")	-->
	<!--                											Autor: ZigZak Witold Jaworski     		                                                    -->
	<!--  	             			Udostępniony na licencji CC-BY-SA (patrz. https://creativecommons.org/licenses/by-sa/4.0/)				                    -->
	
	<!-- 																	
		               						 *Arkusz używa do transformacji funkcji specyficznych dla parsera Microsoft.* 			
		 Arkusz transformacji zawiera fragment skryptu oraz style związane z obsługą atrybutów @tag, wykorzystywanych przez Invoice Viewer do edycji faktur.
		 W razie potrzeby - te dodatki można zignorować, i używać tego xslt w roli zwykłego arkusza transformacji.
		  
		 Arkusz pobiera dane z dwóch innych plików (słownik krajów [schema-krajow] i plik z logo [plik-logo]) za pomocą funkcji document(). 
		 Obsługę tej funkcji należy jawnie włączyć w .NET. Przykładowy kod przygotowujący XslCompiledTransform() do użycia tego arkusza:
		 
				xslt = new XslCompiledTransform();
				XsltSettings settings = new XsltSettings();
				XmlResolver resolver = new XmlUrlResolver();
				settings.EnableDocumentFunction = true;
				xslt.Load(FullPath(xml.InnerText), settings, resolver);
		 
		 
		*Implementacja

		Aby wprowadzić zmiany w tym arkuszu, zacznij jego analize od szablonu głównego: match="tns:Faktura".
		Znajdziesz w nim odwołania "apply-templates" do kolejnych sekcji faktury - Podmiot1, Podmiot2, Podmiot3, pozycje, podsumowanie podatku, itp. 
		- aż do końca formatowanego dokumentu XML. 
		W tych wyrażenich szablony często otrzymują ten sam element <tns:Fa>, ale są rozróżniane przez atrybut "mode". 
		Szablony dla każdego z tych przypadków "mode" (czyli w przybliżeniu - każdej z sekcji) znajdziesz poniżej szablonu tns:Faktura. Ta konwencja 
		"od ogółu do szczegółu" obowiązuje w całym arkuszu. 
		
		W każdym z szablonów sekcji fakury (będę je nazywal "szablonami 2 poziomu") znajdziesz odwołania do kolejnych szablonów, 
		formatujące szczegółowe pola lub grupy pól, np.	Wiersza, PodsumowaniaPodatku, itp. 
		Te szablony są także wyróżniane odpowiednim atrybutem "mode".
		
		W tych szczegółowych "szablonach 3 poziomu" znajduje się jedno lub więcej odwołań do szablonu match="*" z mode="Item". 
		To kluczowy szablon "najniższego poziomu", który tworzy kod HTML z danymi.
		 
		Dwoma innymi kluczowymi szablonami najniższego poziomu są: 
			szablon match="*" z mode="TableRowHeader" 
			i szablon nazwany (funkcja) name="TableRowCell"
		za pomocą których są tworzone tabele. To w wywołaniu "TableRowHeader" stosuję logikę ukrywająca kolumny dokumentu, które są zupełnie puste.
		
		Podczas dodawania nowych elementów, implementuj je w szablonach 2 lub 3 poziomu, komponując generowaną przez nie zawartość z odwołań do 
		szablonów "Item", "TableRowHeader", "TableRowCell".

		 *UWAGA: aby umożliwić użycie programu tłumaczącego, wszystkie teksty umieszczaj w:
		  - elementach xsl:text (teksty stałe) 
		  - lub w atrybucie @select elementów xsl:with-param[@name='label'] (to jeden z parametrów szablonów "Item", "TableRowHeader", "TableRowcell")
		 
		 Zmiany: 
		 (2023-11-13) WJ: 	wersja 1.01
		 					DaneKontaktowe mogą być puste! Poprawiłem szablon formatujący ten element, dodając dodatkowy warunek "[*]" (teraz jego atrybuty {match="tns:DaneKontaktowe[*]" mode="Kontrahent"})
		 					W takiej sytuacji puste elementy <DaneKontaktowe> są formatowane domyślnie - ale w związku z tym, że ich tekst to "", niczego to nie psuje.
		 (2023-12-08) WJ:	wersja 1.05
		 					Kompleksowe zmiany, związane z dodaniem wizualizacji wcześniej nie obsługiwanych pól i znalezieniem błędów w wizualizacji tworzonej przez AP. 
		 					Okazuje się, że aplikacja MF gubi się przy wyświetlaniu korekt danych kontrahentów, ignoruje znaczenie pola IDNabywcy (opisane w broszurze informacyjnej), 
		 					nie pokazuje niektórych pól (np. P_15ZK, KursWalutyZK). 
		 					Zrezygnowałem z dokładnego odtwarzania tych sekcji wg AP na rzecz prezentacji bardziej poprawnej merytorycznie.
		 					Arkusz teraz wymaga do transformacji parsera Microsoft (użyłem w wyrażeniach funkcji msxml:node-set() - to jedyna zależność)
		 (2023-12-25) WJ:	wersja 1.06
		 					Drobne zmiany związane z testami wydruku: numer faktury jako tytuł strony, dodany styl smaller40 dla mniejszej (o 40%) czcionki w podpisie tego arkusza w ostatniej linii,
		 					podzielona sekcja z pozycjami (także zamówień) na nagłówek i tabelę, aby podczas wydruku etykieta "Pozycje"/"Zamówienie" nie drukowała się na oddzielnej stronie.
		 					Uwaga: podczas wydruku z przeglądarki włącz opcję Background Graphics, aby zacieniować nagłówki tabel. Sugerowane marginesy: boczne 0.289", pionowe: 0.57"
		 (2023-12-27) WJ:	wersja 1.07
		 					Uwzględnienie pola KursWalutyZ (z wyduku AP wynika, jakby to był kurs zbiorczy dla wszystkich pozycji faktury)  
		 (2023-12-30) WJ:	wersja 1.08
		 					Poprawiona szerokość tabeli z DodatkowymOpisem (zmiana klasy szerokości z "auto" na "wide"). Poszerzona klasa kolumny Lp z 4% do 5%. 
		 					Dodana klasa CSS can-break, przypisana sekcjom z tabelami: "Dodatkoy Opis", "Pozycje", "Zamówienie". Poprawia podzał pierwszej strony w tabeli,
		 					ale kolejne dalej są "ściągane" w dół w połowie strony...
		 (2024-01-04) WJ:	wersja 1.10
		 					Dodano tabelę z wizualizacją zapisów ZaliczkaCzesciowa
		 					Poprawiono tabelę z numerami faktur zaliczkowych
		 					Dodano do tabeli Pozycje i Zamówienie kolumnę na UI_ID(Z)
		 					Dodano adnotację dla P_42_5 = 1, o konieczności wypełnienia deklaracji VAT-22
		 					Dodano dodatkowe etykiety do opisu samochodów w NowySrodekTransportu
		 					Uzupełniono formatowanie Stopka/Rejestry o kolumnę PelnaNazwa
		(2024-01-05) WJ:			Adaptacja do tłumaczenia (wszystkie frazy do elementów xsl:with-param[@name='label'] oraz xsl:text), poprawka formatowania 
							elementu Rejestry (brakowało nagłówka "BDO")	
		(2024-01-08) WJ:	wersja 1.11
							Dodane trzy opcjonalne parametry:
							- $bez-skryptu:	0/1. Gdy 1: nie umieszczaj w wynikowym HTML żadnego skryptu (bo np. wysyłasz go w wiadomości / umieszczasz w schowku - aby nie było problemów z antywirusami)
							- $mniejszy-PDF:  0/1. Gdy 1: użyj domyślnej czcionki przeglądrki, aby wynikowy PDF był mniejszy (7 razy - W PDF Edge stara się dodatkowo obrysować wszystkie czcionki, które ustawisz, co "rozdmuchuje" rozmiar wynikowego pliku)
							- $miejsce-na-QR:  liczba >=0. Dodatkowa wysokość (w pt) o która zostanie podwyższony nagłówek faktury, aby zrobic miejsce na ewentualny obraz z kodem QR00
		(2025-08-03) WJ:	wersja 1.20	Przekształcenie w arkusz do obsługi formatu FA(3)
		(2025-10-28) WJ:	wersja 1.21	Poprawka zamienionych miejscami etykiet kolumn CNZ i PKOBZ			
		(2025-11-06) WJ:	wersja 1.22 Dodana klasa can-break do sekcji tworzonej przez nagłówek faktury korygującej (szablon "tns:Fa", mode: "Korekta")
							Bez tego znacznika w tej króciutkiej sekcji(!) na wydrukach do PDF pierwsza strona dłuższych korekt się "rozjeżdżała", bo
							w wynikowym HTML ten nagłówek jest traktowany jako element obejmujący wszystkie pozostałe sekcje.
							Na wszelki wypadek dodałem także klasę can-break do sekcji tworzonej dla bloku danych załącznika (szablon dla "tns:BlokDanych")		
		(2025-11-18) WJ:	wersja 1.23	poprawki:
							- stały tekst "Kurs waluty wspólny dla wszystkich wierszy faktury" został ujęty w <xsl:text></xsl:text>, aby został przetłumaczony
							- poprawiony efekt czarnego tła faktury po włączeniu edycji na komputerze z ciemnym motywem (przypisałem "na twardo" elementowi <body> białe tło - por. początek sekcji styli)
		(2026-01-18) WJ:	wersja 1.24:
							1. Poprawki, głównie uzgodnienie części szczegółów z wizualizacją AP:
							- dodane nagłowki "Adres"
							- zmiana kolejności elementów opisu Podmiot3: (najpierw rola, a identyfikator pod nazwą)
							- dodanie parametru "opisy-na-dole", określającego położenie sekcji "Dodatkowe informacje". Domyślnie 0 (zaraz pod "Szczegóły"). Gdy "1", to pod podsymowaniem VAT
							- element LinkDoPlatnosci tworzy link.
							- W sekcji "Warunki transakcji" puste kolumny tabeli zamówień są ukrywane
							- Załącznik: stabelaryzowałem wyliczenia metadanych, przesunąłem metdadne tabeli przed tabelę.
							  Jednak pozostałe formatowania załącznika w AP pozostawiają tyle zastrzeżeń, że ich nie odtwarzam.
							- W sekcji "Płatność" ukryto pustą kolumnę z formą płatności zapłat cząstkowych
							- Dodałem do sekcji "Podmiot inny" (Podmiot3) klasę "can-break", bo w html "rozciągnęła" się do końca faktury.
							2. Gdy parametr $miejsce-na-QR = 0 - to umieszcze w nagłówku czerwony napis "wizualizacja do użytku wewnętrznego"
							3. Gdy faktur korygujących jest wiecej niż 2 - są przedstawiane w tabeli, a nie w "kafelkach" 
		(2026-02-01) WJ:	wersja 1.25:
							- W szablonie [match="tns:Podmiot2" mode="Korekta"] nagłówki "Treść korygowana" i "Treść korygująca" nie były ujęte w elementy <xsl:text></xsl:text>, i dlatego nie były przetłumaczone.
		(2026-02-11) WJ:	wersja 1.26:
							- Zmiana podstawowej czcionki z "Open Sans" na "Segoe UI", a "Monserrat" - zmapowany na "Arial".
							W efekcie $mniejszyPDF już nic nie zmienia. Pozostawiłem go wyłącznie dla zgodności z ustawieniami
							w konfiguracji programów
							- wprowadzony pomocniczy styl span.datetime, który dla elementów o parametrze $format = 'data' wyłącza zawijanie na końcu linii
							Na razie przypisany tylko do pól P_1 i P_6
		(2026-02-27) WJ:	wersja 1.27:
							- wyłączenie zawijania daty faktury korygowanej (w wersji "kafelkowej") 
							
		(2026-03-05) WJ:	wersja 1.28:
							- zmiana nazwy kolumny z "Upust" na "Rabat" (uzgodnienie z wizualizacją AP) 
		(2026-03-18) DM:	- zmiana czcionki numeru faktury z „Montserrat” na „Segoe UI”.
		(2026-03-22) WJ:	- W sekcji "Warunki transakcji" puste kolumny tabeli umów są ukrywane
		
		(2026-04-04) WJ:	wersja 1.29:
							- zmiana w szablonie nazwanym "Formatuj": wartości "Tak" i "Nie" przeniesione z xsl:value-of do xsl:text, aby mogły być przetłumaczone
							- zmiana w szablonie nazwanym "StawkaPodatku": tekstowe symbole stawek podatków przeniesione z xsl:value-of do xsl:text, aby mogły być przetłumaczone				
		(2026-04-10) WJ:	wersja 1.30:
							- zmiana w szablonie "tns:Fa" mode="Pozycje" dla wartości zbiorczej rabatu. Byla kwota -P_15 (tak było w KSeF 1.x), teraz jest P_15. 
							  (To konwencja niezgodna z kwotą rabatu w pozycjach, dlatego zmieniłem tylko znak w zapisie z "0-tns:P_15" na "0+ts:P_15". W razie czego łatwo "odkręcić")
		(2026-04-15) WJ:	wersja 1.31:
							- poprawka wyświetlania numeru EORI. Do tej pory był taki, jak w KSeF 1.x - przechowywał tylko 5 osytatnich cyfr po NIP-ie, a teraz - całość 
		(2026-05-11) DM:	wersja 1.32:	
							- poprawka literówki w tekście "Kurs waluty wspólny dla wszytkich wierszy faktury"
		(2026-05-23) WJ:	wersja 1.33
							drobne poprawki w celu większej zgodności z prezentacją z AP:
							- etykieta "Jedn." na "Miara" (FaWiersz, ZamowienieWiersz)
							- dodanie symbolu waluty do informacji o jej kursie w sekcji "Szczegóły"
		(2026-07-02) WJ:	wersja 1.34
							- przestawienie domyślnej wartości parametru: dodatkowy opis teraz pod pozycjami
							- zmiana proporcji podziału tabelki DodatkowyOpis na 25% - klucz, reszta - informacja (wprowadzona dodatkowa klasa CSS ".width-25")
							- poprawiona "edytowalność" pola z opisem płatności (gdy płatność jest "inna" - tzn. podana tekstem, a nie kodem).
		(2026-10-15) WJ:	wersja 1.35:
							- poprawiona wartość parametru podstawiającego słowo 'Zapłacono' - aby zostało uwzględnione w przekładzie.
							- wprowadzenie stylu less-important (jasnoszary) i zastosowanie dla negatywnych flag JST i GV (aby ewentualny US się nie czepiał)
		(2026-12-10) WJ:	wersja 1.36:
							- poprawiona szerokość nazwy w tabeli pozycji zamówienia (ni miała klasy width-rem)
							- poszerzona kolumna (pozycje faktury) z datą dostawy (zmiana klasy z width-II na width-III)
							- centrowanie kolumn Miara, Stawka podatku i Stan Przed w Pozycjach i pozycjach Zamówienia.
							- dodany w nagłówku tekst "Wizualizacja faktury zarejestrowanej w KSeF" i sterujący parametr label-za-QR.
							  (Ten tekst jest dodawany tylko wtedy, gdy miejsce-na-QR jest niezerowe)
	 -->
	
	<xsl:template match="/">
		<xsl:text disable-output-escaping="yes">&lt;!DOCTYPE html&gt;</xsl:text> <!-- taka dziwna metoda dodania deklaracji <!DOCTYPE html> (potrzebna do poprawnego formatowania zawartości) -->
		<html>
			<head>
    			<meta charset="utf-8"/>	
    			
    			<xsl:if test="$mniejszy-PDF = 0"> <!-- Aby Egde stworzył z tej faktury 7 razy mniejszy PDF, trzeba w miejsce Open Sans pozostawić domyślną czcionkę przeglądarki -->
            		<!-- <link href='https://fonts.googleapis.com/css?family=Open&#x2B;Sans' rel='stylesheet'/> -->
			<!-- <link href='https://fonts.googleapis.com/css?family=Montserrat' rel='stylesheet'/> --> <!-- Ta czcionka mogłaby być używana, bo służy tylko do formatowania numeru faktury. Faktura wygląda z nią lepiej. Jednak jakiś błąd w wydruku do PDF Edge powoduje, że była użyta tylko w pierwszym wygenerowanym PDF. Wszystkie kolejne nie miały w tym miejscu NICZEGO! Dlatego pomijam obydwie czcionki -->
			</xsl:if>
            	
            				
				<title>
					<xsl:call-template name="TytulDokumentu"/>
				</title>
				
				<xsl:call-template name="Style"/>
				<xsl:if test="$bez-skryptu = 0">
					<xsl:call-template name="Scripts"/>
				</xsl:if>
			</head>
			
			<xsl:apply-templates/>
			
		</html>
	</xsl:template>

	<xsl:template name="TytulDokumentu">
		  <xsl:text>Invoice </xsl:text><xsl:value-of select="//tns:P_2"></xsl:value-of>
   	</xsl:template>

	<xsl:template name="Style">
		<!-- <xsl:if test="$mniejszy-PDF = 1"> --> <!-- Czcionka dla numeru faktury przy eksporcie: w wyniku błędu w wydruku do PDF w Edge, *STOSUJ TYLKO LOKALNE* -->
			<style type="text/css"><![CDATA[
				@font-face
				{
					font-family: Montserrat;
					src: local("Arial"); /*Jakby coś nie działało - wpisz "Arial" */
				}			
			]]></style>
		<!-- </xsl:if> -->
		<style type="text/css"><![CDATA[
            html{font-size:22px;}
	    body{background-color:white;} /* bez tego przy edycji na komputerze z ciemnym motywem całe tło zmienia się na czarne */
            /* tr,td,th,thead,tfoot,td div{page-break-inside:avoid;} */ /* Skomentowane 2023-12-30: te deklaracje wydają się niepotrzebne do wydruku - kluczowe jest ustawienie page-break-inside dla div sekcji  */
            tr{page-break-inside:avoid;}   
            table{border-collapse:collapse;}
            thead{display:table-header-group;}
            tfoot{display:table-row-group;}
	    
            .keep-together{page-break-inside:avoid;}
            .break-before{page-break-before:always;}
            .break-after{page-break-after:always;}
            .to-right{float:right;}
            .to-right--with-margin{margin-left:.5rem;width:100%;}
            .to-left{float:left;}
            .to-left--with-margin{margin-right:.5rem;width:100%;}
            .main-header{width:100%;}
            .ksef-title{font-family:"Segoe UI";font-weight:600;line-height:21px;font-size:1rem;color:#343a40;}
            .ksef-title-wrapper{width:50%;float:left;}
            .ksef-title--bold{font-weight:700;}
            .ksef-title--red{color:#dc0032;}
            .header-info{float:right;width:100%;}
            .header-info-wrapper{width:50%;float:right;}
            .header-info .label-data-info{color:#343a40;display:block;text-align:right;float:left;width:100%;}
            .header-info .label-data-info--value{font-family:"Segoe UI" ;font-weight:400;font-size:.625rem;line-height:18px;}
            .header-info .label-data-info--value2{font-family:"Segoe UI";font-weight:700;font-size:1.33rem;line-height:35px;overflow-wrap:break-word;word-wrap:break-word;hyphens:auto;white-space:normal;}
            .header-info .label-data-info--name{font-family:"Segoe UI" ;font-weight:600;font-size:.625rem;margin-right:.1rem;}
            .header-title{float:left;width:100%;}
            .header-title--label{font-family:"Segoe UI";font-weight:700;font-size:1.125rem;line-height:24px;margin-bottom:.9rem;margin-top:.9rem;display:block;}
            .section-data {width:100%;float:left; page-break-inside:avoid;} /* ! */
            .section-data--margin-top{margin-top:.5rem;}
            .section-data__header{width:100%;display:block;}
            .section-data__header--h1{font-family:"Segoe UI" ;font-weight:700;font-size:.75rem;line-height:15px;margin:.5rem 0;float:left;}
            .section-data__header--table{font-family:"Segoe UI" ;font-weight:600;font-size:.562rem;margin:.5rem 0;}
            .section-data__wrapper-left{width:50%;float:left;padding-right:.5rem;box-sizing:border-box;}
            .section-data__wrapper-right{width:50%;float:right;padding-right:.5rem;box-sizing:border-box;}
            .section-data .label-data-info{color:#343a40;display:block;text-align:left;line-height:16px;}
            .section-data .label-data-info--inline{display:inline;}
            .section-data .label-data-info--header{font-family:"Segoe UI" ;font-weight:700;font-size:.562rem;line-height:16px;}
            .section-data .label-data-info--single{font-family:"Segoe UI" ;font-weight:400;font-size:.625rem;line-height:18px;}
            .section-data .label-data-info--half{width:50%;float:left;padding-right:20px;box-sizing:border-box;}
            .section-data .label-data-info--half:nth-child(even){float:right;}
            .section-data .label-data-info--right{margin-top:.5rem;float:right;}
            .section-data .label-data-info--vertical-space{margin-top:.6rem;margin-bottom:.1rem;}
            .section-data .label-data-info--bottom-space{margin-bottom:.1rem;}
            .section-data .label-data-info--name{font-family:"Segoe UI" ;font-weight:600;font-size:.562rem;margin-right:.1rem;}
            .section-data .label-data-info--name2{font-family:"Segoe UI" ;font-weight:700;font-size:.75rem;margin-right:.1rem;}
            .section-data .label-data-info--value{font-family:"Segoe UI" ;font-weight:400;font-size:.562rem;overflow-wrap:break-word;word-wrap:break-word;hyphens:auto;white-space:normal;}
            .section-data .label-data-info--value2{font-family:"Segoe UI" ;font-weight:400;font-size:.75rem;overflow-wrap:break-word;hyphens:auto;white-space:normal;}
            .section-data .label-data-info--italic{font-family:"Segoe UI" ;font-weight:400;font-size:.562rem;font-style:italic;}
            .section-data .less-important {color:#C0C0C0;} /* informacje dopisane dla zgodności z wizualizacją AP ("aby US się nie czepiał") nanoszę mniej widocznym kolorem */
            .section-data .less-important .label-data-info--name {font-weight:normal;}

            .line-basic{width:100%;margin-top:.9rem;margin-bottom:.5rem;float:left;border:none;height:1px;background-color:#bababa;}
            .table-basic{margin-top:.5rem;border-collapse:collapse;border-spacing:0;table-layout:fixed;width:100%;}
            .table-basic__blank_row{height:1.1rem !important;background-color:#fff;}
            .table-basic--large-margin{margin-top:1.1rem;}
            .table-basic--no-margin{margin-top:0;}
            .table-basic--auto{width:auto;}
            .table-basic--wide{width:100%;}
            .table-basic__header-border{border-bottom:2px solid #343a40;}
            .table-basic__header{border:1px solid #bababa;padding:8px;text-align:left;background-color:#f6f7fa;font-family:"Segoe UI" ;font-style:normal;font-weight:600;font-size:.5rem;line-height:12px;}
            .table-basic__header--lp{width:5%;}
            .table-basic__header--medium-size{min-width:300px;}
            .table-basic__header--small-txt{text-align:left;font-family:"Segoe UI" ;font-style:normal;font-weight:400;font-size:.5rem;line-height:12px;display:block;}
            .table-basic__header--nowrap{white-space:nowrap;}
            .table-basic__cell{border:1px solid #bababa;padding:8px;text-align:left;font-family:"Segoe UI" ;font-style:normal;font-weight:400;font-size:.5rem;line-height:15px;overflow-wrap:break-word;word-wrap:break-word;hyphens:auto;white-space:normal;}
            .table-basic__cell--to-right{text-align:right;}
            .table-basic__cell--to-center{text-align:center;}
            
            /* szerokości, przypisywane kolumnom pozycji i zamówień (por. szablony "Pozycje" i "Zamowienia"*/
            .width-I{width: 3%; }
            .width-II{width: 5%; }
        	.width-III{width: 8%; }
        	.width-IV{width: 9%;}
        	.width-rem{width: 35%;} /* używaj tego pola dla kolumny zajmującej najszerszą część tabeli (nazwę) */
        	.width-25{width: 25%;} /* uzywany w Dodatkowy Opis*/
        	
        	.can-break {page-break-inside:auto;} /* w niektórych sekcjach należy dopuścić podział stron. */
        	
        	/* style związane z załącznikiem */
        	tfoot .table-basic__cell {border:none; font-weight:800;} /* wiersz sumy u dołu tabeli */
        	.section-data--text {margin-top:9px;margin-bottom:9px;}
        	.section-data .text-paragraph{font-family:"Segoe UI" ;font-weight:400;font-size:.562rem;line-height:0.9rem;margin-bottom:5px;margin-top:0;}
        	        	
        	/* dodatkowy styl podpisu konwertera:*/
			.smaller40 {font-size:40% !important;}
			/* dodatkowe modyfikatory "disclaimera" w nagłówku */
			.disclaimer{color:crimson; font-style:italic;}
			/* dodatkowe modyfikatory tekstu "Wizaulizacja faktury zarejestrowanej w KSeF" w nagłówku */
			.in-ksef-statement{color:gray; font-style:italic; padding-top:20pt;}			
			/* wykluczenie zawijania dat: */
			span.datetime {white-space: nowrap;}
		
        	/* style związane z edycją: */  
        	[contenteditable] {background-color: lightcyan; border-radius: 2px; border: 1px solid gray;} /* oznaczenie edytowalnych pól faktury */     	
        	#error {background-color: pink; border: 2px solid red; border-radius: 4px; scroll-margin-top:8em;} /* oznaczenie wskazanego obszaru jako błędny (element o id="error")*/
        	span#error {border-radius: 2px;} /* mniejszy promień zaokrąglenia oznaczenia błędu dla pojedynczych linii tak, aby był zgodny z ramkami ich pól edycji */
		]]></style>
	</xsl:template>
	
	<xsl:template name="Scripts">
		<script type="text/javascript">
			<xsl:text>// </xsl:text>
			<xsl:comment>
			<xsl:text disable-output-escaping="yes"><![CDATA[	
			
				//Funkcja wywoływana, gdy zmieniła się zawartość któregoś z pól edycji (pole jest w e.target)
				function onChange(e) 
				{  
					str = 'id:' + e.target.id + ':' + e.target.innerHTML;
					window.chrome.webview.postMessage(str); 
				}
				
				//Wywoływana po załadowaniu: jeżeli strona zawiera element z id="error", pokazuje go
				function showErrorElement()
				{
					elm = document.getElementById('error');
					if(elm != null)
					{
						elm.scrollIntoView({ behavior: "auto", block: "start", inline: "nearest" }); //Odstępem od góry steruje wartość scroll-margin-top w stylu #error
					}
				}
				
				//Inicjalizuje skrypty w dokumencie
				function initialize()
				{
					document.body.addEventListener('input', onChange);
					window.setTimeout(showErrorElement, 500); //po 0.5 sekundy ustaw stronę na ewentualny element o id="error" 
															  //Gdy wywoływałem w ty miejscu showErrorElement(), to potem strona "wracała" do góry 
															  //stąd musiałem jej wywołanie opóźnić o 0.5s.
				}					
			// ]]></xsl:text>
			</xsl:comment>
		</script>
	</xsl:template>
	
	<xsl:template match="tns:Faktura">
		<body>
			<xsl:if test="$bez-skryptu = 0">
				<xsl:attribute name="onload">initialize()</xsl:attribute>
			</xsl:if>
			
			<!-- nagłówek, wraz z ewentualną częścią informacji o korekcie -->
			<xsl:apply-templates select="tns:Fa" mode="Naglowek"/>
			<xsl:apply-templates select="tns:Fa[starts-with(tns:RodzajFaktury,'KOR')]" mode="Korekta"/>
			
			<!-- wyszukanie ew. Podmiot2 po korekcie i zapamiętanie w pomocniczej zmiennej -->
			<xsl:variable name="KorygowanyPodmiot2">
				<xsl:choose>
					<xsl:when test="tns:Podmiot2/tns:IDNabywcy">
						<xsl:copy-of select="tns:Fa/tns:Podmiot2K[tns:IDNabywcy = //tns:Podmiot2/tns:IDNabywcy]"/>
					</xsl:when>
					<xsl:otherwise> <!-- Jeżeli brak powiązania po IDNabywcy: pierwszy Podmiot2K bez tego ID -->
						<xsl:copy-of select="tns:Fa/tns:Podmiot2K[not(tns:IDNabywcy)][1]"/>
					</xsl:otherwise>
				</xsl:choose>				
			</xsl:variable>
			
			<!-- formatowanie sekcji Podmiot1, Podmiot2, wraz z ewentualnymi korektami: -->
			<xsl:choose>
				<xsl:when test="tns:Fa/tns:Podmiot1K or msxml:node-set($KorygowanyPodmiot2)/*"> <!-- Sprzedawca i Nabywca w oddzielnych sekcjach, gdy choć jeden z nich korygowany: -->
					<xsl:apply-templates select="tns:Podmiot1" mode="Korekta"/> 
					<xsl:apply-templates select="tns:Podmiot2" mode="Korekta">
						<xsl:with-param name="Korygowany" select="$KorygowanyPodmiot2"/>
					</xsl:apply-templates> 
				</xsl:when>
				<xsl:otherwise> <!-- lub w jednej sekcji, gdy nie są korygowane: -->
					<xsl:apply-templates select="." mode="SprzedawcaNabywca"/> 
				</xsl:otherwise>
			</xsl:choose>
			
			<xsl:apply-templates select="tns:Podmiot3"/>
			<xsl:apply-templates select="tns:PodmiotUpowazniony"/>
			<xsl:apply-templates select="tns:Fa" mode="Szczegoly"/>
			<xsl:apply-templates select="tns:Fa[tns:ZaliczkaCzesciowa]" mode="ZaliczkaCzesciowa"/>
			<xsl:apply-templates select="tns:Fa[tns:FakturaZaliczkowa]" mode="FakturyZaliczkowe"/>
			<xsl:if test="$opisy-na-dole = 0">
				<xsl:apply-templates select="tns:Fa[tns:DodatkowyOpis]" mode="DodatkowyOpis"/>
			</xsl:if>
			<xsl:apply-templates select="tns:Fa[tns:FaWiersz | tns:OkresFaKorygowanej]" mode="Pozycje"/>
			<xsl:apply-templates select="tns:Fa/tns:Zamowienie"/>
			<xsl:apply-templates select="tns:Fa[count(*[starts-with(local-name(),'P_13')]) != 0]" mode="PodsumwaniePodatku"/>
			<xsl:if test="$opisy-na-dole = 1">
				<xsl:apply-templates select="tns:Fa[tns:DodatkowyOpis]" mode="DodatkowyOpis"/>
			</xsl:if>
			<xsl:apply-templates select="tns:Fa/tns:Adnotacje"/>
			<xsl:apply-templates select="tns:Fa/tns:Rozliczenie" mode="Rozliczenie"/>
			<xsl:apply-templates select="tns:Fa/tns:Platnosc" mode="Ogolne"/>
			<xsl:apply-templates select="tns:Fa/tns:Platnosc[tns:ZaplataCzesciowa|tns:TerminPlatnosci]" mode="Szczegoly"/>			
			<xsl:apply-templates select="tns:Fa/tns:Platnosc[tns:RachunekBankowy|tns:RachunekBankowyFaktora]" mode="Rachunki"/>			
			<xsl:apply-templates select="tns:Fa/tns:Platnosc[tns:LinkDoPlatnosci|tns:IPKSeF]" mode="ReferencjeKSeF"/>			 <!-- *FA(3) -->
			<xsl:apply-templates select="tns:Fa/tns:Platnosc/tns:Skonto"/>	
			<xsl:apply-templates select="tns:Fa/tns:WarunkiTransakcji"/>		 
			<xsl:apply-templates select="tns:Fa/tns:WarunkiTransakcji/tns:Transport"/>		 
			<xsl:apply-templates select="tns:Fa[tns:WZ]" mode="WZ"/>			
			<xsl:apply-templates select="tns:Stopka[tns:Rejestry]" mode="Rejestry"/>			
			<xsl:apply-templates select="tns:Stopka[tns:Informacje]" mode="Pozostale"/> 			
			<xsl:apply-templates select="tns:Zalacznik"/>
			<xsl:apply-templates select="." mode="RefKoncowe"/>
		</body>	
	</xsl:template>
	
	<xsl:template match="tns:Fa" mode="Naglowek">
	<div class="main-header">
	        <div class="ksef-title-wrapper">
	        	<xsl:if test="$miejsce-na-QR != 0">
					<xsl:attribute name="style"><xsl:value-of select="concat('height: ', $miejsce-na-QR, 'pt;')"/></xsl:attribute>
				</xsl:if>
	        	
	            <img alt="logo">
	            	<xsl:attribute name="height"><xsl:value-of select="document($plik-logo)//img/@height"/></xsl:attribute>
	            	<xsl:attribute name="src"><xsl:value-of select="document($plik-logo)//img/@src"/></xsl:attribute>
	            </img>
	            
	            <xsl:if test="$miejsce-na-QR = 0">
					<span class="section-data__header section-data__header--h1 disclaimer"><xsl:text>Visualization for internal use</xsl:text></span>
				</xsl:if>
	        </div>	
       		<div class="header-info-wrapper">
			<xsl:if test="$miejsce-na-QR != 0">
				<xsl:attribute name="style"><xsl:value-of select="concat('height: ', $miejsce-na-QR, 'pt;')"/></xsl:attribute>
			</xsl:if>
			<div class="header-info">
                    
	                    <xsl:apply-templates select="tns:P_2" mode="Item">
							<xsl:with-param name="value"><xsl:text>Invoice number</xsl:text></xsl:with-param>							    	
		    			</xsl:apply-templates>
	
	                    <xsl:apply-templates select="tns:P_2" mode="Item">
							<xsl:with-param name="tooltip" select="'Kolejny numer faktury, nadany w ramach jednej lub więcej serii, który w sposób jednoznaczny identyfikuje fakturę'"/>	    	
							<xsl:with-param name="class_suffix" select="'2'"/>	    	
		    			</xsl:apply-templates>
	
	                    <xsl:apply-templates select="tns:RodzajFaktury" mode="Item">
							<xsl:with-param name="value">
									<xsl:choose>
										<xsl:when test="tns:RodzajFaktury = 'VAT'">
											<xsl:text>VAT invoice</xsl:text>
										</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'KOR'">
						                  <xsl:choose>
						                    <xsl:when test="tns:OkresFaKorygowanej">
						                      <xsl:text>Corrective (discount) invoice</xsl:text>
						                    </xsl:when>
						                    <xsl:otherwise>
						                      <xsl:text>Corrective invoice</xsl:text>
						                    </xsl:otherwise>
						                  </xsl:choose>
										</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'ZAL'">
											<xsl:text>Prepayment invoice</xsl:text>
										</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'ROZ'">
											<xsl:text>Settlement invoice</xsl:text>		
										</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'UPR'">
											<xsl:text>Simplified invoice</xsl:text>		
										</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'KOR_ZAL'">
											<xsl:text>Correction of prepayment invoice</xsl:text>		
										</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'KOR_ROZ'">
											<xsl:text>Correction of settlement invoice</xsl:text>		
										</xsl:when>
									</xsl:choose>
							</xsl:with-param>	                    
							<xsl:with-param name="tooltip">
									<xsl:choose>
										<xsl:when test="tns:RodzajFaktury = 'VAT'">Zwykła faktura VAT</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'ZAL'">Faktura dokumentująca otrzymanie zapłaty lub jej części przed dokonaniem czynności oraz faktura wystawiona w związku z art. 106f ust. 4 ustawy</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'ROZ'">Ten rodzaj faktury służy do rozliczania wystawionych wcześniej faktur zaliczkowych (por. art. 106f ust. 3 ustawy)</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'UPR'">Faktura, o której mowa w art. 106e ust. 5 pkt 3 ustawy</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'KOR_ZAL'">Faktura korygująca fakturę dokumentującą otrzymanie zapłaty lub jej części przed dokonaniem czynności oraz fakturę wystawioną w związku z art. 106f ust. 4 ustawy</xsl:when>
										<xsl:when test="tns:RodzajFaktury = 'KOR_ROZ'">Faktura korygująca fakturę wystawioną w związku z art. 106f ust. 3 ustawy'"</xsl:when>
									</xsl:choose>                          
							</xsl:with-param>	    	
		    			</xsl:apply-templates>
                        
						<xsl:if test="$numer-KSeF">
		                    <xsl:apply-templates select="tns:P_2" mode="Item">
								<xsl:with-param name="put-id" select="false()"/>	    	
								<xsl:with-param name="label" select="'KSeF number: '"/>	    	
								<xsl:with-param name="value" select="$numer-KSeF"/>	    	
			    			</xsl:apply-templates>						
						</xsl:if>

			</div>
			<!-- this text is in header-info-wrapper -->
			<xsl:if test="$miejsce-na-QR != 0 and $label-za-QR = 1">
				<span class="section-data__header section-data__header--h1 in-ksef-statement"><xsl:text>Visualization of the KSeF-registered invoice</xsl:text></span>
			</xsl:if>		    
		</div>			
	</div> 	
	</xsl:template>
	
	<xsl:template match="tns:Fa[starts-with(tns:RodzajFaktury,'KOR')]" mode="Korekta">
        <div class="section-data can-break">
			<xsl:call-template name="HR"/>
	        <div class="section-data__wrapper-left">
	            	<span class="section-data__header section-data__header--h1"><xsl:text>Corrective invoice details</xsl:text></span>

	                <xsl:apply-templates select="tns:NrFaKorygowany" mode="Item">
						<xsl:with-param name="label" select="'Invoice correct number: '"/>	    	
	    			</xsl:apply-templates>

		            <xsl:apply-templates select="tns:PrzyczynaKorekty" mode="Item">
						<xsl:with-param name="label" select="'Correction reason: '"/>	    	
	    			</xsl:apply-templates>
	    			
   					<xsl:apply-templates select="tns:TypKorekty" mode="Item">
						<xsl:with-param name="label" select="'Effective date type: '"/>	    	
						<xsl:with-param name="tooltip" select="'Typ skutku korekty w ewidencji dla podatku od towarów i usług'"/>	 
						<xsl:with-param name="value">
	                    	<xsl:choose>
								<xsl:when test="tns:TypKorekty = '1'">
									<xsl:text>Effective on the corrected invoice booking date</xsl:text>
								</xsl:when>
								<xsl:when test="tns:TypKorekty = '2'">
									<xsl:text>Effective on the corrective invoice issue date</xsl:text>
								</xsl:when>
								<xsl:when test="tns:TypKorekty = '3'">
									<xsl:text>Effective on a different date than the corrected invoice date</xsl:text>
								</xsl:when>
							</xsl:choose>
						</xsl:with-param>	    	
				    </xsl:apply-templates>
				    
				    <!-- Poniższe dwa pola "*ZK" NIE występują w Aplikacji Podatnika: -->
			   		<xsl:apply-templates select="tns:P_15ZK" mode="Item">
						<xsl:with-param name="label" select="'Payment before correction: '"/>
						<xsl:with-param name="format" select="'kwota'"/>
						<xsl:with-param name="tooltip">W przypadku korekt faktur zaliczkowych, kwota zapłaty przed korektą. W przypadku korekt faktur, o których mowa w art. 106f ust. 3 ustawy, kwota pozostała do zapłaty przed korektą</xsl:with-param>	   
			  		</xsl:apply-templates>
			  		
			   		<xsl:apply-templates select="tns:KursWalutyZK" mode="Item">
						<xsl:with-param name="label" select="'Exchange rate: '"/>
						<xsl:with-param name="format" select="'kwota'"/>	
						<xsl:with-param name="tooltip">Kurs waluty stosowany do wyliczenia kwoty podatku w przypadkach, o których mowa w Dziale VI ustawy przed korektą</xsl:with-param>   
			  		</xsl:apply-templates>	
	        </div>
			
			
	        <div class="section-data__wrapper-right">
				<xsl:if test="not(tns:DaneFaKorygowanej[2])">
					<xsl:apply-templates select="tns:DaneFaKorygowanej" mode="Block"/>
	    		</xsl:if>
	        </div>
        </div>		
        
		<xsl:if test="tns:DaneFaKorygowanej[2]">
	        <div class="section-data">
				<xsl:call-template name="HR"/>
				<xsl:choose>
					<xsl:when test="tns:DaneFaKorygowanej[3]"> <!-- 3 lub więcej referencji: pokaż w tabelce -->
						<span class="section-data__header section-data__header--h1"><xsl:text>Corrected invoices</xsl:text></span>
	                <table class="table-basic table-basic--wide">
	                    <thead>
	                        <tr>
				                <th class="table-basic__header"><xsl:text>Issue date</xsl:text></th>
				                <th class="table-basic__header"><xsl:text>Invoice number</xsl:text></th>
								<th class="table-basic__header"><xsl:text>KSeF Number</xsl:text></th>                        				  
	                        </tr>
	                    </thead>
	                    <tbody>
							<xsl:apply-templates select="tns:DaneFaKorygowanej" mode="Row"/>
	                    </tbody>
	                </table>
						
					</xsl:when>
					<xsl:otherwise> <!-- dwie faktury korygowane: ustaw je "kafelkowo" -->
				        <div class="section-data__wrapper-left">			
		    				<xsl:apply-templates select="tns:DaneFaKorygowanej[(position() mod 2) = 1]" mode="Block"/>
		    			</div>
				        <div class="section-data__wrapper-right">			
		    				<xsl:apply-templates select="tns:DaneFaKorygowanej[(position() mod 2) != 1]" mode="Block"/>
		    			</div>
    				</xsl:otherwise>
    			</xsl:choose>
    		</div>
    	</xsl:if>        
	</xsl:template>
	
	<xsl:template match="tns:DaneFaKorygowanej" mode="Block">
    	<span class="section-data__header section-data__header--h1"> <xsl:apply-templates select="@tag" mode="id"/>
    		<xsl:text>Corrected invoice </xsl:text>
    		<xsl:if test="../tns:DaneFaKorygowanej[2]">
    			<xsl:value-of select="count(preceding-sibling::tns:DaneFaKorygowanej) + 1"/>
    		</xsl:if>
    	</span>
              
		<xsl:apply-templates select="tns:DataWystFaKorygowanej" mode="Item">
			<xsl:with-param name="label" select="'Corrected invoice date '"/>	   
			<xsl:with-param name="format" select="'data'"/>			
		</xsl:apply-templates>
              
		<xsl:apply-templates select="tns:NrFaKorygowanej" mode="Item">
			<xsl:with-param name="label" select="'Corrected invoice number: '"/>	    	
		</xsl:apply-templates>
             
		<xsl:apply-templates select="tns:NrKSeFFaKorygowanej" mode="Item">
			<xsl:with-param name="label" select="'Corrected invoice KSeF number: '"/>	    	
		</xsl:apply-templates>
	</xsl:template>
	
	<xsl:template match="tns:DaneFaKorygowanej" mode="Row">
		<tr> <xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'DataWystFaKorygowanej'"/>
			</xsl:call-template>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'NrFaKorygowanej'"/>
			</xsl:call-template>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'NrFaKorygowanej'"/>
				<xsl:with-param name="value"><xsl:value-of select="tns:NrKSeFFaKorygowanej"/><xsl:call-template name="NBSP"/></xsl:with-param>
			</xsl:call-template>
		</tr>
	</xsl:template>
		
	<xsl:template match="tns:Faktura" mode="SprzedawcaNabywca">
		<div class="section-data">
			<xsl:call-template name="HR"/>
	        <div class="section-data__wrapper-left"> 
	        	<xsl:apply-templates select="tns:Podmiot1/@tag" mode="id"/> 
				<span class="section-data__header section-data__header--h1"><xsl:text>Seller</xsl:text></span>
				<xsl:apply-templates select="tns:Podmiot1/tns:NrEORI"/>				
				<xsl:apply-templates select="tns:Podmiot1/tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:Podmiot1/tns:Adres" mode="Adres"/>
				<xsl:apply-templates select="tns:Podmiot1/tns:AdresKoresp" mode="Adres"/>
				<xsl:apply-templates select="tns:Podmiot1/tns:DaneKontaktowe" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:Podmiot1/tns:StatusInfoPodatnika" mode="Kontrahent"/>
				
	        </div>
	        <div class="section-data__wrapper-right"> <xsl:apply-templates select="tns:Podmiot2/@tag" mode="id"/>
				<span class="section-data__header section-data__header--h1"><xsl:text>Buyer</xsl:text></span>
				<xsl:apply-templates select="tns:Podmiot2/tns:IDNabywcy" mode="Kontrahent"/>  <!-- na wypadek, gdyby Podmiot2 zawierał numer nie pasujący do żadnego IDNabywcy z sekcji Podmiot2K -->
				<xsl:apply-templates select="tns:Podmiot2/tns:NrEORI"/>
				<xsl:apply-templates select="tns:Podmiot2/tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:Podmiot2/tns:Adres" mode="Adres"/>
				<xsl:apply-templates select="tns:Podmiot2/tns:AdresKoresp" mode="Adres"/>
				<xsl:apply-templates select="tns:Podmiot2/tns:DaneKontaktowe" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:Podmiot2/tns:NrKlienta" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:Podmiot2/tns:GV" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:Podmiot2/tns:JST" mode="Kontrahent"/>
	        </div>	
		</div>	
	</xsl:template>

	<xsl:template match="tns:Podmiot3">
		<div class="section-data can-break">  	<xsl:if test="not(tns:IDNabywcy)">	<xsl:apply-templates select="@tag" mode="id"/> 	</xsl:if>
			<xsl:variable name="IDNabywcy" select="tns:IDNabywcy"/>

			<xsl:call-template name="HR"/>
			<span class="section-data__header section-data__header--h1">
	    		<xsl:text>Third party </xsl:text>
	    		<xsl:if test="../tns:Podmiot3[2]">
	    			<xsl:value-of select="count(preceding-sibling::tns:Podmiot3) + 1"/>
	    		</xsl:if>
			</span> 
	 
			<xsl:choose>
				<xsl:when test="../tns:Fa/tns:Podmiot2K[tns:IDNabywcy = $IDNabywcy]">
					<div class="section-data">
				        <div class="section-data__wrapper-left"> <xsl:apply-templates select="../tns:Fa/tns:Podmiot2K[tns:IDNabywcy = $IDNabywcy]/@tag" mode="id"/>
							<span class="label-data-info label-data-info--vertical-space">
							    <span class="label-data-info--header"><xsl:text>Before</xsl:text></span> 
							</span>
							<xsl:apply-templates select="../tns:Fa/tns:Podmiot2K[tns:IDNabywcy = $IDNabywcy]/tns:IDNabywcy" mode="Kontrahent"/>
							<xsl:apply-templates select="../tns:Fa/tns:Podmiot2K[tns:IDNabywcy = $IDNabywcy]/tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
							<xsl:apply-templates select="../tns:Fa/tns:Podmiot2K[tns:IDNabywcy = $IDNabywcy]/tns:Adres" mode="Adres"/>
				        </div>
				        
				        <div class="section-data__wrapper-right"> <xsl:apply-templates select="@tag" mode="id"/>
							<span class="label-data-info label-data-info--vertical-space">
							    <span class="label-data-info--header"><xsl:text>After</xsl:text></span>
							</span>
							<xsl:apply-templates select="tns:IDNabywcy" mode="Kontrahent"/>							
							<xsl:apply-templates select="tns:NrEORI"/>
							<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:Adres" mode="Adres"/>
							<xsl:apply-templates select="tns:AdresKoresp" mode="Adres"/>
							<xsl:apply-templates select="tns:DaneKontaktowe" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:NrKlienta" mode="Kontrahent"/>
							<!-- w zależnośći od tego, co wystąpi, poniższe dwa szablony "wyłapią" albo kod standardowej roli, albo opis roli niestandardowej -->
							<xsl:apply-templates select="tns:Rola" mode="Kontrahent"/>
						    <xsl:apply-templates select="tns:OpisRoli" mode="Item">
								<xsl:with-param name="label" select="'Role: '"/>	    	
						    </xsl:apply-templates>	
							<xsl:apply-templates select="tns:Udzial" mode="Item">
									<xsl:with-param name="label" select="'Share: '"/>
									<xsl:with-param name="format" select="'procent'"/>
							</xsl:apply-templates>			    			
				        </div>
					</div>
				</xsl:when>
				<xsl:otherwise> <!-- Nie korygujemy Podmiotu innego -->
			        <div class="section-data__wrapper-left"> 
						<xsl:apply-templates select="tns:IDNabywcy" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:NrEORI"/>				
						<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
						<!-- w zależnośći od tego, co wystąpi, poniższe dwa szablony "wyłapią" albo kod standardowej roli, albo opis roli niestandardowej -->
						<xsl:apply-templates select="tns:Rola" mode="Kontrahent"/>
					    <xsl:apply-templates select="tns:OpisRoli" mode="Item">
							<xsl:with-param name="label" select="'Role: '"/>	    	
					    </xsl:apply-templates>	
						<xsl:apply-templates select="tns:Udzial" mode="Item">
								<xsl:with-param name="label" select="'Share: '"/>
								<xsl:with-param name="format" select="'procent'"/>
						</xsl:apply-templates>			    			
			        </div>
			        
			        <div class="section-data__wrapper-right">
						<xsl:apply-templates select="tns:Adres" mode="Adres"/>
						<xsl:apply-templates select="tns:AdresKoresp" mode="Adres"/>
						<xsl:apply-templates select="tns:DaneKontaktowe" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:NrKlienta" mode="Kontrahent"/>
			        </div>
					</xsl:otherwise>
			</xsl:choose>	
		</div>	
		
	</xsl:template>
	
	<xsl:template match="tns:Podmiot1" mode="Korekta">
		<div class="section-data">
			<xsl:call-template name="HR"/>
			<span class="section-data__header section-data__header--h1"><xsl:text>Seller</xsl:text></span> 
			<xsl:choose>
				<xsl:when test="../tns:Fa/tns:Podmiot1K">
					<div class="section-data">
				        <div class="section-data__wrapper-left"> <xsl:apply-templates select="../tns:Fa/tns:Podmiot1K/@tag" mode="id"/>
							<span class="label-data-info label-data-info--vertical-space">
							    <span class="label-data-info--header"><xsl:text>Before</xsl:text></span> 
							</span>
							<xsl:apply-templates select="../tns:Fa/tns:Podmiot1K/tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
							<xsl:apply-templates select="../tns:Fa/tns:Podmiot1K/tns:Adres" mode="Adres"/>
				        </div>
				        
				        <div class="section-data__wrapper-right"> <xsl:apply-templates select="@tag" mode="id"/>
							<span class="label-data-info label-data-info--vertical-space">
							    <span class="label-data-info--header"><xsl:text>After</xsl:text></span>
							</span>
							<xsl:apply-templates select="tns:NrEORI"/>
							<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:Adres" mode="Adres"/>
							<xsl:apply-templates select="tns:AdresKoresp" mode="Adres"/>
							<xsl:apply-templates select="tns:DaneKontaktowe" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:StatusInfoPodatnika" mode="Kontrahent"/>
				        </div>
					</div>
				</xsl:when>
				<xsl:otherwise> <!-- Nie korygujemy Sprzedawcy -->
			        <div class="section-data__wrapper-left"> <xsl:apply-templates select="@tag" mode="id"/>
		
						<xsl:apply-templates select="tns:NrEORI"/>
						<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:Adres" mode="Adres"/>
						<xsl:apply-templates select="tns:AdresKoresp" mode="Adres"/>
						<xsl:apply-templates select="tns:DaneKontaktowe" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:StatusInfoPodatnika" mode="Kontrahent"/>
			        </div>
				</xsl:otherwise>
			</xsl:choose>	
		</div>	
	
	</xsl:template>	

	<xsl:template match="tns:Podmiot2" mode="Korekta">
	<xsl:param name="Korygowany"/>
		<div class="section-data">
			<xsl:call-template name="HR"/>
			<span class="section-data__header section-data__header--h1"><xsl:text>Buyer</xsl:text></span>
			<xsl:choose>
				<xsl:when test="msxml:node-set($Korygowany)/*">
					<div class="section-data">
				        <div class="section-data__wrapper-left"> <xsl:apply-templates select="msxml:node-set($Korygowany)/tns:Podmiot2K/@tag" mode="id"/>
							<span class="label-data-info label-data-info--vertical-space">
							    <span class="label-data-info--header"><xsl:text>Before</xsl:text></span> 
							</span>
							<xsl:apply-templates select="msxml:node-set($Korygowany)/tns:Podmiot2K/tns:IDNabywcy" mode="Kontrahent"/>
							<xsl:apply-templates select="msxml:node-set($Korygowany)/tns:Podmiot2K/tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
							<xsl:apply-templates select="msxml:node-set($Korygowany)/tns:Podmiot2K/tns:Adres" mode="Adres"/>
				        </div>
				        
				        <div class="section-data__wrapper-right"> <xsl:apply-templates select="@tag" mode="id"/>
							<span class="label-data-info label-data-info--vertical-space">
							    <span class="label-data-info--header"><xsl:text>After</xsl:text></span> 
							</span>
							<xsl:apply-templates select="tns:IDNabywcy" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:Adres" mode="Adres"/>
							<xsl:apply-templates select="tns:AdresKoresp" mode="Adres"/>
							<xsl:apply-templates select="tns:DaneKontaktowe" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:NrKlienta" mode="Kontrahent"/>
							<xsl:apply-templates select="tns:NrEORI"/>
				        </div>
					</div>
				</xsl:when>
				<xsl:otherwise> <!-- Nie korygujemy Nabywcy -->
			        <div class="section-data__wrapper-left"> <xsl:apply-templates select="@tag" mode="id"/>
						<xsl:apply-templates select="tns:IDNabywcy" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:Adres" mode="Adres"/>
						<xsl:apply-templates select="tns:AdresKoresp" mode="Adres"/>
						<xsl:apply-templates select="tns:DaneKontaktowe" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:NrKlienta" mode="Kontrahent"/>
						<xsl:apply-templates select="tns:NrEORI"/>
			        </div>
				</xsl:otherwise>
			</xsl:choose>	        
		</div>	
	</xsl:template>	

	<xsl:template match="tns:PodmiotUpowazniony">
		<div class="section-data">  	<xsl:apply-templates select="@tag" mode="id"/> 	

			<xsl:call-template name="HR"/>
			<span class="section-data__header section-data__header--h1"><xsl:text>Authorised entity</xsl:text></span> 
	 
	        <div class="section-data__wrapper-left"> 
				<xsl:apply-templates select="tns:RolaPU" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:IDNabywcy" mode="Kontrahent"/>
				<xsl:apply-templates select="tns:NrEORI"/>				
				<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
	        </div>
	        
	        <div class="section-data__wrapper-right">
				<xsl:apply-templates select="tns:Adres" mode="Adres"/>
				<xsl:apply-templates select="tns:AdresKoresp" mode="Adres"/>
				<xsl:apply-templates select="tns:DaneKontaktowe" mode="Kontrahent"/>
	        </div>
		</div>	
	</xsl:template>

	<xsl:template match="tns:Przewoznik">
		<div class="section-data">  	<xsl:apply-templates select="@tag" mode="id"/> 	

<!-- 			<xsl:call-template name="HR"/> -->
			<span class="section-data__header section-data__header--h1"><xsl:text>Carrier</xsl:text></span> 
	 
	        <div class="section-data__wrapper-left"> 
				<xsl:apply-templates select="tns:DaneIdentyfikacyjne" mode="Kontrahent"/>
	        </div>
	        
	        <div class="section-data__wrapper-right">
				<xsl:apply-templates select="tns:AdresPrzewoznika" mode="Adres"/>
	        </div>
		</div>	
	</xsl:template>
	
	<!-- Numer EORI (występuje u różnych kontrahentów) -->
	<xsl:template match="tns:NrEORI">
		<xsl:apply-templates select="." mode="Item">
			<xsl:with-param name="label" select="'EORI number: '"/>	    	
			<xsl:with-param name="tooltip" select="'Numer w Unijnym Systemie Rejestracji i Identyfikacji Podmiotów Gospodarczych, umożliwiający legalne przywożenie lub wywożenie towarów do krajów spoza Unii Europejskiej'"/>	 
			<xsl:with-param name="value">
				<!-- W KSeF 1.x to miało przedrostek:  <xsl:value-of select="substring(concat(../tns:PrefiksPodatnika,'PL'),1,2)"/><xsl:value-of select="../tns:DaneIdentyfikacyjne/tns:NIP"/>  -->
				<xsl:value-of select="."/>
			</xsl:with-param>	    	
	    </xsl:apply-templates>
	</xsl:template>
	
	<xsl:template match="tns:DaneIdentyfikacyjne" mode="Kontrahent">
	    <xsl:apply-templates select="tns:NIP" mode="Item">
			<xsl:with-param name="label" select="'VAT ID (PL): '"/>	    	
	    </xsl:apply-templates>

	    <xsl:apply-templates select="tns:IDWew" mode="Item">
			<xsl:with-param name="label" select="'Internal suffix (to VAT ID): '"/>	    	
	    </xsl:apply-templates>

	    <xsl:apply-templates select="tns:NrVatUE" mode="Item">
			<xsl:with-param name="label" select="'UE VAT ID: '"/>	  
			<xsl:with-param name="value" select="concat(tns:KodUE,' ',tns:NrVatUE)"/>				  	
	    </xsl:apply-templates>
	    	    
	    <xsl:apply-templates select="tns:NrID" mode="Item">
			<xsl:with-param name="label" select="'Tax ID: '"/>	    	
			<xsl:with-param name="tooltip" select="'Identyfikator nadany przez kraj spoza UE'"/>	    	
			<xsl:with-param name="value" select="concat(tns:KodKraju,' ',tns:NrID)"/>	    	
	    </xsl:apply-templates>

        <xsl:if test="tns:BrakID = '1'">
          <span class="label-data-info--name"><xsl:text>No tax identifier</xsl:text></span>
        </xsl:if>	
        	    
	    <xsl:apply-templates select="tns:Nazwa" mode="Item">
			<xsl:with-param name="label" select="'Name: '"/>	    	
			<xsl:with-param name="group-id" select="@tag"/>	    	
	    </xsl:apply-templates>
    

	</xsl:template>
	
	<xsl:template match="tns:Adres | tns:AdresKoresp | tns:WysylkaDo | tns:WysylkaZ | tns:WysylkaPrzez | tns:AdresPrzewoznika" mode="Adres">
        <span class="label-data-info label-data-info--vertical-space"> 
            <span class="label-data-info--header"> <xsl:apply-templates select="@tag" mode="id"/>
            	<xsl:choose>
	            	<xsl:when test="local-name()='Adres'"><xsl:text>Address</xsl:text></xsl:when>
	            	<xsl:when test="local-name()='AdresKoresp'"><xsl:text>Address for correspondence</xsl:text></xsl:when>
	            	<xsl:when test="local-name()='WysylkaZ'"><xsl:text>Shipment from</xsl:text></xsl:when>
	            	<xsl:when test="local-name()='WysylkaDo'"><xsl:text>Shipment to</xsl:text></xsl:when>
	            	<xsl:when test="local-name()='AdresPrzewoznika'"><xsl:text>Carrier address</xsl:text></xsl:when>
            	</xsl:choose>
            </span>
        </span>
        
	    <xsl:apply-templates select="tns:AdresL1" mode="Item"/>
	    <xsl:apply-templates select="tns:AdresL2" mode="Item"/>
	    <xsl:apply-templates select="tns:KodKraju" mode="Item">
	    	<xsl:with-param name="value"><xsl:apply-templates select="tns:KodKraju" mode="NazwaKraju"/></xsl:with-param>		
	    </xsl:apply-templates>
	    <xsl:apply-templates select="tns:GLN" mode="Item">
			<xsl:with-param name="label" select="'GLN: '"/>	    	
	    </xsl:apply-templates>
	</xsl:template>

	<xsl:template match="tns:DaneKontaktowe[*]" mode="Kontrahent">
		<div> <xsl:apply-templates select="@tag" mode="id"/> <!-- ten div tylko po to, by było gdzie "zaczepić" ewentualne id="error" -->
			<xsl:if test=". = ../tns:DaneKontaktowe[1]"> <!-- etykieta: tylko wtedy, gdy przetwarzamy pierwszy element z danych kontaktowych -->
				<span class="label-data-info label-data-info--vertical-space">
				    <span class="label-data-info--header"><xsl:text>Contact details</xsl:text></span> 
				</span>
			</xsl:if>
			
	       <xsl:apply-templates select="tns:Email" mode="Item">
				<xsl:with-param name="label" select="'E-mail: '"/>	    	
				<xsl:with-param name="bold-label" select="false()"/>	
		    </xsl:apply-templates>
		    
	       <xsl:apply-templates select="tns:EmailPU" mode="Item">
				<xsl:with-param name="label" select="'E-mail: '"/>	    	
				<xsl:with-param name="bold-label" select="false()"/>	
		    </xsl:apply-templates>
	
	       <xsl:apply-templates select="tns:Telefon" mode="Item">
				<xsl:with-param name="label" select="'Phone: '"/>	    	
				<xsl:with-param name="bold-label" select="false()"/>	    	
		    </xsl:apply-templates>

	       <xsl:apply-templates select="tns:TelefonPU" mode="Item">
				<xsl:with-param name="label" select="'Phone: '"/>	    	
				<xsl:with-param name="bold-label" select="false()"/>	    	
		    </xsl:apply-templates>
		</div>
	</xsl:template>
	
	<xsl:template match="tns:NrKlienta" mode="Kontrahent">
	    <xsl:apply-templates select="." mode="Item">
			<xsl:with-param name="label" select="'Customer number: '"/>	   
			<xsl:with-param name="tooltip" select="'Numer klienta w systemie informatycznym Sprzedawcy'"/>	 	
	    </xsl:apply-templates>
	</xsl:template>

	<xsl:template match="tns:IDNabywcy" mode="Kontrahent">
		<xsl:apply-templates select="." mode="Item">
			<xsl:with-param name="label" select="'Buyer ID: '"/>	   
			<xsl:with-param name="tooltip" select="'Unikalny klucz powiązania danych nabywcy na fakturach korygujących, w przypadku gdy dane nabywcy na fakturze korygującej zmieniły się w stosunku do danych na fakturze korygowanej'"/>
			<xsl:with-param name="class" select="'label-data-info--vertical-space'"/>	<!-- Dodatkowa klasa, aby zapewnić odstęp w pionie od poprzedniej pozycji -->   
   		</xsl:apply-templates>
	</xsl:template>


	<xsl:template match="tns:StatusInfoPodatnika" mode="Kontrahent">  <!-- występuje tylko w Podmiot1 -->
	    <xsl:apply-templates select="." mode="Item">
	    	<xsl:with-param name="label" select="'Taxpayer status: '"/>	   
	    	<xsl:with-param name="value">
              	<xsl:choose>
					<xsl:when test="text() = '1'">
						<xsl:text>Taxpayer in liquidation</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '2'">
						<xsl:text>Taxpayer in restructurization</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '3'">
						<xsl:text>Taxpayer in bankruptcy</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '4'">
						<xsl:text>Inherited company</xsl:text>
					</xsl:when>
				</xsl:choose>
	    	</xsl:with-param>		
	    </xsl:apply-templates>
	</xsl:template>
	
	<!-- *FA(3) -->
	<xsl:template match="tns:Rola" mode="Kontrahent">  <!-- występuje tylko w Podmiot3 -->
	    <xsl:apply-templates select="." mode="Item">
	    	<xsl:with-param name="label" select="'Role: '"/>	
	    	<xsl:with-param name="tooltip">
              	<xsl:choose>
					<xsl:when test="text() = '1'">
						<xsl:text>Faktor - w przypadku, gdy na fakturze występują dane faktora</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '2'">
						<xsl:text>Odbiorca - w przypadku, gdy na fakturze występują dane jednostek wewnętrznych, oddziałów, wyodrębnionych w ramach nabywcy, które same nie stanowią nabywcy w rozumieniu ustawy</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '3'">
						<xsl:text>Podmiot pierwotny - w przypadku, gdy na fakturze występują dane podmiotu będącego w stosunku do podatnika podmiotem przejętym lub przekształconym, który świadczył usługę lub dokonywał dostawy. Z wyłączeniem przypadków, o których mowa w art. 106j ust.2 pkt 3 ustawy, gdy dane te wykazywane są w części Podmiot1K</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '4'">
						<xsl:text>Dodatkowy nabywca - w przypadku, gdy na fakturze występują dane kolejnych (innych niż wymieniony w części Podmiot2) nabywców</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '5'">
						<xsl:text>Wystawca faktury - w przypadku, gdy na fakturze występują dane podmiotu wystawiającego fakturę w imieniu podatnika. Nie dotyczy przypadku, gdy wystawcą faktury jest nabywca</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '6'">
						<xsl:text>Dokonujący płatności - w przypadku, gdy na fakturze występują dane podmiotu regulującego zobowiązanie w miejsce nabywcy</xsl:text>
					</xsl:when>
				</xsl:choose>
	    	</xsl:with-param>		   
	    	<xsl:with-param name="value">
              	<xsl:choose>
					<xsl:when test="text() = '1'">
						<xsl:text>Factor</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '2'">
						<xsl:text>Recipient</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '3'">
						<xsl:text>Original entity</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '4'">
						<xsl:text>Additional buyer</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '5'">
						<xsl:text>Issuer</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '6'">
						<xsl:text>Payer</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '7'">
						<xsl:text>Local government unit - issuer</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '8'">
						<xsl:text>Local government unit - recipient</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '9'">
						<xsl:text>VAT group member - issuer</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '10'">
						<xsl:text>VAT group member - recipient</xsl:text>
					</xsl:when>
					<xsl:when test="text() = '11'">
						<xsl:text>Employee</xsl:text>
					</xsl:when>					
				</xsl:choose>
	    	</xsl:with-param>		
	    </xsl:apply-templates>
	</xsl:template>

	<xsl:template match="tns:RolaPU" mode="Kontrahent">  <!-- występuje tylko w Podmiocie Upoważnionym -->
	    <xsl:apply-templates select="." mode="Item">
	    	<xsl:with-param name="label" select="'Role: '"/>	
	    	<xsl:with-param name="value">
              <xsl:choose>
                <xsl:when test="text() = '1'">
                  <xsl:text>Enforcement authority</xsl:text>
                </xsl:when>
                <xsl:when test="text() = '2'">
                  <xsl:text>Court bailiff</xsl:text>
                </xsl:when>
                <xsl:when test="text() = '3'">
                  <xsl:text>Tax representative</xsl:text>
                </xsl:when>
              </xsl:choose>
	    	</xsl:with-param>		
	    </xsl:apply-templates>
	</xsl:template>
   
   <!-- *FA(3) -->
   	<xsl:template match="tns:GV" mode="Kontrahent">  <!-- występuje tylko w Podmiocie 2 -->
	    <xsl:apply-templates select="self::node()[.=1]" mode="Item">
			<xsl:with-param name="label" select="'Invoice for VAT group member'"/>
			<xsl:with-param name="tooltip" select="'...którego dane znajdują się w sekcji Podmiot inny'"/>	   	   
			<xsl:with-param name="value" select="' '"/>		
			<xsl:with-param name="class" select="'label-data-info--vertical-space'"/>	<!-- Dodatkowa klasa, aby zapewnić odstęp w pionie od poprzedniej pozycji -->   
	    </xsl:apply-templates>
	    <!-- aby ewetualny US się nie czepiał -->
	   	<xsl:apply-templates select="self::node()[.=2]" mode="Item">
			<xsl:with-param name="label" select="'Buyer belongs to a VAT group:'"/>
			<xsl:with-param name="value"><xsl:text>No</xsl:text></xsl:with-param>		
			<xsl:with-param name="class" select="'label-data-info--vertical-space less-important'"/>	   
	    </xsl:apply-templates>
	</xsl:template>

   	<xsl:template match="tns:JST" mode="Kontrahent">  <!-- występuje tylko w Podmiocie 2 -->
	    <xsl:apply-templates select="self::node()[.=1]" mode="Item">
			<xsl:with-param name="label" select="'Invoice for a local government subordinate unit'"/>
			<xsl:with-param name="tooltip" select="'...której dane znajdują się w sekcji Podmiot inny'"/>	   	   
			<xsl:with-param name="value" select="' '"/>		
	    </xsl:apply-templates>
	    <!-- aby ewetualny US się nie czepiał -->
	    <xsl:apply-templates select="self::node()[.=2]" mode="Item">
			<xsl:with-param name="label" select="'Buyer is a local government subordinate unit:'"/>
			<xsl:with-param name="value"><xsl:text>No</xsl:text></xsl:with-param>		
			<xsl:with-param name="class" select="'less-important'"/>	
	    </xsl:apply-templates>	    
	</xsl:template>
	
	<xsl:template match="tns:Fa" mode="Szczegoly">
		<div class="section-data">
			<xsl:call-template name="HR"/>
				<span class="section-data__header section-data__header--h1"><xsl:text>Details</xsl:text></span>
				<xsl:apply-templates select="tns:P_1" mode="Item">
					<xsl:with-param name="label" select="'Invoice date '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
					<xsl:with-param name="format" select="'data'"/>
		   		</xsl:apply-templates>
		   		
		   		<xsl:apply-templates select="tns:P_1M" mode="Item">
					<xsl:with-param name="label" select="'Issued in: '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>
		   		
		   		<xsl:apply-templates select="tns:OkresFaKorygowanej" mode="Item">
					<xsl:with-param name="label" select="'Credited period: '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>		   		
		   		
				<xsl:apply-templates select="tns:P_6" mode="Item">
					<xsl:with-param name="label">
			            <xsl:choose>
			              <xsl:when test="tns:RodzajFaktury = 'ZAL' or tns:RodzajFaktury = 'KOR_ZAL'">
			                <xsl:text>Payment date: </xsl:text>
			              </xsl:when>
			              <xsl:otherwise>
			                <xsl:text>Sales date: </xsl:text>
			              </xsl:otherwise>
			            </xsl:choose>
					</xsl:with-param>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
					<xsl:with-param name="format" select="'data'"/>
		   		</xsl:apply-templates>
		   		
  				<xsl:if test="tns:OkresFa">
  					<span class="label-data-info label-data-info--half">
	  					<xsl:apply-templates select="tns:OkresFa/tns:P_6_Od" mode="Item">
							<xsl:with-param name="label" select="'Sales date: from '"/>	   
							<xsl:with-param name="base-class" select="''"/>
				   		</xsl:apply-templates>
	  					<xsl:apply-templates select="tns:OkresFa/tns:P_6_Do" mode="Item">
							<xsl:with-param name="label" select="' to '"/>	   
							<xsl:with-param name="base-class" select="''"/>
				   		</xsl:apply-templates>
  					</span>
  				</xsl:if>
			    <xsl:if test="tns:P_13_5">
			        <span class="label-data-info label-data-info--half">
			          <span class="label-data-info--name">Procedura One Stop Shop</span>
			        </span>
			    </xsl:if>
		    
			    <xsl:variable name="JednakoweKursyWalut"><xsl:apply-templates select="." mode="CzyJednakoweKursyWalut"/></xsl:variable>  	
			    <xsl:if test="$JednakoweKursyWalut = 1 or tns:KursWalutyZ">
			    	<!-- <xsl:if test="tns:KodWaluty[text()!='PLN']">  -->
				        <span class="label-data-info label-data-info--half">
		  					<xsl:apply-templates select="tns:KodWaluty" mode="Item">
								<xsl:with-param name="label" select="'Currency:'"/>	   
								<xsl:with-param name="base-class" select="''"/>
					   		</xsl:apply-templates>			        
					   	</span>
			    	<!-- </xsl:if>  -->	
			        <span class="label-data-info label-data-info--half">
			          <span class="label-data-info--name"><xsl:text>All items on this invoice use the same currency rate</xsl:text></span>
			        </span>			    	
			        <xsl:choose>
			        	<xsl:when test="$JednakoweKursyWalut = 1">
					   		<xsl:apply-templates select="tns:FaWiersz[1]/tns:KursWaluty" mode="Item">
								<xsl:with-param name="label" select="'Exchange rate: '"/>
								<xsl:with-param name="format" select="'kwota'"/>	
								<xsl:with-param name="tooltip">Kurs waluty, oryginalnie odnotowany w pozycjach faktury</xsl:with-param>   
								<xsl:with-param name="class" select="'label-data-info--half'"/>
					  		</xsl:apply-templates>	
			        	</xsl:when>
			        	<xsl:when test="tns:KursWalutyZ and not(tns:Zamowienie)">  <!-- Gdy faktura zawiera zamówienie, ten KursWalutyZ jest podawany pod jego podsumowaniem -->
					   		<xsl:apply-templates select="tns:KursWalutyZ" mode="Item">
								<xsl:with-param name="label" select="'Exchange rate: '"/>
								<xsl:with-param name="format" select="'kwota'"/>	
								<xsl:with-param name="tooltip">Kurs waluty stosowany do wyliczenia kwoty podatku w przypadkach, o których mowa w przepisach Działu VI ustawy na fakturach, o których mowa w art. 106b ust. 1 pkt 4 ustawy</xsl:with-param>   
								<xsl:with-param name="class" select="'label-data-info--half'"/>
					  		</xsl:apply-templates>	
			        	</xsl:when>
			        </xsl:choose>
			    </xsl:if>
			    			
  		   		<xsl:apply-templates select="tns:TP" mode="Item">
					<xsl:with-param name="label" select="'Connections exist between the buyer and the seller'"/>
					<xsl:with-param name="tooltip" select="'zgodnie z § 10 ust. 4 pkt 3, z zastrzeżeniem ust. 4b rozporządzenia w sprawie szczegółowego zakresu danych zawartych w deklaracjach podatkowych i w ewidencji w zakresie podatku od towarów i usług'"/>	   	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>	
  
				<xsl:apply-templates select="tns:FP" mode="Item">
					<xsl:with-param name="label" select="'Invoice associated with cash-register sales'"/>	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>
		   		
				<xsl:apply-templates select="tns:ZwrotAkcyzy" mode="Item">
					<xsl:with-param name="label" select="'Additional information related to the return of the diesel price excise tax'"/>	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>	
		   		
			    <xsl:if test="not(tns:FaWiersz) and not (tns:Zamowienie/tns:ZamowienieWiersz/tns:P_9AZ)">
					<xsl:apply-templates select="tns:KodWaluty" mode="Item">
						<xsl:with-param name="label" select="'Currency: '"/>	   
						<xsl:with-param name="class" select="'label-data-info--half'"/>
			   		</xsl:apply-templates>
			    </xsl:if>   			   		
		</div>
	</xsl:template>

	<xsl:template match="tns:Fa[tns:ZaliczkaCzesciowa]" mode="ZaliczkaCzesciowa">
	    <div class="section-data"> 
	        <table class="table-basic table-basic--auto"> 
	            <thead>
	                <tr>
	                	<!-- pierwsze dwie kolumny są stałe, więc nie stosuję szablonu -->
	                    <th class="table-basic__header table-basic__header--medium-size"><xsl:text>Remittance date</xsl:text></th>
	                    <th class="table-basic__header table-basic__header--medium-size"><xsl:text>Amount paid</xsl:text></th>
	                	<xsl:apply-templates select="descendant::tns:KursWalutyZW[parent::tns:ZaliczkaCzesciowa][1]" mode="TableRowHeader">
							<xsl:with-param name="label" select="'Exchange rate'"/>
							<xsl:with-param name="class" select="'table-basic__header--medium-size'"/>	 
						</xsl:apply-templates> 
	                </tr>
	            </thead>
	            <tbody>
					<xsl:apply-templates select="tns:ZaliczkaCzesciowa"/>
	            </tbody>
	        </table>
	    </div>
	</xsl:template>

	<xsl:template match="tns:ZaliczkaCzesciowa">
        <tr> <xsl:apply-templates select="@tag" mode="id"/>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'P_6Z'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_15Z'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'KursWalutyZW'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        </tr>
	</xsl:template>

	
	<xsl:template match="tns:Fa" mode="FakturyZaliczkowe">
		<xsl:if test="tns:FakturaZaliczkowa">
		     <div class="section-data">
		        <table class="table-basic table-basic--auto">
		          <thead>
		            <tr>
		              <th class="table-basic__header table-basic__header--medium-size"><xsl:text>Previous prepayment invoices</xsl:text></th>
		            </tr>
		          </thead>
		          <tbody>
						<xsl:apply-templates select="tns:FakturaZaliczkowa"/>
		          </tbody>
		        </table>
		    </div>
		</xsl:if>
	</xsl:template>
	
	<xsl:template match="tns:FakturaZaliczkowa">
        <tr> <xsl:apply-templates select="@tag" mode="id"/>
        	<!-- w elemencie występuje tylko jedno z dwóch możliwych pól -->
        	<xsl:choose>
        		<xsl:when test="tns:NrKSeFZN">
		        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'NrFaZaliczkowej'"/></xsl:call-template>
        		</xsl:when>
        		<xsl:otherwise>
		        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'NrKSeFFaZaliczkowej'"/></xsl:call-template>
        		</xsl:otherwise>
        	</xsl:choose>
        </tr>
	</xsl:template>
	
	<xsl:template match="tns:Fa" mode="DodatkowyOpis">
		<xsl:if test="tns:DodatkowyOpis">
		    <div class="section-data can-break"> 
				<xsl:call-template name="HR"/>	
				<span class="section-data__header section-data__header--h1"><xsl:text>Additional information</xsl:text></span>	    
		        <!--  
		        	<span class="section-data__header section-data__header&#45;&#45table"><xsl:text>Dodatkowy opis</xsl:text></span>  
		        -->
		
		        <table class="table-basic table-basic--wide"> <!-- szerokość tabeli była "usztywniona" przez dodatkową klasę "table-basic==auto": zmieniłem na ==wide -->
		            <thead>
		                <tr>
		                	<xsl:apply-templates select="descendant::tns:NrWiersza[parent::tns:DodatkowyOpis][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Line number:'"/>
								<xsl:with-param name="class" select="'table-basic__header--medium-size table-basic__header--lp'"/>	 
							</xsl:apply-templates> 
		                	<!-- pozostałe dwie kolumny są stałe, więc nie stosuję szablonu -->
		                    <th class="table-basic__header table-basic__header--medium-size width-25"><xsl:text>Information type</xsl:text></th>
		                    <th class="table-basic__header table-basic__header--medium-size"><xsl:text>Contents</xsl:text></th>
		                </tr>
		            </thead>
		            <tbody>
						<xsl:apply-templates select="tns:DodatkowyOpis"/>
		            </tbody>
		        </table>
		    </div>
		</xsl:if>
	</xsl:template>

	<xsl:template match="tns:DodatkowyOpis">
        <tr> <xsl:apply-templates select="@tag" mode="id"/>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'NrWiersza'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'Klucz'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'Wartosc'"/></xsl:call-template>
        </tr>
	</xsl:template>
	
	<xsl:template match="tns:Fa" mode="Pozycje">
		<xsl:variable name="JednakoweKursyWalut"> <!--  wartość: 0 lub 1 : -->
			<xsl:apply-templates select="." mode="CzyJednakoweKursyWalut"/>
		</xsl:variable>  	
        <xsl:variable name="NettoBrutto"> <!-- wartość: 'netto' lub 'brutto' : -->
            <xsl:choose>
              <xsl:when test="tns:FaWiersz/tns:P_9A"><xsl:text>net,</xsl:text></xsl:when>
              <xsl:when test="tns:FaWiersz/tns:P_9B"><xsl:text>gross,</xsl:text></xsl:when>
            </xsl:choose>
        </xsl:variable>
        
		<div class="section-data">
			<xsl:call-template name="HR"/>
			
		    <span class="section-data__header section-data__header--h1">
	          <xsl:choose>
	            <xsl:when test="tns:OkresFaKorygowanej"> <!-- Obecność tego pola znacząco zmienia wygląd faktury w AP -->
	              <xsl:text>Discount</xsl:text>
	            </xsl:when>
	            <xsl:otherwise>
	              <xsl:text>Items</xsl:text>
	            </xsl:otherwise>
	          </xsl:choose>		    
		    </span>
		   	<xsl:choose>
	            <xsl:when test="tns:OkresFaKorygowanej"> <!-- Korekta zbiorcza -->
		          <div class="section-data">
		          	<xsl:apply-templates select="tns:P_15" mode="Item">
						<xsl:with-param name="label" select="'Total reduced amount: '"/>
						<xsl:with-param name="class" select="'label-data-info--right'"/>
						<xsl:with-param name="value"><xsl:call-template name="Formatuj"><xsl:with-param name="value" select="0+tns:P_15"/></xsl:call-template> <xsl:value-of select="tns:KodWaluty"/></xsl:with-param>	 			
					</xsl:apply-templates>
		          </div>	            
		          <div class="section-data__wrapper-left">
		            <span class="label-data-info">
		              <span class="label-data-info--value">
		                <xsl:choose>
		                  <xsl:when test="tns:FaWiersz">
		                    <xsl:text>Reduction applies to selected goods and services delivered during the specified period.</xsl:text>
		                  </xsl:when>
		                  <xsl:otherwise>
		                    <xsl:text>Reduction applies to all goods and services delivered during the specified period.</xsl:text>
		                  </xsl:otherwise>
		                </xsl:choose>
		              </span>
		            </span>
		          </div>
	            </xsl:when>
	            <xsl:otherwise> <!-- Zwykła faktura: -->
					<xsl:apply-templates select="tns:KodWaluty" mode="Item">
							<xsl:with-param name="label"><xsl:text>All prices are </xsl:text><xsl:value-of select="$NettoBrutto"/>
																				<xsl:text> in </xsl:text><xsl:value-of select="tns:KodWaluty"/>
							</xsl:with-param>
							<xsl:with-param name="value" select="' '"/>	 			
					</xsl:apply-templates>
	            </xsl:otherwise>
	        </xsl:choose>
	    </div> 
	    <!-- Podzieliłem tę sekcję na faktury i pozycje, aby nagłowek "Pozycje" nie wymuszał nowej strony -->	
		<div class="section-data can-break">
			<div class="section-data can-break">
		        <table class="table-basic">
		            <thead>
		                <tr>
		                    	<xsl:apply-templates select="descendant::tns:NrWierszaFa[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Pos.'"/>
									<xsl:with-param name="class" select="'table-basic__header--lp'"/>	 
								</xsl:apply-templates>

		                    	<xsl:apply-templates select="descendant::tns:UU_ID[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Unique line number'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
		
		                    	<xsl:apply-templates select="descendant::tns:P_7[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Name of goods or service'"/>
									<xsl:with-param name="class" select="'width-rem'"/>	 
								</xsl:apply-templates>
								
							<xsl:if test="not(tns:OkresFaKorygowanej)">
								<xsl:apply-templates select="descendant::tns:Indeks[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Item number'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
	
		                    	<xsl:apply-templates select="descendant::tns:P_9A[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Unit price (net)'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>

		                    	<xsl:apply-templates select="descendant::tns:P_9B[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Unit price (gross)'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
							</xsl:if>
							
		                    	<xsl:apply-templates select="descendant::tns:P_8B[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Qty'"/>
									<xsl:with-param name="class" select="'width-II'"/>	 
								</xsl:apply-templates>
		
		                    	<xsl:apply-templates select="descendant::tns:P_8A[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'UM'"/>
									<xsl:with-param name="class" select="'table-basic__cell--to-center width-I'"/>	
								</xsl:apply-templates>

							<xsl:if test="not(tns:OkresFaKorygowanej)">
		                    	<xsl:apply-templates select="descendant::tns:P_10[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Discount'"/>
									<xsl:with-param name="class" select="'width-II'"/>	 
								</xsl:apply-templates>
															
		                    	<xsl:apply-templates select="descendant::tns:P_11[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Net amount'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
																							
		                    	<xsl:apply-templates select="descendant::tns:P_12[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Tax rate'"/>
									<xsl:with-param name="class" select="'table-basic__cell--to-center width-II'"/>
								</xsl:apply-templates>
		
		                    	<xsl:apply-templates select="descendant::tns:P_12_XII[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'OSS tax rate'"/>
									<xsl:with-param name="class" select="'width-II'"/>	 
								</xsl:apply-templates>

								<xsl:apply-templates select="descendant::tns:P_12_Zal_15[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'MPP'"/>
									<xsl:with-param name="class" select="'width-I'"/>	 
								</xsl:apply-templates>

	
		                    	<xsl:apply-templates select="descendant::tns:P_11A[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Gross amount'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
	
		                    	<xsl:apply-templates select="descendant::tns:P_11Vat[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'VAT amount'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
								
		                    	<xsl:apply-templates select="descendant::tns:KwotaAkcyzy[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Excise tax amount'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>

		                    	<xsl:apply-templates select="descendant::tns:P_6A[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Delivery/completion date'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>

						<xsl:if test="$JednakoweKursyWalut = 0">
		                    	<xsl:apply-templates select="descendant::tns:KursWaluty[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Exchange rate'"/>
									<xsl:with-param name="class" select="'width-II'"/>	 
								</xsl:apply-templates>
						</xsl:if>
						
								<xsl:apply-templates select="descendant::tns:GTIN[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'GTIN symbol'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>

								<xsl:apply-templates select="descendant::tns:PKWiU[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'PKWiU symbol'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
	
								<xsl:apply-templates select="descendant::tns:CN[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'CN symbol'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>
	
								<xsl:apply-templates select="descendant::tns:PKOB[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'PKOB'"/>
									<xsl:with-param name="class" select="'width-III'"/>	 
								</xsl:apply-templates>

								<xsl:apply-templates select="descendant::tns:GTU[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'GTU code'"/>
									<xsl:with-param name="class" select="'width-II'"/>	 
								</xsl:apply-templates>

								<xsl:apply-templates select="descendant::tns:Procedura[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Procedure'"/>
									<xsl:with-param name="class" select="'width-II'"/>	 
								</xsl:apply-templates>

		                    	<xsl:apply-templates select="descendant::tns:StanPrzed[parent::tns:FaWiersz][1]" mode="TableRowHeader">
									<xsl:with-param name="label" select="'Before'"/>
									<xsl:with-param name="class" select="'table-basic__cell--to-center width-I'"/>	 
								</xsl:apply-templates>								
							</xsl:if>
		                </tr>
		            </thead>
		            <tbody>
		           		<xsl:choose>
	            			<xsl:when test="tns:OkresFaKorygowanej"> <!-- Korekta zbiorcza pokazuje tylko 4 kolumny -->
		            			<xsl:apply-templates select="tns:FaWiersz" mode="Rabat"/>
		            		</xsl:when>
		            		<xsl:otherwise> <!-- zwykła faktura -->
		            			<xsl:apply-templates select="tns:FaWiersz" mode="Normal">
		            			  	<xsl:with-param name="JednakoweKursyWalut" select="$JednakoweKursyWalut"/>
		            			</xsl:apply-templates>   
		            		</xsl:otherwise>
		            	</xsl:choose>
		            </tbody>
		        </table>			
			</div>
			
			<xsl:if test="not(tns:OkresFaKorygowanej)">
				<xsl:apply-templates select="tns:P_15" mode="Item">
						<xsl:with-param name="label">
						  <xsl:choose>
			                <xsl:when test="tns:RodzajFaktury[.='ROZ']">
			                  <xsl:text>Remaining due amount: </xsl:text>
			                </xsl:when>
			                <xsl:otherwise>
			                  <xsl:text>Gross amount (total): </xsl:text>
			                </xsl:otherwise>
			              </xsl:choose>
						</xsl:with-param>
						<xsl:with-param name="class" select="'label-data-info--right'"/>
						<xsl:with-param name="class_suffix" select="'2'"/>
						<xsl:with-param name="value"><xsl:call-template name="Formatuj"><xsl:with-param name="value" select="tns:P_15"/></xsl:call-template> <xsl:value-of select="tns:KodWaluty"/></xsl:with-param>	 			
				</xsl:apply-templates>
			</xsl:if>
		</div>	
	</xsl:template>
	
	<xsl:template match="tns:FaWiersz" mode="Rabat"> <!-- Niezależnie od kolumn w dokumencie źródłowym, AP dla korekty zbiorczej wyświetla tylko 4 kolumny -->
        <tr>
        	<xsl:apply-templates select="@tag" mode="id"/>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'NrWierszaFa'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'P_7'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_8B'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'P_8A'"/></xsl:call-template>
        </tr>
	</xsl:template>	

<!-- *FA(3) -->
	<xsl:template match="tns:FaWiersz" mode="Normal">
		<xsl:param name="JednakoweKursyWalut" select="0"/>	<!-- do przekazania parametru (by nie liczyć tego wyrażenia co chwila) -->
        <tr>
        	<xsl:apply-templates select="@tag" mode="id"/>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'NrWierszaFa'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'UU_ID'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_7'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'Indeks'"/>
        	</xsl:call-template>
         	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_9A'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
         	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_9B'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_8B'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_8A'"/>
			<xsl:with-param name="class" select="'table-basic__cell--to-center'"/> <!-- wyrównanie do środka -->
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_10'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_11'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_12'"/>
        		<xsl:with-param name="value"> 
        			<xsl:choose>
        				<xsl:when test="not(tns:P_12) and //tns:FaWiersz/tns:P_12 and //tns:P_13_11"> <!-- Jeżeli to pole jest puste, ale kolumna ze stawką podatku istnieje, a faktura ma w podsumowaniu procedurę marży -->
        					<xsl:value-of select="'marża'"/>
        				</xsl:when>   				
        				<xsl:otherwise>
        					<xsl:call-template name="SymbolPodatku"><xsl:with-param name="value" select="tns:P_12"/></xsl:call-template>
        				</xsl:otherwise>
        			</xsl:choose>
        		</xsl:with-param>  
			<xsl:with-param name="class" select="'table-basic__cell--to-center'"/> <!-- wyrównanie do środka -->
        	</xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_12_XII'"/>
        		<xsl:with-param name="value"> 
        			<xsl:value-of select="tns:P_12_XII"/><xsl:if test="substring(tns:P_12_XII,1,1) &gt;= '0' and substring(tns:P_12_XII,1,1) &lt;= '9'">%</xsl:if>
        		</xsl:with-param>  
        	</xsl:call-template>
        	
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_12_Zal_15'"/>
				<xsl:with-param name="format" select="'Tak-Nie'"/>
				<xsl:with-param name="class" select="'table-basic__cell--to-center'"/>
        	</xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_11A'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_11Vat'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
		
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'KwotaAkcyzy'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_6A'"/>
        	</xsl:call-template>

		<xsl:if test="$JednakoweKursyWalut = 0">
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'KursWaluty'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        </xsl:if>	
        
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'GTIN'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'PKWiU'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'CN'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'PKOB'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'GTU'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'Procedura'"/></xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'StanPrzed'"/>
				<xsl:with-param name="format" select="'Tak-Nie'"/>
				<xsl:with-param name="class" select="'table-basic__cell--to-center'"/> <!-- dla TWybór nie jest w szablonie ustawione domyślne wyrównanie do prawej -->
        	</xsl:call-template>
        </tr>
	</xsl:template>	
    
    <!-- wierze zamówień są bardzo podobne do wierszy podstawowych -->
    
	<xsl:template match="tns:Zamowienie">
		<div class="section-data"><xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="HR"/>
			
		    <span class="section-data__header section-data__header--h1"><xsl:text>Order</xsl:text></span>
		    
		    <xsl:apply-templates select="tns:WartoscZamowienia" mode="Item">
					<xsl:with-param name="label" select="'Ordered amount '"/>
					<xsl:with-param name="value"><xsl:call-template name="Formatuj"><xsl:with-param name="value" select="tns:WartoscZamowienia"/></xsl:call-template> <xsl:value-of select="../tns:KodWaluty"/></xsl:with-param>	 			
			</xsl:apply-templates>
		    
			<xsl:apply-templates select="tns:WartoscZamowienia" mode="Item">
					<xsl:with-param name="label">
						<xsl:text>All prices are net </xsl:text>
							<xsl:text> in </xsl:text><xsl:value-of select="../tns:KodWaluty"/>
					</xsl:with-param>
					<xsl:with-param name="value" select="' '"/>	 			
			</xsl:apply-templates>
	    </div> 
	    <!-- Podzieliłem tę sekcję faktury na nagłówek i pozycje, aby nagłowek "Zamówienie" nie wymuszał nowej strony -->	
		<div class="section-data can-break">			
	        <table class="table-basic table-basic--wide">
	            <thead>
	                <tr>
	                    	<xsl:apply-templates select="descendant::tns:NrWierszaZam[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Pos.'"/>
								<xsl:with-param name="class" select="'table-basic__header--lp'"/>	 
							</xsl:apply-templates>
							
	                    	<xsl:apply-templates select="descendant::tns:UU_IDZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Unique line number'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="descendant::tns:P_7Z[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Name of goods or service'"/>
								<xsl:with-param name="class" select="'width-rem'"/>	 
							</xsl:apply-templates>
								
							<xsl:apply-templates select="descendant::tns:IndeksZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Item number'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="descendant::tns:P_9AZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Unit price (net)'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="descendant::tns:P_8BZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Qty'"/>
								<xsl:with-param name="class" select="'width-II'"/>	 
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="descendant::tns:P_8AZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'UM'"/>
								<xsl:with-param name="class" select="'table-basic__cell--to-center width-I'"/>	 
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="descendant::tns:P_12Z[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Tax rate'"/>
								<xsl:with-param name="class" select="'table-basic__cell--to-center width-II'"/>	 
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="descendant::tns:P_12Z_XII[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'OSS tax rate'"/>
								<xsl:with-param name="class" select="'width-II'"/>	 
							</xsl:apply-templates>

	                    	<xsl:apply-templates select="descendant::tns:P_12Z_Zal_15[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'MPP'"/>
								<xsl:with-param name="class" select="'width-I'"/>	 
							</xsl:apply-templates>

	                    	<xsl:apply-templates select="descendant::tns:P_11NettoZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Net amount'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>

	                    	<xsl:apply-templates select="descendant::tns:P_11VatZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'VAT amount'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>

	                    	<xsl:apply-templates select="descendant::tns:KwotaAkcyzyZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Excise tax amount'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>

							<xsl:apply-templates select="descendant::tns:GTINZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'GTIN symbol'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>
							
							<xsl:apply-templates select="descendant::tns:PKWiUZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'PKWiU symbol'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>

							<xsl:apply-templates select="descendant::tns:CNZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'CN symbol'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>

							<xsl:apply-templates select="descendant::tns:PKOBZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'PKOB'"/>
								<xsl:with-param name="class" select="'width-III'"/>	 
							</xsl:apply-templates>

							<xsl:apply-templates select="descendant::tns:GTUZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'GTU code'"/>
								<xsl:with-param name="class" select="'width-II'"/>	 
							</xsl:apply-templates>
							
							<xsl:apply-templates select="descendant::tns:ProceduraZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Procedure'"/>
								<xsl:with-param name="class" select="'width-II'"/>	 
							</xsl:apply-templates>

	                    	<xsl:apply-templates select="descendant::tns:StanPrzedZ[parent::tns:ZamowienieWiersz][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Before'"/>
								<xsl:with-param name="class" select="'table-basic__cell--to-center width-I'"/>	 
							</xsl:apply-templates>
	                </tr>
	            </thead>
	            <tbody>
	            	<xsl:apply-templates select="tns:ZamowienieWiersz"/>   
	            </tbody>
	        </table>
			<div class="label-data-info label-data-info--right">
				<xsl:apply-templates select="../tns:P_15" mode="Item">
						<xsl:with-param name="label">
			              <xsl:choose>
			                <xsl:when test="//tns:RodzajFaktury[.='KOR_ZAL' or .='KOR_ROZ']">
			                  <xsl:text>Gross amount (total): </xsl:text>
			                </xsl:when>
			                <xsl:otherwise>
			                  <xsl:text>Advanced payment received: </xsl:text>
			                </xsl:otherwise>
			              </xsl:choose>
						</xsl:with-param>
						<xsl:with-param name="class_suffix" select="'2'"/>
						<xsl:with-param name="value"><xsl:call-template name="Formatuj"><xsl:with-param name="value" select="../tns:P_15"/></xsl:call-template> <xsl:value-of select="../tns:KodWaluty"/></xsl:with-param>	 			
				</xsl:apply-templates>
				
		   		<xsl:apply-templates select="../tns:KursWalutyZ" mode="Item">
					<xsl:with-param name="label" select="'Exchange rate: '"/>
					<xsl:with-param name="format" select="'kwota'"/>	
					<xsl:with-param name="tooltip">Kurs waluty stosowany do wyliczenia kwoty podatku w przypadkach, o których mowa w przepisach Działu VI ustawy na fakturach, o których mowa w art. 106b ust. 1 pkt 4 ustawy</xsl:with-param>   
					<xsl:with-param name="class" select="'label-data-info--right'"/>
					<xsl:with-param name="class_suffix" select="'2'"/>
		  		</xsl:apply-templates>	
			</div>
		</div>	
	</xsl:template>
	
<!-- *FA(3) -->
	<xsl:template match="tns:ZamowienieWiersz">
        <tr><xsl:apply-templates select="@tag" mode="id"/>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'NrWierszaZam'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'UU_IDZ'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_7Z'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'IndeksZ'"/>
        	</xsl:call-template>
         	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_9AZ'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_8BZ'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_8AZ'"/>
				<xsl:with-param name="class" select="'table-basic__cell--to-center'"/> <!-- wyrównanie do środka -->
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_12Z'"/>
        		<xsl:with-param name="value"> 
        			<xsl:call-template name="SymbolPodatku"><xsl:with-param name="value" select="tns:P_12Z"/></xsl:call-template>
        		</xsl:with-param>  
				<xsl:with-param name="class" select="'table-basic__cell--to-center'"/> <!-- wyrównanie do środka -->
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_12Z_XII'"/>
        		<xsl:with-param name="value"> 
        			<xsl:value-of select="tns:P_12Z_XII"/><xsl:if test="substring(tns:P_12Z_XII,1,1) &gt;= '0' and substring(tns:P_12Z_XII,1,1) &lt;= '9'">%</xsl:if>
        		</xsl:with-param>  
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_12Z_Zal_15'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_11NettoZ'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'P_11VatZ'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'KwotaAkcyzyZ'"/>
				<xsl:with-param name="format" select="'kwota'"/>
        	</xsl:call-template>
        	
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'GTINZ'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'PKWiUZ'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'CNZ'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'PKOBZ'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'GTUZ'"/></xsl:call-template>
        	<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'ProceduraZ'"/></xsl:call-template>

        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'StanPrzedZ'"/>
				<xsl:with-param name="format" select="'Tak-Nie'"/>
				<xsl:with-param name="class" select="'table-basic__cell--to-center'"/> <!-- dla TWybór nie jest w szablonie ustawione domyślne wyrównanie do środka -->
        	</xsl:call-template>
        </tr>
	</xsl:template>	


	<xsl:template match="tns:Fa" mode="PodsumwaniePodatku">
		<div class="section-data">
			<xsl:call-template name="HR"/>
			
		    <span class="section-data__header section-data__header--h1"><xsl:text>VAT subtotals</xsl:text></span>
			
	        <table class="table-basic">
	            <thead>
	                <tr>
	                    	<xsl:apply-templates select="." mode="TableRowHeader">
								<xsl:with-param name="label" select="'Pos.'"/>
								<xsl:with-param name="class" select="'table-basic__header--lp'"/>	 
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="." mode="TableRowHeader">
								<xsl:with-param name="label" select="'Tax rate'"/>
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="." mode="TableRowHeader">
								<xsl:with-param name="label" select="'Net amount'"/>
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="." mode="TableRowHeader">
								<xsl:with-param name="label" select="'Tax amount'"/>
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="." mode="TableRowHeader">
								<xsl:with-param name="label" select="'Gross amount'"/>
							</xsl:apply-templates>
	
	                    	<xsl:apply-templates select="*[starts-with(local-name(), 'P_14') and contains(local-name(), 'W')][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Tax amount (PLN)'"/>
							</xsl:apply-templates>
	                </tr>
	            </thead>
	            <tbody>
	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_1'"/>
	            		<xsl:with-param name="label" select="'23% or 22%'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży objętej stawką podstawową - aktualnie 23% albo 22%, z wyłączeniem procedury marży</xsl:with-param>
	            	</xsl:apply-templates>  
	            	 
	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_2'"/>
	            		<xsl:with-param name="label" select="'8% or 7%'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży objętej stawką obniżoną pierwszą - aktualnie 8 % albo 7%, z wyłączeniem procedury marży</xsl:with-param>
	            	</xsl:apply-templates>
	            	
	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_3'"/>
	            		<xsl:with-param name="label" select="'5%'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży objętej stawką obniżoną drugą - aktualnie 5%, z wyłączeniem procedury marży</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_4'"/>
	            		<xsl:with-param name="label" select="'4% or 3%'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży objętej stawką obniżoną trzecią – ryczałtem dla taksówek osobowych</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_5'"/>
	            		<xsl:with-param name="label" select="'n/a (OSS procedure)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży w procedurze szczególnej, o której mowa w dziale XII w rozdziale 6a ustawy</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_6_1'"/>
	            		<xsl:with-param name="label" select="'0% (PL local)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży objętej stawką 0% z wyłączeniem wewnątrzwspólnotowej dostawy towarów i eksportu.</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_6_2'"/>
	            		<xsl:with-param name="label" select="'0% (intra-Community sales)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży objętej stawką 0% w przypadku wewnątrzwspólnotowej dostawy towarów</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_6_3'"/>
	            		<xsl:with-param name="label" select="'0% (export)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży objętej stawką 0% w przypadku eksportu</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_7'"/>
	            		<xsl:with-param name="label" select="'tax exempt'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży zwolnionej z opodatkowania</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_8'"/>
	            		<xsl:with-param name="label" select="'n/a (excl. the OSS and intra-community transactions)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży w przypadku dostawy towarów oraz świadczenia usług poza terytorium kraju, z wyłączeniem kwot związanych z procedurą OSS (o której mowa w dziale XII w rozdziale 6a ustawy) oraz ze świadczeniem usług, o których mowa w art. 100 ust. 1 pkt 4 ustawy</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_9'"/>
	            		<xsl:with-param name="label" select="'n/a (intra-community transactions)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży świadczenia usług, o których mowa w art. 100 ust. 1 pkt 4 ustawy</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_10'"/>
	            		<xsl:with-param name="label" select="'reverse charge (PL)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży w procedurze odwrotnego obciążenia, dla której podatnikiem jest nabywca zgodnie z art. 17 ust. 1 pkt 7 i 8 ustawy oraz innych przypadków odwrotnego obciążenia występujących w obrocie krajowym.</xsl:with-param>
	            	</xsl:apply-templates>

	            	<xsl:apply-templates select="." mode="Podatek">
	            		<xsl:with-param name="netto_name" select="'P_13_11'"/>
	            		<xsl:with-param name="label" select="'Margin procedure (art. 119 and 120 of the VAT Act)'"/>
		        		<xsl:with-param name="tooltip">Pola wypełniane w przypadku wystąpienia na fakturze sprzedaży w procedurze marży, o której mowa w art. 119 i art. 120 ustawy</xsl:with-param>
	            	</xsl:apply-templates>
	            	   
	            </tbody>
	        </table>			
		</div>	
	</xsl:template>

	<xsl:template match="tns:Fa" mode="Podatek"> <!-- pojedynczy wiersz rozliczenia podatku. Bieżący element to jedna z P_13* -->
		<xsl:param name="netto_name"/>	<!-- nazwa pola z kwotą netto -->		 
		<xsl:param name="label"/>	<!-- etykieta  -->
		<xsl:param name="tooltip"/>	<!-- objaśnienie  -->
		<xsl:if test="*[local-name()=$netto_name]">
			<xsl:variable name="vat_name" select="concat('P_14',substring($netto_name,5))"/> <!-- nazwa ewentualnego pola z VAT -->
	        <tr>  
	        	<xsl:if test="$tooltip">
	        		<xsl:attribute name="title"><xsl:value-of select="$tooltip"/></xsl:attribute>
	        	</xsl:if>
	        	
	        	<!-- w wywołaniach szablonu dla każdego pola podstawiam jak nazwę węzła $netto_name tylko po to, aby stworzyć im "punkt zaczepienia". Wartość mają przekazaną w argumencie $value -->
	        	<xsl:call-template name="TableRowCell">
	        		<xsl:with-param name="node_name" select="$netto_name"/> 
	        		<xsl:with-param name="value" select="count(*[local-name()=$netto_name]/preceding-sibling::*[starts-with(local-name(),'P_13')])+1"/>
	        		<xsl:with-param name="put-id" select="false()"/> 
	        	</xsl:call-template>

	        	<xsl:call-template name="TableRowCell">
	        		<xsl:with-param name="node_name" select="$netto_name"/>
	        		<xsl:with-param name="value" select="$label"/>
	        		<xsl:with-param name="put-id" select="false()"/> 
	        	</xsl:call-template>
	        	
	        	<xsl:call-template name="TableRowCell">
	        		<xsl:with-param name="node_name" select="$netto_name"/>
	        		<xsl:with-param name="format" select="'kwota'"/>
	        	</xsl:call-template>
	        	
				<xsl:choose>
					<xsl:when test="*[local-name() = $vat_name]"> <!-- Pola związane z VAT: -->
			        	<xsl:call-template name="TableRowCell">
			        		<xsl:with-param name="node_name" select="$vat_name"/>
							<xsl:with-param name="format" select="'kwota'"/>
			        	</xsl:call-template>
		
			        	<xsl:call-template name="TableRowCell">
			        		<xsl:with-param name="node_name" select="$netto_name"/>
			        		<xsl:with-param name="value"><xsl:call-template name="Formatuj"><xsl:with-param name="value" select="*[local-name() = $netto_name] + *[local-name() = $vat_name]"/></xsl:call-template></xsl:with-param>
			        		<xsl:with-param name="format" select="'kwota'"/>
			        		<xsl:with-param name="put-id" select="false()"/> 
			        	</xsl:call-template>
			        						
						<xsl:if test="*[starts-with(local-name(), 'P_14') and contains(local-name(), 'W')]">
				        	<xsl:call-template name="TableRowCell">
				        		<xsl:with-param name="node_name" select="concat($vat_name,'W')"/>
								<xsl:with-param name="format" select="'kwota'"/>
								<xsl:with-param name="exists" select="true()"/> 
				        	</xsl:call-template>						
						</xsl:if>
					</xsl:when>
					
					<xsl:otherwise> <!-- nie ma pola z VAT -->
			        	<xsl:call-template name="TableRowCell">
			        		<xsl:with-param name="node_name" select="$netto_name"/>
			        		<xsl:with-param name="value" select="' '"/>
			        		<xsl:with-param name="put-id" select="false()"/> 
			        	</xsl:call-template>
			        	
			        	<xsl:call-template name="TableRowCell">
			        		<xsl:with-param name="node_name" select="$netto_name"/>
			        		<xsl:with-param name="format" select="'kwota'"/>
			        		<xsl:with-param name="put-id" select="false()"/> 
			        	</xsl:call-template>

						<xsl:if test="*[starts-with(local-name(), 'P_14') and contains(local-name(), 'W')]">
				        	<xsl:call-template name="TableRowCell">
				        		<xsl:with-param name="node_name" select="$netto_name"/>
				        		<xsl:with-param name="value" select="' '"/>
				        		<xsl:with-param name="put-id" select="false()"/> 
				        	</xsl:call-template>
						</xsl:if>
					</xsl:otherwise>
				</xsl:choose> 
	        </tr>
        </xsl:if>
	</xsl:template>

	<xsl:template match="tns:Adnotacje">
	  <xsl:if test="not(sum(*[starts-with(local-name(),'P_')]) = 10 and */tns:P_19N = 1 and */tns:P_22N = 1 and */tns:P_PMarzyN = 1)"> <!-- jeśli Adnotacje są niepuste -->
		<div class="section-data">	<xsl:apply-templates select="@tag" mode="id"/>
		    <xsl:call-template name="HR"/>
		    <span class="section-data__header section-data__header--h1"><xsl:text>Notes</xsl:text></span>
		    <div class="section-data__divide-lr">
				<xsl:if test="tns:Zwolnienie/tns:P_19">
		            <div class="label-data-info label-data-info--half">  <xsl:apply-templates select="tns:Zwolnienie/@tag" mode="id"/> 
			                <div class="label-data-info--inline"> <xsl:apply-templates select="tns:Zwolnienie/tns:P_19/@tag" mode="id"/>
			                    <span class="label-data-info--name"><xsl:text>Supply of goods or services exempt from the tax according art. 43 sect. 1, art. 113 sect. 1 and 9 or regulations based on art. 83 sect. 3 or other regulations</xsl:text></span>
			                </div><br/>
			           <xsl:choose>
			           		<xsl:when test="tns:Zwolnienie/tns:P_19A">    
			                    <div class="label-data-info--inline"> 	
			                        <span class="label-data-info--name"><xsl:text>Tax exemption base:</xsl:text></span>
			                        <span class="label-data-info--value"><xsl:text>An act or a regulation that exempts this transaction from the tax</xsl:text></span>
			                    </div><br/>
		                    	<xsl:apply-templates select="tns:Zwolnienie/tns:P_19A" mode="P_19">
									<xsl:with-param name="label" select="'Provision of an act or a regulation:'"/>
						   		</xsl:apply-templates>
		                    </xsl:when>
			           		<xsl:when test="tns:Zwolnienie/tns:P_19B">    
			                    <div class="label-data-info--inline"> 
			                        <span class="label-data-info--name"><xsl:text>Tax exemption base:</xsl:text></span>
			                        <span class="label-data-info--value"><xsl:text>Directive 2006/112/EC that exempts such a supply of goods or services from tax</xsl:text></span>
			                    </div><br/>
								<xsl:apply-templates select="tns:Zwolnienie/tns:P_19B" mode="P_19">
									<xsl:with-param name="label" select="'Provision of the directive: '"/>
						   		</xsl:apply-templates>
		                    </xsl:when>
			           		<xsl:when test="tns:Zwolnienie/tns:P_19C">    
			                    <div class="label-data-info--inline"> 
			                        <span class="label-data-info--name"><xsl:text>Tax exemption base:</xsl:text></span>
			                        <span class="label-data-info--value"><xsl:text>Other tax exemption base</xsl:text></span>
			                    </div><br/>
								<xsl:apply-templates select="tns:Zwolnienie/tns:P_19C" mode="P_19">
									<xsl:with-param name="label" select="'Other legal basis: '"/>
						   		</xsl:apply-templates>
		                    </xsl:when>
		               </xsl:choose>
		            </div>
				</xsl:if>
		
		  		<xsl:apply-templates select="tns:P_18A[text()=1]" mode="Item">
					<xsl:with-param name="label" select="'Split payment required'"/>
					<xsl:with-param name="tooltip" select="'Faktura w której kwota należności ogółem przekracza kwotę 15 000 zł lub jej równowartość wyrażoną w walucie obcej, obejmująca dokonaną na rzecz podatnika dostawę towarów lub świadczenie usług, o których mowa w załączniku nr 15 do ustawy'"/>	   	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>	

		  		<xsl:apply-templates select="tns:P_16[text()=1]" mode="Item">
					<xsl:with-param name="label" select="'Cash method'"/>
					<xsl:with-param name="tooltip" select="'Dostawa towarów lub świadczenia usług, w odniesieniu do których obowiązek podatkowy powstaje zgodnie z art. 19a ust. 5 pkt 1 lub art. 21 ust. 1 ustawy'"/>	   	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>	

		  		<xsl:apply-templates select="tns:P_18[text()=1]" mode="Item">
					<xsl:with-param name="label" select="'Reverse charge'"/>
					<xsl:with-param name="tooltip" select="'dostawy towarów lub wykonania usługi, dla których obowiązanym do rozliczenia podatku od wartości dodanej lub podatku o podobnym charakterze jest nabywca towaru lub usługi'"/>	   	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>
		   				
		  		<xsl:apply-templates select="tns:P_23[text()=1]" mode="Item">
					<xsl:with-param name="label" select="'Simplified procedure (Art. 141 of 2006/112/EC)'"/>
					<xsl:with-param name="tooltip" select="'Faktura wystawiana w procedurze uproszczonej przez drugiego w kolejności podatnika, o którym mowa w art. 135 ust. 1 pkt 4 lit. b i c oraz ust. 2, zawierającej adnotację, o której mowa w art. 136 ust. 1 pkt 1 i stwierdzenie, o którym mowa w art. 136 ust. 1 pkt 2 ustawy'"/>	   	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>	
		
		  		<xsl:apply-templates select="tns:PMarzy/tns:P_PMarzy" mode="Item">
					<xsl:with-param name="label" select="'Margin procedure: '"/>
					<xsl:with-param name="tooltip" select="'Faktura wystawiana w procedurze uproszczonej przez drugiego w kolejności podatnika, o którym mowa w art. 135 ust. 1 pkt 4 lit. b i c oraz ust. 2, zawierającej adnotację, o której mowa w art. 136 ust. 1 pkt 1 i stwierdzenie, o którym mowa w art. 136 ust. 1 pkt 2 ustawy'"/>	   	   
					<xsl:with-param name="value">
						<xsl:choose>
							<xsl:when test="tns:PMarzy/tns:P_PMarzy_2"><xsl:text>travel offices</xsl:text></xsl:when>
							<xsl:when test="tns:PMarzy/tns:P_PMarzy_3_1"><xsl:text>utility goods</xsl:text></xsl:when>
							<xsl:when test="tns:PMarzy/tns:P_PMarzy_3_2"><xsl:text>fine art</xsl:text></xsl:when>
							<xsl:when test="tns:PMarzy/tns:P_PMarzy_3_3"><xsl:text>collectibles and antiques</xsl:text></xsl:when>
						</xsl:choose>
					</xsl:with-param>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>

		  		<xsl:apply-templates select="tns:P_17[text()=1]" mode="Item">
					<xsl:with-param name="label" select="'Self-invoicing'"/>
					<xsl:with-param name="tooltip" select="'Faktura, o których mowa w art. 106d ust. 1 ustawy'"/>	   	   
					<xsl:with-param name="value" select="' '"/>	   
					<xsl:with-param name="class" select="'label-data-info--half'"/>
		   		</xsl:apply-templates>		
		    </div>
		</div>
		
		<xsl:apply-templates select="tns:NoweSrodkiTransportu[tns:P_22]"/>
		
	</xsl:if>
	</xsl:template>
	
	<!-- pomocniczy szablon do wypełnienia opisu w polach P_19* (nie mogłem uzyć "Item", bo tutaj elementem otaczającym jest <div>, a nie <span> -->
	<xsl:template match="*" mode="P_19">
		<xsl:param name="label"/>	<!-- etykieta -->  
           <div class="label-data-info--inline">
               <span class="label-data-info--name"><xsl:value-of select="$label"/></span>
               <span class="label-data-info--value"> <xsl:apply-templates select="@tag" mode="id"/>
               		<xsl:value-of select="."/>
               </span>
           </div>	
	</xsl:template>
	
	<xsl:template match="tns:NoweSrodkiTransportu[tns:P_22]">
	    <div class="section-data"> <xsl:apply-templates select="@tag" mode="id"/>
	        <span class="label-data-info">
	            <span class="label-data-info--name"><xsl:text>Intra-community delivery of new transportation means</xsl:text></span>
	        </span>

	      	<xsl:apply-templates select="tns:P_42_5[text()=1]" mode="Item">
				<xsl:with-param name="label" select="''"/>
				<xsl:with-param name="value"><xsl:text>Requires filling up VAT-22 declaration</xsl:text></xsl:with-param>	   
	   		</xsl:apply-templates>	
	
	      	<xsl:apply-templates select="tns:P_42_5[text()=2]" mode="Item">
				<xsl:with-param name="label" select="''"/>
				<xsl:with-param name="value"><xsl:text>Does not require filling up VAT-22 declaration</xsl:text></xsl:with-param>		   
	   		</xsl:apply-templates>	
	
	        <table class="table-basic table-basic--auto">
	            <tbody>
	                <tr>
	                    <th class="table-basic__header"><xsl:text>Approval date</xsl:text></th>
	                    <th class="table-basic__header"><xsl:text>Description</xsl:text></th>
	                </tr>
					<xsl:apply-templates select="tns:NowySrodekTransportu"/>
	            </tbody>
	        </table>
	
	    </div>	
	</xsl:template>
	
	<xsl:template match="tns:NowySrodekTransportu">
     <tr> <xsl:apply-templates select="tns:Zwolnienie/@tag" mode="id"/>
	    <xsl:call-template name="TableRowCell">
       		<xsl:with-param name="node_name" select="'P_22A'"/>
       	</xsl:call-template>
        <td class="table-basic__cell">
			<xsl:apply-templates select="tns:P_NrWierszaNST" mode="OpisSrodkaTransportu"/>
			
			<xsl:if test="tns:P_22B">
				<span><xsl:text>Supply of land vehicles (as described in art. 2 p. 10c of the VAT Act)</xsl:text></span><br/>
			</xsl:if>

			<xsl:if test="tns:P_22C">
				<span><xsl:text>Supply of watercraft (as described in art. 2 p. 10b of the VAT Act)</xsl:text></span><br/>
			</xsl:if>

			<xsl:if test="tns:P_22D">
				<span><xsl:text>Supply of aircraft (as described in art. 2 p. 10c of the VAT Act)</xsl:text></span><br/>
			</xsl:if>
			
			<!-- a poniżej - wszystkie pozostałe informacje o środku transportu -->
            <xsl:apply-templates select="*[starts-with(local-name(),'P_22') and local-name() != 'P_22A']" mode="OpisSrodkaTransportu"/>
        </td>
      </tr>	
	</xsl:template>
	
	<!-- przetwarzanie pojedynczego elementu opisu środka transportu w element <span> i <br> -->
	<xsl:template match="*" mode="OpisSrodkaTransportu">
		<xsl:choose>
			<xsl:when test="local-name()='P_NrWierszaNST'">
				<span><xsl:text>invoice item #: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>		
			<xsl:when test="local-name()='P_22B'">
				<span><xsl:text>car mileage: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span>
				<span>km </span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22C' or local-name()='P_22D'">
				<span><xsl:text>vehicle mileage: </xsl:text></span>
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span>
				<span> godzin </span><br/>
			</xsl:when>
			<xsl:when test="local-name()='P_22BMK'">
				<span><xsl:text>brand: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22BMD'">
				<span><xsl:text>model: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22BK'">
				<span><xsl:text>color: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22BNR'">
				<span><xsl:text>registration no.: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22BRP'">
				<span><xsl:text>produced in: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>			
			<xsl:when test="local-name()='P_22B1'">
				<span><xsl:text>VIN number: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22B2'">
				<span><xsl:text>car body number: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22B3'">
				<span><xsl:text>chassis number: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22B4'">
				<span><xsl:text>Car frame number: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22BT'">
				<span><xsl:text>Type: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22C1'">
				<span><xsl:text>Hull number of the new vehicle </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:when test="local-name()='P_22D1'">
				<span><xsl:text>serial number of the new vehicle: </xsl:text></span> 
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
						<xsl:value-of select="."/>
				</span><br/>				
			</xsl:when>
			<xsl:otherwise>
				<span> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
					<xsl:value-of select="."/>
				</span><xsl:text>,</xsl:text>
			</xsl:otherwise>
		</xsl:choose>	
	</xsl:template>
		
	<xsl:template match="tns:Rozliczenie" mode="Rozliczenie">
		<div class="section-data"> <xsl:apply-templates select="@tag" mode="id"/>
		    <xsl:call-template name="HR"/>
		    	<span class="section-data__header section-data__header--h1"><xsl:text>Settlement</xsl:text></span>
		        <div class="section-data__wrapper-left">
		            <div class="keep-together to-left to-left--with-margin">
		            	<xsl:apply-templates select="." mode="Obciazenia"/>
		            	<xsl:if test="not(tns:Obciazenia)">
		            		<xsl:apply-templates select="." mode="Odliczenia"/>
		            	</xsl:if>
		            </div>
		        </div>
		    <xsl:if test="tns:Obciazenia and tns:Odliczenia">
		        <div class="section-data__wrapper-right">
		            <div class="keep-together to-right to-right--with-margin">
		            	<xsl:apply-templates select="." mode="Odliczenia"/>
		            </div>
		        </div>
		    </xsl:if>
		</div>	
	    <div class="section-data section-data--margin-top">
	    	<!-- Na fakturze pojawią się alternatywnie: "DoRozliczenia" lub "DoZaplaty" -->
			<xsl:apply-templates select="tns:DoRozliczenia" mode="Item">
					<xsl:with-param name="label" select="'To be settled: '"/>
					<xsl:with-param name="class" select="'label-data-info--right'"/>
					<xsl:with-param name="class_suffix" select="'2'"/>
					<xsl:with-param name="value"><xsl:call-template name="Formatuj"><xsl:with-param name="value" select="tns:DoRozliczenia"/></xsl:call-template> <xsl:value-of select="//tns:KodWaluty"/></xsl:with-param>	 			
			</xsl:apply-templates>		    

			<xsl:apply-templates select="tns:DoZaplaty" mode="Item">
					<xsl:with-param name="label" select="'Amount due: '"/>
					<xsl:with-param name="class" select="'label-data-info--right'"/>
					<xsl:with-param name="class_suffix" select="'2'"/>
					<xsl:with-param name="value"><xsl:call-template name="Formatuj"><xsl:with-param name="value" select="tns:DoZaplaty"/></xsl:call-template> <xsl:value-of select="//tns:KodWaluty"/></xsl:with-param>	 			
			</xsl:apply-templates>		    
	    
	    </div>		
	</xsl:template>

	<xsl:template match="tns:Rozliczenie" mode="Obciazenia">
		<xsl:if test="tns:Obciazenia">
	         <span class="section-data__header section-data__header--table"><xsl:text>Charges</xsl:text></span>
	         <table class="table-basic table-basic--wide"> 
	             <thead>
	                 <tr>
	                     <th class="table-basic__header"><xsl:text>Charging reason</xsl:text></th>
	                     <th class="table-basic__header"><xsl:text>Charge</xsl:text></th>
	                 </tr>
	             </thead>
	             <tbody>
						<xsl:apply-templates select="tns:Obciazenia" mode="Wiersz"/>
	             </tbody>
	         </table>
	         
			<xsl:apply-templates select="tns:SumaObciazen" mode="Item">
				<xsl:with-param name="label" select="'Total charges: '"/>
				<xsl:with-param name="format" select="'kwota'"/>	   
				<xsl:with-param name="class" select="'label-data-info--right'"/>
  			</xsl:apply-templates>		         

  		</xsl:if>
	</xsl:template>
	
	<xsl:template match="tns:Rozliczenie" mode="Odliczenia">
		<xsl:if test="tns:Odliczenia">
	         <span class="section-data__header section-data__header--table"><xsl:text>Deductions</xsl:text></span>
	         <table class="table-basic table-basic--wide">
	             <thead>
	                 <tr>
	                     <th class="table-basic__header"><xsl:text>Deduction reason</xsl:text></th>
	                     <th class="table-basic__header"><xsl:text>Deduction</xsl:text></th>
	                 </tr>
	             </thead>
	             <tbody>
						<xsl:apply-templates select="tns:Odliczenia" mode="Wiersz"/>
	             </tbody>
	         </table>
	         
	   		<xsl:apply-templates select="tns:SumaOdliczen" mode="Item">
				<xsl:with-param name="label" select="'Todal deductions: '"/>
				<xsl:with-param name="format" select="'kwota'"/>	   
				<xsl:with-param name="class" select="'label-data-info--right'"/>
	  		</xsl:apply-templates>	
		</xsl:if>	  		
	</xsl:template>

	<xsl:template match="tns:Obciazenia|tns:Odliczenia" mode="Wiersz">
        <tr><xsl:apply-templates select="@tag" mode="id"/>
          <td class="table-basic__cell">
          	<xsl:apply-templates select="tns:Powod/@tag" mode="id"/>
          	<xsl:value-of select="tns:Powod"/>
          </td>
           <td class="table-basic__cell table-basic__cell--to-right">
           		<xsl:apply-templates select="tns:Kwota/@tag" mode="id"/>
           		<xsl:call-template name="Formatuj">
           			<xsl:with-param name="value" select="tns:Kwota"/>
           			<xsl:with-param name="format" select="'kwota'"/>
           		</xsl:call-template>
           </td>
       </tr>
	</xsl:template>
	
	<!-- *FA(3) -->
	<xsl:template match="tns:Platnosc" mode="Ogolne">
		<div class="section-data"> <xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="HR"/>
		    <span class="section-data__header section-data__header--h1"><xsl:text>Payment</xsl:text></span>

			<xsl:apply-templates select="tns:Zaplacono" mode="Item">
					<xsl:with-param name="label" select="'Payment details: '"/>
					<xsl:with-param name="value"><xsl:text>PAID</xsl:text></xsl:with-param>	 			
			</xsl:apply-templates>

			<xsl:choose>
				<xsl:when test="tns:PlatnoscInna = 1">
					<xsl:apply-templates select="tns:OpisPlatnosci" mode="Item"> <!-- pole edytowalne -->
							<xsl:with-param name="label" select="'Payment method: '"/>
					</xsl:apply-templates>			
				</xsl:when>
				<xsl:otherwise>
					<xsl:apply-templates select="tns:FormaPlatnosci" mode="Item"> <!-- pole nieedytowalne (bo wartość ze słownika) -->
							<xsl:with-param name="label" select="'Payment method: '"/>
							<xsl:with-param name="value">
								<xsl:call-template name="FormaPlatnosci"> 
									<xsl:with-param name="formaPlatnosci" select="tns:FormaPlatnosci"/>
								</xsl:call-template>
							</xsl:with-param>
					</xsl:apply-templates>			
				</xsl:otherwise>
			</xsl:choose>
										
			<xsl:apply-templates select="tns:ZnacznikZaplatyCzesciowej" mode="Item">
					<xsl:with-param name="label" select="'Payment details: '"/>
					<xsl:with-param name="value">
						<xsl:choose>
							<xsl:when test="tns:ZnacznikZaplatyCzesciowej = 1"><xsl:text>Partial payments</xsl:text></xsl:when>
							<xsl:when test="tns:ZnacznikZaplatyCzesciowej = 2"><xsl:text>Paid in full</xsl:text></xsl:when>
						</xsl:choose>
					</xsl:with-param>	 			
			</xsl:apply-templates>

			<xsl:apply-templates select="tns:DataZaplaty" mode="Item">
					<xsl:with-param name="label" select="'Payment date: '"/>
			</xsl:apply-templates>


		</div>	
	</xsl:template>
    
	<xsl:template match="tns:Platnosc[tns:ZaplataCzesciowa|tns:TerminPlatnosci]" mode="Szczegoly">
	    <div class="section-data">
	        <div class="section-data__wrapper-left">
	            <div class="keep-together to-left to-left--with-margin">
					<xsl:variable name="anyPForm" select="tns:ZaplataCzesciowa[tns:PlatnoscInna | tns:FormaPlatnosci][1]"/> <!-- niepuste, gdy w jakimkolwiek wierszu występuje forma płatności -->
	                <table class="table-basic table-basic--wide">
	                    <thead>
	                        <tr>
							  <!-- elementu ZaplataCzesciowa może w ogól nie być: -->
							  <xsl:choose> <!-- elementu ZaplataCzesciowa może w ogól nie być: -->
			                   	    <xsl:when test="$anyPForm">
				                        <th class="table-basic__header"><xsl:text>Partial payment date</xsl:text></th>
				                        <th class="table-basic__header"><xsl:text>Partial payment:</xsl:text></th>
										<th class="table-basic__header"><xsl:text>Payment method</xsl:text></th><!-- może być zupełnie pusta -->                        				  
							     	</xsl:when>
			                        <xsl:when test="tns:ZaplataCzesciowa">
				                        <th class="table-basic__header"><xsl:text>Partial payment date</xsl:text></th>
				                        <th class="table-basic__header"><xsl:text>Partial payment:</xsl:text></th>
							     </xsl:when>
							  </xsl:choose>
	                        </tr>
	                    </thead>
	                    <tbody>
							<xsl:apply-templates select="tns:ZaplataCzesciowa">
								<xsl:with-param name="column3" select="$anyPForm"/>
							</xsl:apply-templates>
	                    </tbody>
	                </table>
	            </div>
	        </div>
	
	        <div class="section-data__wrapper-right">
	            <div class="keep-together to-right to-right--with-margin">
	            	<xsl:if test="tns:TerminPlatnosci">	  
	            		<xsl:variable name="anyTermin" select="descendant::tns:Termin[parent::tns:TerminPlatnosci][1]"/> <!-- niepuste, gdy istnieje w jakimkolwiek wierszu tns:Termin -->       
	                    <table class="table-basic table-basic--wide">
	                        <thead>
	                            <tr>
									   	<xsl:apply-templates select="$anyTermin" mode="TableRowHeader">
											<xsl:with-param name="label" select="'Due date'"/>
											<xsl:with-param name="class" select="'table-basic__cell--to-center'"/>
										</xsl:apply-templates>           
									   	<xsl:apply-templates select="descendant::tns:TerminOpis[parent::tns:TerminPlatnosci][1]" mode="TableRowHeader">
											<xsl:with-param name="label">
												<xsl:choose>
													<xsl:when test="$anyTermin"><xsl:text>Payment terms</xsl:text></xsl:when> <!-- gdu istnieje z przodu kolumna Termin płatności -->
													<xsl:otherwise><xsl:text>Due date</xsl:text></xsl:otherwise> <!-- gdy to jest jedyna kolumna w tej tabeli -->
												</xsl:choose>
											</xsl:with-param>
											
											<xsl:with-param name="class" select="'table-basic__cell--to-center'"/>
										</xsl:apply-templates>           
	                            </tr>
	                        </thead>
	                        <tbody>
	                    		<xsl:apply-templates select="tns:TerminPlatnosci"/>
	                    	</tbody>
	                    </table>
        			</xsl:if>	                                    
	            </div>
	        </div>
	    </div>
	</xsl:template>
	
	<!-- *FA(3) -->
	<xsl:template match="tns:TerminPlatnosci">
		<tr> <xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'Termin'"/>
				<xsl:with-param name="class" select="'table-basic__cell--to-center'"/>
			</xsl:call-template>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'TerminOpis'"/>
				<xsl:with-param name="value">
					<xsl:value-of select="concat(tns:TerminOpis/tns:Ilosc, ' ', tns:TerminOpis/tns:Jednostka, ' ', tns:TerminOpis/tns:ZdarzeniePoczatkowe)"/>
				</xsl:with-param>
				<xsl:with-param name="class" select="'table-basic__cell--to-center'"/>
			</xsl:call-template>
		</tr>
	</xsl:template>
	
	<!-- *FA(3) -->
	<xsl:template match="tns:ZaplataCzesciowa">
		<xsl:param name="column3"/> <!-- Czy w tej tabeli istnieje 3 kolumna? --> 
		<tr> <xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'DataZaplatyCzesciowej'"/>
			</xsl:call-template>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'KwotaZaplatyCzesciowej'"/>
				<xsl:with-param name="format" select="'kwota'"/>
			</xsl:call-template>
			<xsl:if test="$column3">
				<xsl:choose>
					<xsl:when test="tns:PlatnoscInna = 1">
						<xsl:call-template name="TableRowCell"> <!-- pole edytowalne -->
							<xsl:with-param name="node_name" select="'OpisPlatnosci'"/> 
						</xsl:call-template>			
					</xsl:when>
					<xsl:otherwise>
						<xsl:call-template name="TableRowCell"> <!-- pole nieedytowalne (bo wartość ze słownika) -->
							<xsl:with-param name="node_name" select="'KwotaZaplatyCzesciowej'"/> <!-- musiałem tu podac jakiś element, który na pewno istnieje -->
							<xsl:with-param name="value">
									<xsl:call-template name="FormaPlatnosci">
										<xsl:with-param name="formaPlatnosci" select="tns:FormaPlatnosci"/>
									</xsl:call-template><xsl:call-template name="NBSP"/>	<!-- dodaje nbsp;, aby powstała komórka w tabeli -->			
							</xsl:with-param>
						</xsl:call-template>				
					</xsl:otherwise>
				</xsl:choose>		
			</xsl:if>
		</tr>
	</xsl:template>
	
	<xsl:template match="tns:Platnosc[tns:RachunekBankowy|tns:RachunekBankowyFaktora]" mode="Rachunki">
		<div class="section-data">
			<xsl:call-template name="HR"/>
			<div class="section-data__wrapper-left">
    			<xsl:apply-templates select="*[local-name() = 'RachunekBankowy' or local-name() = 'RachunekBankowyFaktora'][(position() mod 2) = 1]" mode="Rachunek"/>
			</div>
			<div class="section-data__wrapper-right">
    			<xsl:apply-templates select="*[local-name() = 'RachunekBankowy' or local-name() = 'RachunekBankowyFaktora'][(position() mod 2) != 1]" mode="Rachunek"/>
    			<xsl:call-template name="NBSP"/>
			</div>
		</div>	
	</xsl:template>
	
	<xsl:template match="tns:RachunekBankowy|tns:RachunekBankowyFaktora" mode="Rachunek">
		<span class="section-data__header section-data__header--h1">
			<xsl:variable name="local_name" select="local-name()"/>
			<xsl:text>Bank account number </xsl:text>
			<xsl:if test="$local_name = 'RachunekBankowyFaktora'">
				<xsl:text> of the Factor </xsl:text>
    		</xsl:if>
			<xsl:if test="../*[local-name()=$local_name][2]">
    			<xsl:value-of select="count(preceding-sibling::*[local-name() = $local_name])+1"/>
    		</xsl:if>
		</span>
	
		<table class="table-basic">
		    <tbody>
		    	<xsl:apply-templates select="tns:NrRB" mode="PoleRachunku">
		    		<xsl:with-param name="label" select="'Account number (complete)'"/>
		    	</xsl:apply-templates>
		    	
		    	<xsl:apply-templates select="tns:SWIFT" mode="PoleRachunku">
		    		<xsl:with-param name="label" select="'SWIFT code'"/>
		    	</xsl:apply-templates>
		    	
		    	<xsl:apply-templates select="tns:RachunekWlasnyBanku" mode="PoleRachunku">
		    		<xsl:with-param name="label" select="'Bank account'"/>
		    	</xsl:apply-templates>

		    	<xsl:apply-templates select="tns:NazwaBanku" mode="PoleRachunku">
		    		<xsl:with-param name="label" select="'Bank name'"/>
		    	</xsl:apply-templates>

		    	<xsl:apply-templates select="tns:OpisRachunku" mode="PoleRachunku">
		    		<xsl:with-param name="label" select="'Account description'"/>
		    	</xsl:apply-templates>
		    </tbody>
		</table>	
	</xsl:template>
		
	<xsl:template match="*" mode="PoleRachunku">
		<xsl:param name="label"/>   <!-- etykieta -->
        <tr>
            <th class="table-basic__header"><xsl:value-of select="$label"/></th>
            <td class="table-basic__cell"><xsl:value-of select="."/></td>
        </tr>		
	</xsl:template>

	<xsl:template match="tns:Platnosc[tns:LinkDoPlatnosci|tns:IPKSeF]" mode="ReferencjeKSeF">
		<div class="section-data">
			<!-- <xsl:call-template name="HR"/>  -->
			<div class="section-data__wrapper-left">
	    		<xsl:apply-templates select="tns:LinkDoPlatnosci"/>
				<xsl:call-template name="NBSP"/>	    		
			</div>
			<div class="section-data__wrapper-right">
				<xsl:apply-templates select="tns:IPKSeF" mode="Item">
						<xsl:with-param name="label" select="'KSeF payment identifier '"/>
				</xsl:apply-templates>    			
				<xsl:call-template name="NBSP"/>
			</div>
		</div>	
	</xsl:template>
	
	<!-- *FA(3) --> <!-- wydzieliłem w osobny szablon, by ewentualnie w przyszłości sformatować to jako link -->
	<xsl:template match="tns:LinkDoPlatnosci">
		<xsl:apply-templates select="." mode="Item">
				<xsl:with-param name="label" select="'Link to the wire transfer payment'"/>
				<xsl:with-param name="value">:</xsl:with-param>
		</xsl:apply-templates>
		<a href="{text()}"><xsl:apply-templates select="." mode="Item"/></a>
	</xsl:template>	
	
	<xsl:template match="tns:Skonto">
	    <div class="section-data"><xsl:apply-templates select="@tag" mode="id"/>
	        <span class="section-data__header section-data__header--h1"><xsl:text>Cash discount</xsl:text></span>
	
			<xsl:apply-templates select="tns:WarunkiSkonta" mode="Item">
					<xsl:with-param name="label" select="'Cash discount terms: '"/>
			</xsl:apply-templates>

			<xsl:apply-templates select="tns:WysokoscSkonta" mode="Item">
					<xsl:with-param name="label" select="'Cash discount amount: '"/>
			</xsl:apply-templates>
	    </div>	
	</xsl:template>	

	<xsl:template match="tns:WarunkiTransakcji">
	    <div class="section-data"><xsl:apply-templates select="@tag" mode="id"/>
	        <xsl:call-template name="HR"/>
	        <span class="section-data__header section-data__header--h1"><xsl:text>Terms</xsl:text></span>
	  	</div>
	  	
	    <div class="section-data">
	        <div class="section-data__wrapper-left">
	            <div class="keep-together to-left to-left--with-margin">
	            
		            <xsl:apply-templates select="tns:Umowy[1]" mode="Block"/>
	            	
					<xsl:if test="not(tns:Umowy)">
		            	<xsl:apply-templates select="tns:Zamowienia[1]" mode="Block"/>
					</xsl:if>	
					<xsl:call-template name="NBSP"/>            
	            </div>
	        </div>
	
	        <div class="section-data__wrapper-right">
	            <div class="keep-together to-right to-right--with-margin">
					<xsl:if test="tns:Umowy">
		            	<xsl:apply-templates select="tns:Zamowienia[1]" mode="Block"/>
					</xsl:if>	            
					<xsl:call-template name="NBSP"/>
	            </div>
	        </div>
	    </div>		
	    
	    <xsl:apply-templates select="tns:NrPartiiTowaru[1]" mode="Block"/>
	    
	    <xsl:apply-templates select="tns:WarunkiDostawy"/>
	    <xsl:apply-templates select="tns:WalutaUmowna"/>	    
	    <xsl:apply-templates select="tns:PodmiotPosredniczacy"/>
	</xsl:template>
	
	<xsl:template match="tns:Umowy" mode="Block">
       <span class="section-data__header section-data__header--table"><xsl:text>Contract</xsl:text></span>

       <table class="table-basic table-basic--wide">
           <thead>
               <tr>
               	   <xsl:apply-templates select="../descendant::tns:DataUmowy[parent::tns:Umowy][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Contract date'"/>
								<xsl:with-param name="class" select="'table-basic__header'"/>	 
				   </xsl:apply-templates> 
               	   <xsl:apply-templates select="../descendant::tns:NrUmowy[parent::tns:Umowy][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Contract number'"/>
								<xsl:with-param name="class" select="'table-basic__header'"/>	 
				   </xsl:apply-templates>                
                   <!--  <th class="table-basic__header"><xsl:text>Data umowy</xsl:text></th>
                   <th class="table-basic__header"><xsl:text>Numer umowy</xsl:text></th>  -->
               </tr>
           </thead>
           <tbody>
				<xsl:apply-templates select="../tns:Umowy" mode="Row"/>
           </tbody>
       </table>
	</xsl:template>
	
	<xsl:template match="tns:Umowy" mode="Row">
		<tr><xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'DataUmowy'"/>
				<!--  <xsl:with-param name="exists" select="true()"/>  -->
			</xsl:call-template>
			
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'NrUmowy'"/>
				<!-- <xsl:with-param name="exists" select="true()"/>  -->
			</xsl:call-template>
		</tr>
	</xsl:template>
	
	<xsl:template match="tns:Zamowienia" mode="Block">
       <span class="section-data__header section-data__header--table"><xsl:text>Order</xsl:text></span>

       <table class="table-basic table-basic--wide">
           <thead>
               <tr>
               	   <xsl:apply-templates select="../descendant::tns:DataZamowienia[parent::tns:Zamowienia][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Order date'"/>
								<xsl:with-param name="class" select="'table-basic__header'"/>	 
				   </xsl:apply-templates> 
               	   <xsl:apply-templates select="../descendant::tns:NrZamowienia[parent::tns:Zamowienia][1]" mode="TableRowHeader">
								<xsl:with-param name="label" select="'Order number'"/>
								<xsl:with-param name="class" select="'table-basic__header'"/>	 
				   </xsl:apply-templates> 
                   <!--  <th class="table-basic__header"><xsl:text>Data zamówienia</xsl:text></th>  
                   <th class="table-basic__header"><xsl:text>Numer zamówienia</xsl:text></th> -->
               </tr>
           </thead>
           <tbody>
				<xsl:apply-templates select="../tns:Zamowienia" mode="Row"/>
           </tbody>
       </table>	
	</xsl:template>
	
	<xsl:template match="tns:Zamowienia" mode="Row">
		<tr><xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="TableRowCell">
				<xsl:with-param name="node_name" select="'DataZamowienia'"/>
				<!-- <xsl:with-param name="exists" select="true()"/>  -->
			</xsl:call-template>
			<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'NrZamowienia'"/></xsl:call-template>
		</tr>
	</xsl:template>

	<xsl:template match="tns:NrPartiiTowaru" mode="Block">
	    <div class="section-data">
	        <div class="section-data__wrapper-left">
	            <div class="keep-together to-left to-left--with-margin">
                <table class="table-basic table-basic--wide">
                    <thead>
                        <tr>
                            <th class="table-basic__header"><xsl:text>Lot number:</xsl:text></th>
                        </tr>
                    </thead>
                    <tbody>
						<xsl:apply-templates select="../tns:NrPartiiTowaru" mode="Row"/>
                    </tbody>
                </table>	            
	            </div>
	        </div>
	    </div>
	</xsl:template>

	<xsl:template match="tns:NrPartiiTowaru" mode="Row">
		<tr><xsl:apply-templates select="@tag" mode="id"/>
			<td class="table-basic__cell"><xsl:value-of select="."/></td>
		</tr>
	</xsl:template>
	
	<xsl:template match="tns:WarunkiDostawy">
		<div class="section-data">
			<xsl:apply-templates select="." mode="Item">
					<xsl:with-param name="label" select="'Delivery terms '"/>
			</xsl:apply-templates>	    
	    </div>	 
	</xsl:template>
	
	<xsl:template match="tns:PodmiotPosredniczacy">
		<div class="section-data">
			<xsl:apply-templates select="." mode="Item">
					<xsl:with-param name="label" select="'Intermediary entity (as in  art. 22 sec. 2d of the VAT Act. Does not apply to the transactions described in art. 135 sec. 1 p. 4)'"/>
					<xsl:with-param name="value" select="' '"/>
			</xsl:apply-templates>	    
	    </div>	 
	</xsl:template>
	
	<xsl:template match="tns:WalutaUmowna">
		<div class="section-data">
			<xsl:apply-templates select="." mode="Item">
					<xsl:with-param name="label" select="'Contractual currency: '"/>
			</xsl:apply-templates>	    
			<xsl:apply-templates select="../tns:KursUmowny" mode="Item">
					<xsl:with-param name="label" select="'Contractual rate: '"/>
					<xsl:with-param name="format" select="'kwota'"/>
			</xsl:apply-templates>	    
	    </div>	 
	</xsl:template>
	
	<xsl:template match="tns:Transport">
		<div class="section-data"><xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="HR"/>		
		    <span class="section-data__header section-data__header--h1"><xsl:text>Transport </xsl:text></span>
		    <div class="section-data__wrapper-left">
				<xsl:apply-templates select="tns:RodzajTransportu" mode="Item">
						<xsl:with-param name="label" select="'Transportation means: '"/>
						<xsl:with-param name="value">
							<xsl:choose>
								<xsl:when test="tns:RodzajTransportu = 1">Transport morski</xsl:when>
								<xsl:when test="tns:RodzajTransportu = 2">Transport kolejowy</xsl:when>
								<xsl:when test="tns:RodzajTransportu = 3">Transport drogowy</xsl:when>
								<xsl:when test="tns:RodzajTransportu = 4">Transport lotniczy</xsl:when>
								<xsl:when test="tns:RodzajTransportu = 5">Przesyłka pocztowa</xsl:when>
								<xsl:when test="tns:RodzajTransportu = 6">Stałe instalacje przesyłowe</xsl:when>
								<xsl:when test="tns:RodzajTransportu = 7">Żegluga śródlądowa</xsl:when>
							</xsl:choose>
						</xsl:with-param>
				</xsl:apply-templates>
				<xsl:apply-templates select="tns:OpisInnegoTransportu" mode="Item">
						<xsl:with-param name="label" select="'Transportation means: '"/>
				</xsl:apply-templates>	
		    </div>
		    <div class="section-data__wrapper-right">
		            <span class="label-data-info label-data-info--bottom-space">
		                <span class="label-data-info--header">Dane transportu</span>
		            </span>
					<xsl:apply-templates select="tns:OpisLadunku" mode="Item">
							<xsl:with-param name="label" select="'Freight description '"/>
							<xsl:with-param name="value">
								<xsl:choose>
									<xsl:when test="tns:OpisLadunku = 1">Bańka</xsl:when>
									<xsl:when test="tns:OpisLadunku = 2">Beczka</xsl:when>
									<xsl:when test="tns:OpisLadunku = 3">Butla</xsl:when>
									<xsl:when test="tns:OpisLadunku = 4">Karton</xsl:when>
									<xsl:when test="tns:OpisLadunku = 5">Kanister</xsl:when>
									<xsl:when test="tns:OpisLadunku = 6">Klatka</xsl:when>
									<xsl:when test="tns:OpisLadunku = 7">Kontener</xsl:when>
									<xsl:when test="tns:OpisLadunku = 8">Kosz/koszyk</xsl:when>
									<xsl:when test="tns:OpisLadunku = 9">Łubianka</xsl:when>
									<xsl:when test="tns:OpisLadunku = 10">Opakowanie zbiorcze</xsl:when>
									<xsl:when test="tns:OpisLadunku = 11">Paczka</xsl:when>
									<xsl:when test="tns:OpisLadunku = 12">Pakiet</xsl:when>
									<xsl:when test="tns:OpisLadunku = 13">Paleta</xsl:when>
									<xsl:when test="tns:OpisLadunku = 14">Pojemnik</xsl:when>
									<xsl:when test="tns:OpisLadunku = 15">Pojemnik do ładunków masowych stałych</xsl:when>
									<xsl:when test="tns:OpisLadunku = 16">Pojemnik do ładunków masowych w postaci płynnej</xsl:when>
									<xsl:when test="tns:OpisLadunku = 17">Pudełko</xsl:when>
									<xsl:when test="tns:OpisLadunku = 18">Puszka</xsl:when>
									<xsl:when test="tns:OpisLadunku = 19">Skrzynia</xsl:when>
									<xsl:when test="tns:OpisLadunku = 20">Worek</xsl:when>
								</xsl:choose>
							</xsl:with-param>
					</xsl:apply-templates>
					
					<xsl:apply-templates select="tns:OpisInnegoLadunku" mode="Item">
							<xsl:with-param name="label" select="'Freight description '"/>
					</xsl:apply-templates>						

					<xsl:apply-templates select="tns:JednostkaOpakowania" mode="Item">
							<xsl:with-param name="label" select="'Package unit: '"/>
					</xsl:apply-templates>			
							
					<xsl:apply-templates select="tns:DataGodzRozpTransportu" mode="Item">
							<xsl:with-param name="label" select="'Shipment started: '"/>
					</xsl:apply-templates>
								
					<xsl:apply-templates select="tns:DataGodzZakTransportu" mode="Item">
							<xsl:with-param name="label" select="'Shipment completed: '"/>
					</xsl:apply-templates>			
		    </div>
		</div>	 

		<xsl:apply-templates select="tns:Przewoznik"/>

		<xsl:if test="tns:WysylkaZ | tns:WysylkaDo">
		    <div class="section-data">
		        <span class="section-data__header section-data__header--h1"><xsl:text>Shipment</xsl:text></span>
		        <div class="section-data__wrapper-left">
		
					<xsl:apply-templates select="tns:WysylkaZ" mode="Adres"/>
		
		        </div>
		        <div class="section-data__wrapper-right">
		
					<xsl:apply-templates select="tns:WysylkaDo" mode="Adres"/>
		
		        </div>
		    </div> 
		
		</xsl:if>
	</xsl:template>

	<xsl:template match="tns:Fa[tns:WZ]" mode="WZ">
	   <div class="section-data">
        	<xsl:call-template name="HR"/>	
                <span class="section-data__header section-data__header--table"><xsl:text>Goods issue document numbers</xsl:text></span>

                <table class="table-basic table-basic--auto">
                    <thead>
                        <tr>
                            <th class="table-basic__header table-basic__header--medium-size"><xsl:text>Goods issue number</xsl:text></th>
                        </tr>
                    </thead>
                    <tbody>
							<xsl:apply-templates select="tns:WZ" mode="Row"/>
                    </tbody>
                </table>
       </div> 
	</xsl:template>

	<xsl:template match="tns:WZ" mode="Row">
		<tr>
			<td class="table-basic__cell"> <xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
				<xsl:value-of select="."/>
			</td>
		</tr>
	</xsl:template>

	<xsl:template match="tns:Stopka[tns:Rejestry]" mode="Rejestry">
        <div class="section-data"><xsl:apply-templates select="@tag" mode="id"/>
        	<xsl:call-template name="HR"/>	        
            <span class="section-data__header section-data__header--h1"><xsl:text>Registers</xsl:text></span>
	        <table class="table-basic table-basic--auto">
	            <thead>
	                <tr>
	                   	<xsl:apply-templates select="descendant::tns:PelnaNazwa[parent::tns:Rejestry][1]" mode="TableRowHeader">
							<xsl:with-param name="label" select="'Full name'"/>
						</xsl:apply-templates>
	                   	<xsl:apply-templates select="descendant::tns:KRS[parent::tns:Rejestry][1]" mode="TableRowHeader">
							<xsl:with-param name="label" select="'KRS'"/>
						</xsl:apply-templates>
	                   	<xsl:apply-templates select="descendant::tns:REGON[parent::tns:Rejestry][1]" mode="TableRowHeader">
							<xsl:with-param name="label" select="'REGON'"/>
						</xsl:apply-templates>
	                   	<xsl:apply-templates select="descendant::tns:BDO[parent::tns:Rejestry][1]" mode="TableRowHeader">
							<xsl:with-param name="label" select="'BDO'"/>
						</xsl:apply-templates>
	                </tr>
	            </thead>
	            <tbody>
					<xsl:apply-templates select="tns:Rejestry" mode="Row"/>
	            </tbody>
	        </table>
            
        </div> 
	</xsl:template>
	
	<xsl:template match="tns:Rejestry" mode="Row">
        <tr>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'PelnaNazwa'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'KRS'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'REGON'"/>
        	</xsl:call-template>
        	<xsl:call-template name="TableRowCell">
        		<xsl:with-param name="node_name" select="'BDO'"/>
        	</xsl:call-template>
        </tr>
	</xsl:template>
	
	<xsl:template match="tns:Stopka[tns:Informacje]" mode="Pozostale">
        <div class="section-data">
        	<xsl:call-template name="HR"/>	        
            <span class="section-data__header section-data__header--h1"><xsl:text>Other information</xsl:text></span>

            <table class="table-basic">
                <thead>
                    <tr>
                        <th class="table-basic__header table-basic__header--medium-size"><xsl:text>Footer</xsl:text></th>
                    </tr>
                </thead>
                <tbody>
							<xsl:apply-templates select="tns:Informacje" mode="Row"/>
                    </tbody>
                </table>
        </div> 
	</xsl:template>

	<xsl:template match="tns:Informacje/tns:StopkaFaktury" mode="Row">
		<tr>
			<td class="table-basic__cell"><xsl:apply-templates select="@tag" mode="id"><xsl:with-param name="editable" select="true()"/></xsl:apply-templates>
				<xsl:value-of select="."/>
			</td>
		</tr>
	</xsl:template>

	<xsl:template match="tns:Faktura" mode="RefKoncowe"> <!-- formatowane stopki podglądu faktury (nie mylić z elementem Stopka faktury) -->
        <div class="section-data">
			<xsl:call-template name="HR"/>
			<xsl:apply-templates select="tns:Naglowek/tns:SystemInfo" mode="Item">
				<xsl:with-param name="label" select="'Invoice processed by: '"/>	    	
		    </xsl:apply-templates>
		    <span class="label-data-info--value label-data-info--right smaller40"><xsl:text>Visualized with Invoice Viewer XML stylesheet (version:</xsl:text><xsl:value-of select="$wersja"/><xsl:text>) designed by ZigZak</xsl:text></span>
        </div>		
	</xsl:template>
	
	<!-- *FA(3) -->
	
	<xsl:template match="tns:Zalacznik">
	   <div class="section-data">
        	<xsl:call-template name="HR"/>
        	<span class="section-data__header section-data__header--h1"><xsl:text>Appendix</xsl:text></span>	
       	</div>
		<xsl:apply-templates select="tns:BlokDanych"/> <!-- wywoła zawarte elementy BlokDanych  -->
	</xsl:template>
	
	<xsl:template match="tns:BlokDanych">
        <div class="section-data can-break">
        	<xsl:call-template name="HR"/>	        
			<xsl:apply-templates select="tns:ZNaglowek"/> <!-- opcjonalny -->
			<xsl:apply-templates select="tns:MetaDane[1]" mode="Block"/>
			<xsl:apply-templates select="tns:Tekst"/>
			<xsl:apply-templates select="tns:Tabela"/> 
        </div> 
	</xsl:template>
	
	<xsl:template match="tns:ZNaglowek">
        <span class="section-data__header section-data__header--table"><xsl:value-of select="."/></span>	
	</xsl:template>		

	<xsl:template match="tns:MetaDane" mode="Block">
	       <!-- <span class="section-data__header section-data__header&#45;&#45;table"><xsl:text>Metadane</xsl:text></span>  -->
	
	       <table class="table-basic table-basic--wide">
	           <thead>
	               <tr>
	                   <th class="table-basic__header"><xsl:text>Key</xsl:text></th>  
	                   <th class="table-basic__header"><xsl:text>Value</xsl:text></th> 
	               </tr>
	           </thead>
	           <tbody>
		 			<xsl:apply-templates select="../tns:MetaDane" mode="Row"/>
	           </tbody>
	       </table>
	</xsl:template>	
	
	<xsl:template match="tns:MetaDane" mode="Row">
		<tr><xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'ZKlucz'"/></xsl:call-template>
			<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'ZWartosc'"/></xsl:call-template>
		</tr>
	</xsl:template>			
		
	<!-- wersja "wprost w tekście"
	<xsl:template match="tns:MetaDane">
        <span class="label-data-info">
        	<span class="label-data-info&#45;&#45;name"><xsl:value-of select="tns:ZKlucz"/><xsl:if test="substring(tns:ZKlucz,string-length(tns:ZKlucz)) != ':'">:</xsl:if><xsl:call-template name="NBSP"/></span>
        	<span class="label-data-info&#45;&#45;value"><xsl:value-of select="tns:ZWartosc"/></span>
        </span>	
	</xsl:template>
	 -->

	<xsl:template match="tns:Tekst">
        <div class="section-data section-data--text">
        	<!--  <xsl:call-template name="HR"/> -->
        	 <xsl:apply-templates select="tns:Akapit"/>		        
        </div> 
	</xsl:template>
	
	<xsl:template match="tns:Akapit">
		<p class="text-paragraph">
		<xsl:value-of select="."/>
		</p>
	</xsl:template>
			
	<xsl:template match="tns:Tabela">
       <xsl:apply-templates select="tns:TMetaDane[1]" mode="Block"/>      	
	   <xsl:apply-templates select="tns:Opis"/>	
       <table class="table-basic">
           <thead class="table-basic__header--medium-size"> <!-- tą klase mogę umieścić w nagłówku - aby jej nie powielać w każdym <th> -->
               <tr>
                   <xsl:apply-templates select="tns:TNaglowek/tns:Kol"/>
               </tr>
           </thead>
           <tbody>
				<xsl:apply-templates select="tns:Wiersz"/>
           </tbody>
           <tfoot>
           		<xsl:apply-templates select="tns:Suma"/>
           </tfoot>
       </table>  
	</xsl:template>	
	
	<xsl:template match="tns:TMetaDane" mode="Block">
	       <!-- <span class="section-data__header section-data__header&#45;&#45;table"><xsl:text>Metadane</xsl:text></span>  -->
	
	       <table class="table-basic table-basic--wide">
	           <thead>
	               <tr>
	                   <th class="table-basic__header"><xsl:text>Key</xsl:text></th>  
	                   <th class="table-basic__header"><xsl:text>Value</xsl:text></th> 
	               </tr>
	           </thead>
	           <tbody>
		 			<xsl:apply-templates select="../tns:TMetaDane" mode="Row"/>
	           </tbody>
	       </table>
	</xsl:template>	
	
	<xsl:template match="tns:TMetaDane" mode="Row">
		<tr><xsl:apply-templates select="@tag" mode="id"/>
			<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'TKlucz'"/></xsl:call-template>
			<xsl:call-template name="TableRowCell"><xsl:with-param name="node_name" select="'TWartosc'"/></xsl:call-template>
		</tr>
	</xsl:template>	
	
	<xsl:template match="tns:Opis">
        <span class="label-data-info label-data-info--vertical-space">
        	<span class="label-data-info--name"><xsl:value-of select="."/></span>
        </span>	
	</xsl:template>	

	<xsl:template match="tns:Kol">
        <th class="table-basic__header table-basic__cell--to-center"><xsl:value-of select="tns:NKom"/></th>	
	</xsl:template>	
	
	<xsl:template match="tns:Wiersz">
		<tr>
			<xsl:apply-templates select="tns:WKom"/>
		</tr>
	</xsl:template>		
	
	<xsl:template match="tns:Suma">
		<tr>
			<xsl:apply-templates select="tns:SKom"/>
		</tr>
	</xsl:template>	
		
	<xsl:template match="tns:WKom|tns:SKom">
		<xsl:variable name="col" select="count(./preceding-sibling::*[name()=name(.)])+1"/> <!-- nr kolumny w tabeli -->
		<xsl:variable name="typ" select="../../tns:TNaglowek/tns:Kol[$col]/@Typ"/> <!-- odczytany z definicj tej kolumny typ pola -->
		<xsl:variable name="class"> 
			<xsl:choose>
				<xsl:when test="$typ = 'txt'">table-basic__cell</xsl:when> <!-- tekst jest wyrównany domyślnie - do lewej  -->
				<xsl:otherwise>table-basic__cell table-basic__cell--to-right</xsl:otherwise> <!-- wszystkie inne typy - do prawej  -->
			</xsl:choose>										
		</xsl:variable>		
		<td class="{$class}">
			<xsl:choose>
				<xsl:when test="$typ = 'dec'"> <!-- sformatuj z odp. miejscami dziesiętnymi -->
					<xsl:call-template name="Formatuj">
						<xsl:with-param name="value" select="."/>
					</xsl:call-template>
				</xsl:when> 
				<xsl:otherwise>
					<xsl:value-of select="."/> <!-- pozostałe wartości - przepisuj literalnie -->
				</xsl:otherwise>
			</xsl:choose>	
			<xsl:if test=".=''"><xsl:call-template name="NBSP"/></xsl:if>
		</td>	
	</xsl:template>		
	
	<xsl:template match="tns:TMetaDane">
        <span class="label-data-info">
        	<span class="label-data-info--name"><xsl:value-of select="tns:TKlucz"/><xsl:if test="substring(tns:TKlucz,string-length(tns:TKlucz)) != ':'">:</xsl:if><xsl:call-template name="NBSP"/></span>
        	<span class="label-data-info--value"><xsl:value-of select="tns:TWartosc"/></span>
        </span>	
	</xsl:template>	
		
	<!--  ++++++++++++++++++++++++++ Pomocnicze +++++++++++++++++++++++++++++++++ -->
	<xsl:template name="HR"> <!-- rysuje linię podziału pomiędzy sekcjami -->
        <div class="line-basic"><xsl:call-template name="NBSP"/></div> <!-- Jak nie wstawisz tu tej &nbsp;, to element zmieni się w <div/>, 
        										  i przeglądarka interpretując ten HTML połączy go z końcem któregoś z dalszych, 
        										  i ten div z linią  "wchłonie" całą dalszą zawartość (!). 
        										  W efkcie dalsze sekcje zaczną się na siebie nakładać, i całe formatowanie szlag trafi -->
	</xsl:template>
	
	<xsl:template name="NBSP"> <!-- szablon wstawiający &nbsp; używam ze względu na translator, zamiast wstawiania &#160; wprost w tekst -->
		<xsl:value-of select="' '"/>
	</xsl:template>
	
	<!-- szablon - skrót do określenia, czy wszystkie pozycje faktury mają wpisany ten sam kurs waluty, zwraca liczbę 1/0 -->
	<!-- (to skompikowane wyrażenie wolałem wydzielić w osobną "funkcję", aby nie powtarzało się w głównym kodzie -->
	<xsl:template match="tns:Fa" mode="CzyJednakoweKursyWalut">
		<xsl:choose>
	       	<xsl:when test="tns:FaWiersz/tns:KursWaluty and not(tns:FaWiersz/tns:KursWaluty != tns:FaWiersz/tns:KursWaluty) and not(tns:FaWiersz[not(tns:KursWaluty)])">
				<xsl:value-of select="1"/>	       	
	       	</xsl:when>
	       	<xsl:otherwise>
				<xsl:value-of select="0"/>	       	
	       	</xsl:otherwise>
       	</xsl:choose>
	</xsl:template>

	<!-- szablon do podstawiania wartości poszczególnych pól faktury, zwraca tekst -->
	<xsl:template name="Formatuj">
		<xsl:param name="value"/>   <!-- formatowana wartość) -->
		<xsl:param name="format" select="'kwota'"/>   <!-- opcjonalne: format (nazwa: "tekst", "kwota", "Tak-Nie" ...) -->
       	<xsl:choose>
       		<xsl:when test="$format='Tak-Nie'">
       			<xsl:choose>
       				<xsl:when test="$value = 1">
       					<xsl:text>Yes</xsl:text>
       				</xsl:when>
       				<xsl:when test="$value = 0">
       					<xsl:text>No</xsl:text>
       				</xsl:when>       				
       				<!-- trzecią wartością jest wartość pusta -->
       			</xsl:choose>
       		</xsl:when>
       		<xsl:when test="$format='kwota'">
       			<xsl:choose>
       				<xsl:when test="string(number($value)) = 'NaN'">
       					<xsl:value-of select="$value"/>
       				</xsl:when>
       				<xsl:otherwise>
		       			<xsl:value-of select="format-number($value,'### ##0,00########', 'PL')"/>
       				</xsl:otherwise>
       			</xsl:choose>
       		</xsl:when>
       		<xsl:when test="$format='procent'">
       			<xsl:choose>
       				<xsl:when test="string(number($value)) = 'NaN'">
       					<xsl:value-of select="$value"/>
       				</xsl:when>
       				<xsl:otherwise>
		       			<xsl:value-of select="concat(format-number($value,'### ##0,00', 'PL'), '%')"/>
       				</xsl:otherwise>
       			</xsl:choose>
       		</xsl:when>
       		<xsl:otherwise>
       			<xsl:value-of select="$value"/>
       		</xsl:otherwise>
       	</xsl:choose>
	</xsl:template>

	<!-- *FA(3) -->
	<!-- szablon formatowania stawki VAT w pozycjach noralnych i zamówienia. Zwraca tekst -->
	<xsl:template name="SymbolPodatku">
		<xsl:param name="value"/>   <!-- formatowana wartość (kod z TStawkaPodatku) -->
   			<xsl:choose>
   				<xsl:when test="$value = '0 KR'">
   					<xsl:text>0% (PL)</xsl:text>
   				</xsl:when>
   				<xsl:when test="$value = '0 WDT'">
   					<xsl:text>0% (ICS)</xsl:text>
   				</xsl:when>       				
   				<xsl:when test="$value = '0 EX'">
   					<xsl:text>0% (ex)</xsl:text>
   				</xsl:when>       				
   				<xsl:when test="$value = 'np I'">
   					<xsl:text>n/a (I)</xsl:text>
   				</xsl:when>       				
   				<xsl:when test="$value = 'np II'">
   					<xsl:text>n/a (II)</xsl:text>
   				</xsl:when>       				
   				<xsl:otherwise>
     				<xsl:value-of select="$value"/><xsl:if test="substring($value,1,1) &gt; '0' and substring($value,1,1) &lt;= '9'">%</xsl:if>
   				</xsl:otherwise>
   			</xsl:choose>
	</xsl:template>
	
	<!-- szablon formatowania formy płatności w elementach tns:Platnosc i tns:ZapłataCzęsciowa. Zwraca tekst odpowiadający kodowi -->
	<xsl:template name="FormaPlatnosci">
		<xsl:param name="formaPlatnosci"/>   <!-- tu podstaw wartość z tns:FormaPlatnosci  -->
   			<xsl:choose>
				<xsl:when test="$formaPlatnosci = 1"><xsl:text>Cash</xsl:text></xsl:when>
				<xsl:when test="$formaPlatnosci = 2"><xsl:text>Card</xsl:text></xsl:when>
				<xsl:when test="$formaPlatnosci = 3"><xsl:text>Voucher</xsl:text></xsl:when>
				<xsl:when test="$formaPlatnosci = 4"><xsl:text>Check</xsl:text></xsl:when>
				<xsl:when test="$formaPlatnosci = 5"><xsl:text>Loan</xsl:text></xsl:when>
				<xsl:when test="$formaPlatnosci = 6"><xsl:text>Bank transfer</xsl:text></xsl:when>
				<xsl:when test="$formaPlatnosci = 7"><xsl:text>Mobile</xsl:text></xsl:when>	
   			</xsl:choose>
	</xsl:template>	
		
	<xsl:template match="*" mode="Item"> <!-- Kluczowy szablon, za pomocą którego tworzona jest każda pozycja faktury poza tabelami  -->
		<xsl:param name="label"/>	<!-- opcjonalny: etykieta  -->
		<xsl:param name="tooltip"/> <!-- opcjonalny: objaśnienie  -->
		<xsl:param name="value"/>   <!-- opcjonalny: wartość (jeżeli jest inna niż wartość aktualnego elementu) -->
		<xsl:param name="class"/>   <!-- opcjonalny: dodatkowa klasa dopisywana do klasy td -->
		<xsl:param name="class_suffix"/>   <!-- opcjonalny: końcówka klasy (2, 3, ) dopisywana do nazw wewnętrznych spanów -->
		<xsl:param name="bold-label" select="true()"/>   <!-- opcjonalny: czy pogrubić etykietę elementu (wyłączana w danych kontaktowych)-->
		<xsl:param name="format" select="'tekst'"/>   <!-- opcjonalne: format (nazwa: "tekst", "kwota", ...) -->
		<xsl:param name="put-id" select="true()"/>   <!-- opcjonalny: czy umieszczać atrybut id (domyślnie: tak) -->
		<xsl:param name="group-id"/>    <!-- opcjonalny: id grupowy -->
		<xsl:param name="base-class" select="'label-data-info'"/>   <!-- opcjonalne: ustaw to pole na puste, gdy umieszczasz elementy w zewnętrznym span-ie klasy "label-data-info" -->
	
		
        <span class="{$base-class} {$class}">
        	<xsl:if test="$tooltip">
        		<xsl:attribute name="title"><xsl:value-of select="$tooltip"/></xsl:attribute>
        	</xsl:if>
           	<xsl:if test="$group-id"> <!-- ewentualny id grupy (jak nie ma go do czego innego "zaczepić") -->
  					<xsl:attribute name="id"><xsl:value-of select="$group-id"/></xsl:attribute>   
			</xsl:if>        	
        	<xsl:if test="$label and $bold-label">
        		<span class="label-data-info--name{$class_suffix}"><xsl:value-of select="$label"/></span>
        	</xsl:if>
        	
			<xsl:variable name="_value"> 
				<xsl:choose>
					<xsl:when test="$value">
						<xsl:value-of select="$value"/>
					</xsl:when>
					<xsl:otherwise>
						<xsl:choose>
							<xsl:when test="$format != 'tekst'">
								<xsl:call-template name="Formatuj"><xsl:with-param name="value" select="."/><xsl:with-param name="format" select="$format"/></xsl:call-template>
							</xsl:when>
							<xsl:otherwise>
								<xsl:value-of select="."/>
							</xsl:otherwise>
						</xsl:choose>										
					</xsl:otherwise>
				</xsl:choose>
			</xsl:variable>   
			     	
			<xsl:if test="$_value != ' '">
	            <span class="label-data-info--value{$class_suffix}"> 
		        	<xsl:if test="not($bold-label) and $label"> <!-- etykieta tu występuje w danych kontaktowych -->
		        		<span><xsl:value-of select="$label"/></span>  
		            </xsl:if>    
		            <span>
		            	<xsl:if test="$put-id and @tag">
        					<xsl:attribute name="id"><xsl:value-of select="@tag"/></xsl:attribute>  <!-- atrybuty tag w śródłowym XML są naszym dodatkiem dla obsługi błędów/edycji -->
        					<xsl:if test="not($value)"> <!-- był jeszcze drugi warunek: "@tag != 'error' and   -->
        						<xsl:attribute name="contenteditable">true</xsl:attribute>
        					</xsl:if>
        			</xsl:if>
				<xsl:if test="$format = 'data'">
        					<xsl:attribute name="class">datetime</xsl:attribute>  <!-- dodatkowy styl dla dat -->
        			</xsl:if>
	 			<xsl:value-of select="$_value"/> 
		            </span>
	            </span>
			</xsl:if>        
        </span>		
	</xsl:template>	

	<xsl:template match="*" mode="TableRowHeader"> <!-- kluczowy szablon, tworzy komórkę nagłówka tabeli --> 
	<!-- (wywołuj dla select="descendant::{nazwa węzła}[1]", np w tns:Fa wywołaj dla descendant::tns:NrWiersza[1], 
													możesz ewentualnie dodać jeszcze warunek na rodzica, np. [parent::tns:DodatkowyOpis] ) -->
		<xsl:param name="label"/>   
		<xsl:param name="tooltip" select="@none"/> <!-- opcjonalny: objaśnienie  -->
		<xsl:param name="class" select="@none"/>   <!-- opcjonalny: dodatkowa klasa dopisywana do klasy td -->
		<xsl:param name="exists" select="true()"/>   <!-- opcjonalne: czy w ogóle tworzyć tę komórkę? (miejsce na dodatkowe ograniczenia) -->
		<xsl:param name="format" select="tekst"/>   <!-- opcjonalne: format (nazwa: "tekst", "kwota", ...) -->
		<xsl:if test="$exists">
	        <th class="table-basic__header {$class}">
	        	<xsl:if test="$tooltip">
	        		<xsl:attribute name="title"><xsl:value-of select="$tooltip"/></xsl:attribute>
	        	</xsl:if>
				<xsl:value-of select="$label"/>
	        </th>		
        </xsl:if>
	</xsl:template>	

	
	<xsl:template name="TableRowCell"> <!-- kluczowy szablon: tworzy komórkę tabeli -->
		<xsl:param name="node_name"/>   <!-- lokalna nazwa węzła (poszukiwany w tym elemencie) -->
		<xsl:param name="format" select="'tekst'"/> <!-- opcjonalnie: format ('kwota', 'Tak-Nie', ...) -->       
		<xsl:param name="value" select="@none"/>   <!-- opcjonalny: wartość - jeżeli inna niż wartość węzła -->
		<xsl:param name="tooltip" select="@none"/> <!-- opcjonalny: objaśnienie  -->
		<xsl:param name="class" select="@none"/> <!-- opcjonalny: dodatkowa klasa dopisywana do klasy td -->
		<xsl:param name="exists" select="false()"/>   <!-- wymusza stworzenie tej komórki, nawet gdy nie istnieje żaden element o żądanej nazwie -->
		<xsl:param name="put-id" select="true()"/>   <!-- opcjonalny: czy umieszczać atrybut id (domyślnie: tak) -->
		
		<!-- Jeżeli podano format, a nie podano wartości - sformatuj wskazane pole -->
		<xsl:variable name="_value"> 
			<xsl:choose>
				<xsl:when test="$value">
					<xsl:value-of select="$value"/>
				</xsl:when>
				<xsl:otherwise>
					<xsl:choose>
						<xsl:when test="$format != 'tekst'">
							<xsl:call-template name="Formatuj"><xsl:with-param name="value" select="*[local-name() = $node_name]"/><xsl:with-param name="format" select="$format"/></xsl:call-template>
						</xsl:when>
						<xsl:otherwise>
							<xsl:value-of select="$value"/>
						</xsl:otherwise>
					</xsl:choose>										
				</xsl:otherwise>
			</xsl:choose>
		</xsl:variable>
		
		<!-- Jeżeli podano format kwotowy, a nie podano jawnie klasy - ustaw wyrównanie do lewej -->
		<xsl:variable name="_class"> 
			<xsl:choose>
				<xsl:when test="$class">
					<xsl:value-of select="$class"/>
				</xsl:when>
				<xsl:otherwise>
					<xsl:choose>
						<xsl:when test="$format = 'kwota'">table-basic__cell--to-right</xsl:when>
						<xsl:when test="$format = 'procent'">table-basic__cell--to-right</xsl:when>
					</xsl:choose>										
				</xsl:otherwise>
			</xsl:choose>
		</xsl:variable>		
				
		<xsl:if test="$exists or ../descendant::*[local-name()= $node_name]"> <!--  twórz tę komórkę, jeżeli w jakimkolwiek wierszu istnieje element o tej nazwie -->
	        <td class="table-basic__cell {$_class}">
	        	<xsl:if test="$tooltip">
	        		<xsl:attribute name="title"><xsl:value-of select="$tooltip"/></xsl:attribute>
	        	</xsl:if>
	        	
	        	<xsl:if test="$put-id and *[local-name() = $node_name]/@tag">
        			<xsl:attribute name="id"><xsl:value-of select="*[local-name() = $node_name][1]/@tag"/></xsl:attribute>  <!-- atrybuty tag w śródłowym XML są naszym dodatkiem dla obsługi błędów/edycji -->
        			<xsl:if test="not($value)"> <!-- był jeszcze drugi warunek: "*[local-name() = $node_name][1]/@tag != 'error' and  -->
        				<xsl:attribute name="contenteditable">true</xsl:attribute>
        			</xsl:if>
        		</xsl:if>
	        	
	      		<xsl:choose>
					<xsl:when test="$_value != ''">
						<xsl:value-of select="$_value"/>
					</xsl:when>
					<xsl:otherwise>
						<xsl:value-of select="*[local-name() = $node_name]"/>
					</xsl:otherwise>
				</xsl:choose>
	        </td>		
	    </xsl:if>
	</xsl:template>	
	
	<xsl:template match="@tag" mode="id"> <!-- atrybut id z podanego atrybutu tag. Używany do oznaczenie elementów grupowych  -->
		<xsl:param name="editable"/>   <!-- opcjonalny: jeżeli true(), to dodaj contenteditable="true" -->
		<xsl:attribute name="id"><xsl:value-of select="."/></xsl:attribute>
		<xsl:if test="$editable">
			<xsl:attribute name="contenteditable">true</xsl:attribute>
		</xsl:if>
	</xsl:template>	
	
    <!-- używana do odnajdowania kodów krajów  -->
	<xsl:template name="ZnajdzWEnumeracji">
		<xsl:param name="schema"/>
		<xsl:param name="typ"/>
		<xsl:param name="kod"/>
		<xsl:variable name="wschema" select="document($schema)"/>
		<xsl:value-of select="$wschema//xs:simpleType[@name=$typ]//xs:enumeration[@value = $kod]//xs:documentation"/>
	</xsl:template>
	
	<!-- zwraca nazwę kraju (można podstawić jako wartość parametru $value) -->
	<xsl:template match="*[local-name()='KodKraju'] | *[local-name()='KodkrajuWydania']" mode="NazwaKraju">
		<xsl:call-template name="ZnajdzWEnumeracji">
			<xsl:with-param name="schema" select="$schema-krajow"/>
			<xsl:with-param name="typ" select="'TKodKraju'"/>
			<xsl:with-param name="kod" select="text()"/>
		</xsl:call-template>
	</xsl:template>

		
	
</xsl:stylesheet>