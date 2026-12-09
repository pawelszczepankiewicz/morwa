# Morwa – beta 0.9 · instrukcja dla testerów

Dziękujemy, że pomagasz! Morwa to pixel-artowe RPG akcji: wygnany kartograf Wit trafia na wyspę,
na której trzy obozy szykują się do Wielkiego Odpływu. Cała historia (sześć rozdziałów) da się przejść
od początku do końca, ale wszystko jest jeszcze robocze: muzyka szkicowa, bez głosów postaci, liczby do strojenia.

## Uruchomienie
- **Windows:** rozpakuj `Morwa-Windows.zip`, uruchom `Morwa.exe`. SmartScreen może ostrzec
  („Nieznany wydawca”) – kliknij *Więcej informacji → Uruchom mimo to*.
- **macOS:** rozpakuj `Morwa-macOS.zip`, przeciągnij `Morwa.app` do Aplikacji. Za pierwszym razem:
  prawy klik → *Otwórz* (gra nie jest podpisana przez Apple).
- **Linux:** rozpakuj `Morwa-Linux.zip`, uruchom `Morwa.x86_64`.

Gra startuje w oknie. Pełny ekran, rozmiar okna, głośność i **widok** (ile świata widać: blisko / normalnie / daleko)
zmienisz w **Ustawieniach** (menu główne albo Esc).

## Sterowanie
| | Klawiatura | Pad |
|---|---|---|
| Ruch | W A S D / strzałki | lewa gałka |
| Pasek: mikstury, jedzenie, broń | 1–6 | krzyżak (pierwsze cztery) |
| Atak (kolejne ciosy w rytm) | Spacja | X |
| Blok / unik | Shift / Q | LB / B |
| Broń wyciągnij / schowaj | X | RB |
| Rozmowa, akcja, dalej | E / Enter | A |
| Ekwipunek / postać / dziennik / mapa | I / C / L / M | Y / lewa gałka / prawa gałka / Select |
| W ekwipunku: kategoria | Tab (Shift+Tab) | LB / RB |
| W ekwipunku: połóż na pasek | 1–6, prawy klik | X |
| W handlu: strona (Twoje / towar) | Tab albo strzałką za krawędź siatki | LB / RB |
| Menu i pauza | Esc | Start |
| Szybki zapis / wczytanie | F5 / F9 (MacBook: fn + F5 / fn + F9) | Start → *Szybki zapis* |
| **Zgłoś błąd** | **F8** | – |

Pad obsługuje całą grę: menu i wszystkie okna (B – wstecz / zamknij). Podpowiedzi na ekranie same pokazują przyciski pada.

## Zapisy
Sześć miejsc na zapis (Esc → *Zapisz grę*), szybki zapis (F5) i autozapis przy drzwiach i z każdym nowym rozdziałem (dwa ostatnie).
Nowa gra nie kasuje starej: jej najnowszy zapis zostaje na liście jako *Poprzednia gra*. Po śmierci E wczytuje ostatni zapis.
*Kontynuuj* w menu głównym wczytuje najnowszy. Zapisy leżą w folderze użytkownika Godota:
- Windows: `%APPDATA%\Godot\app_userdata\Morwa\saves`
- macOS: `~/Library/Application Support/Godot/app_userdata/Morwa/saves`
- Linux: `~/.local/share/godot/app_userdata/Morwa/saves`

## Jak zgłosić błąd
Naciśnij **F8** w chwili, gdy coś jest nie tak (albo Esc → *Zgłoś błąd*). Wpisz jedno zdanie i Enter.
Gra zapisze folder `bug_reports/<data>` z opisem, zrzutem ekranu, dokładnym stanem gry i dziennikiem zdarzeń,
i sama go otworzy. **Spakuj ten folder i wyślij nam.** Ze stanu gry odtworzymy dokładnie Twoją sytuację.

Przydatne zgłoszenia: zawieszenie, błąd w zadaniu (nie da się pójść dalej), literówka, postać w ścianie,
coś za trudnego albo za łatwego, miejsce, w którym nie wiedziałeś, co dalej.

## Co szczególnie testujemy
1. **Pierwsza godzina:** Łachy, Przystań, nauczyciele, pierwsze zadania. Czy wiadomo, co robić, bez prowadzenia za rękę?
2. **Wybór frakcji** (Strażnicy Grobli, Wrakarze, Lud Mgieł) i ich próby.
3. **Pływy:** odpływ odsłania Łachy (3:30–10:30 i 15:30–22:30), w przypływie brodzi się wolniej. Czy to czytelne?
4. **Walka:** rytm ciosów, blok, unik. Topielce, kraby, kamienny strażnik, żołnierze korony.
5. **Rozdziały II–VI:** królewski wrak, Cztery Znaki, Głębia, Klucz Pływów, flagowiec, trzy dni na Grobli i zakończenie.
6. **Kradzieże i cudze kąty:** czy reakcje ludzi są logiczne?
7. **Zapisy, menu, ustawienia, pełny ekran, pad.**

## Znane braki
- Postacie nie mają jeszcze głosów. Muzyka jest robocza.
- Magia pływów, łuk i łowiectwo są zaplanowane po becie.
- Gra jest tylko po polsku.
