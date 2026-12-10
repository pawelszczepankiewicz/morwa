# Morwa – pixel-artowe RPG akcji

Wygnaniec na wyspie, z której nie da się uciec – poza Wielkim Odpływem raz na siedem lat.
Świat, frakcje, fabuła i zasady: **[docs/GDD.md](docs/GDD.md)**.

![Wyspa Morwa: Przystań, Kamienne Kręgi, Zatoka Wraków, Wieża Odpływu i Łachy](docs/mapa.png)

<p>
<img src="docs/przystan.png" width="49%" alt="Przystań wieczorem, ludzie przy ognisku">
<img src="docs/zatoka.png" width="49%" alt="Zatoka Wraków">
<img src="docs/kregi.png" width="49%" alt="Kamienne Kręgi, obóz Ludu Mgieł">
<img src="docs/walka.png" width="49%" alt="Walka z topielcem na Łachach">
<img src="docs/dialog.png" width="49%" alt="Rozmowa z handlarzem">
<img src="docs/handel.png" width="49%" alt="Handel">
<img src="docs/ekwipunek.png" width="49%" alt="Ekwipunek">
<img src="docs/postac.png" width="49%" alt="Karta postaci: co daje każda cecha">
</p>

## Uruchomienie
```bash
/Applications/Godot.app/Contents/MacOS/Godot --path ~/Code/godot-game          # gra
/Applications/Godot.app/Contents/MacOS/Godot --path ~/Code/godot-game -e       # edytor
```

| Klawisz | Akcja |
|---|---|
| WASD / strzałki | ruch |
| Spacja | atak – kolejne ciosy wciskaj **w rytm**, pod koniec poprzedniego |
| X | wyciągnij / schowaj broń (z bronią w ręku w obozie lepiej nie stać) |
| Shift (trzymaj) | blok |
| Q | unik (odskok) |
| E / Enter | rozmowa, przeszukanie, podniesienie, wybór |
| I / Tab · C · L · M | ekwipunek · postać · dziennik · mapa (gdy Wit ma czym rysować) |
| 1–6 | pasek: wypij, zjedz, weź do ręki; w ekwipunku kładzie zaznaczoną rzecz na pasek |
| Tab (w ekwipunku) | kategoria przedmiotów (strzałki / WASD chodzą po siatce) |
| F5 / F9 | szybki zapis / wczytanie |
| Esc | zamknij okno |

**Start:** świt na Łachach – dojdź do Przystani, zanim wróci przypływ.
**Wyspa:** Przystań, Skraj Mglistego Lasu, Łachy (odsłaniane przez odpływ rano i przed wieczorem)
i Zatoka Wraków – obóz Wrakarzy (Ruda Jagna, Gruby Teo, Mila Haczyk, „Próba Wrakarzy”),
Wieża Odpływu – twierdza Strażników Grobli (Halbor, Bodo, sierżant Kamień, „Próba Strażników”),
Kamienne Kręgi w Mglistym Lesie – Lud Mgieł (starszy Oskolm, łowca Tarn, Ivi, „Próba Mgły” – nocą i bez broni).
Po dołączeniu do frakcji zaczyna się **Rozdział II**: o rafy rozbija się królewski statek – a w jego ładowni list,
który łączy człowieka, który wrobił Wita, z kimś na wyspie. Każda frakcja ma w nim swoje zadanie i awans
(nocny patrol na Grobli, łódź z żeber wieloryba, pieśń przypływu), a nocą z morza wychodzą topielce w starych zbrojach.
**Rozdział III** to mapa pływów: Wit mierzy wodę przy czterech starych Znakach i dowiaduje się, że odpływ przyjdzie wcześniej
– i sam decyduje, komu to powie. A o świcie ktoś z Przystani wysyła na ląd gołębie z wiadomościami o nim.
Frakcje dają zadania na trzecią rangę: nocna łódź z lądu ze skrzynką z pieczęcią (Strażnicy), mapa raf z ziemianki
Oskolma – ukraść albo przerysować (Wrakarze), pieśń zaśpiewana o świcie na schodach pod wodą (Lud Mgieł).
**Rozdział IV** schodzi pod wyspę: przy odpływie pod ostatnim stopniem schodów otwierają się drzwi do Głębi – zatopionego miasta
z duchem Ostatniego Budowniczego i Sercem Pływów, którego pilnuje kamienny strażnik (nie przepuści żelaza).
Potem wychodzi na jaw, z kim układa się przywódca twojej frakcji – i trzeba wybrać: pomóc mu albo go obalić.
**Rozdział V:** za rafami staje królewska flota. Trzy części Klucza Pływów (każdą można zdobyć inaczej – prośbą, kupnem
albo nocną kradzieżą), sojusz wszystkich obozów na Grobli albo samotność i nocny rajd na flagowiec z lontem w prochowni.
**Rozdział VI:** Wielki Odpływ – trzy dni obrony Grobli i wybór przy Sercu Pływów: trzy zakończenia z epilogiem, który pamięta,
kogo Wit ocalił, komu zaufał i kogo obalił.
Do budynków wchodzisz klawiszem E: karczma „Pod Mokrym Wiosłem” (Hela, Ślepy Tobiasz, Lucek) i Wieża.
Bójki z ludźmi kończą się nieprzytomnością, nie śmiercią – pobitego można przeszukać, ale on to zapamięta.
Cudze skrzynie można okraść – ale nie przy świadkach. Do cudzych kątów (kwatera Halbora, magazyn, kąt Heli) lepiej nie wchodzić za dnia. Zamki otwiera się wytrychem (← / →), jeśli Mila cię nauczy.
**Przystań:** porozmawiaj z Ilmą, Brogiem, Kostkiem, Wacławem i Martą, pokonaj 6 topielców,
przeszukaj ciała, przeczytaj list, ucz się u nauczycieli, handluj bursztynem i szukaj znajdziek – jedna z nich
prowadzi do skrytki „pod trzema sosnami”. Doba trwa 24 minuty: rano wszyscy pracują, wieczorem siedzą
przy ognisku, nocą śpią (można ich budzić – na własne ryzyko). Przy ognisku możesz odpocząć do rana,
południa, wieczora albo północy – albo kupić od Heli własne łóżko w karczmie (10 bursztynów, na stałe).
Ognisko przywraca połowę życia, łóżko całe.

## Co działa
- atrybuty, poziomy, punkty nauki, nauczyciele (Siła, Zręczność, talent broni jednoręcznej)
- walka: serie z oknem czasowym, blok, unik, krytyki; **animacje zależne od talentu**
- ekwipunek z kategoriami, wymagania broni, **zbroja zmienia wygląd postaci**, handel
- dialogi z wyborami i warunkami, zadania, dziennik, czytanie listów
- łupy z ciał, znajdźki, skrzynie, skrytki na klucz
- szybki zapis/wczytanie (świat pamięta pokonanych wrogów i znalezione rzeczy)
- **żyjący świat:** zegar i pora dnia, noc z latarniami i ogniskiem, plany dnia NPC, ścieżki omijające przeszkody,
  budzenie śpiących, powitania zależne od pory dnia i postępów
- **muzyka adaptacyjna** (dzień / noc / walka) i efekty dźwiękowe
- **mapa wyspy** z krainami, **pływy** (odpływ odsłania Łachy i wrak, przypływ spowalnia), prolog, obóz Wrakarzy
  z przyjęciem przez zdobywanie poparcia

## Menu, zapisy, ustawienia (wersja 0.9.0-beta.1)
- Gra startuje w **menu głównym** (Kontynuuj, Nowa gra, Wczytaj, Ustawienia, Sterowanie, Autorzy). **Esc** w grze = pauza.
- **Zapisy:** 6 miejsc (Esc → Zapisz grę), szybki zapis F5 / F9 (MacBook: fn + F5 / F9), dwa autozapisy (drzwi, nowy rozdział)
  i „Poprzednia gra” (najnowszy zapis sprzed rozpoczęcia nowej). Każdy zapis ma miniaturkę,
  rozdział, dzień, poziom i miejsce. Pliki: `user://saves/` (folder danych Godota, patrz `docs/BETA.md`).
- **Ustawienia:** muzyka, efekty, **widok** (blisko 480×270 / normalnie 640×360 / daleko 800×450 – ile świata widać),
  pełny ekran, rozmiar okna, wierne piksele, vsync, licznik klatek (`user://settings.json`).
- **Obraz:** świat to pixel art, a tekst jest rysowany w pełnej rozdzielczości ekranu (Alegreya Sans, tytuły Alegreya SC).
  Interfejs jest ułożony dla 480×270 i stoi na środku; szerszy obraz pokazuje po prostu więcej wyspy.
- **Pad:** ruch, walka, rozmowy, menu i wszystkie okna (ekwipunek, handel, nauka, wytrychy, zakończenie);
  podpowiedzi klawiszy same przełączają się między klawiaturą a padem.
- **HUD:** zdobyte przedmioty jako obrazki (lewy róg), dziennik i zadania pod zegarem (prawy róg),
  doświadczenie „+N PD” nad pokonanym wrogiem, pływ przy zegarze.
- **F8:** zgłoszenie błędu (opis, zrzut, stan gry, dziennik) w `user://bug_reports/`.

## Beta dla testerów
`tools/export_beta.sh` buduje paczki do `build/beta/` (macOS, Windows, Linux) i dokłada `docs/BETA.md` jako instrukcję.
Potrzebne są szablony eksportu Godota (raz, ok. 1 GB): Godot → Editor → Manage Export Templates → Download and Install.
Zmiany wersji: `CHANGELOG.md`.

## Głosy postaci
Na razie gra jest bez głosów: robocze głosy z syntezatora brzmiały źle i zostały usunięte.
Gotowa jest za to obsługa nagrań: `python3 tools/pipeline/make_voices.py` zapisuje scenariusz
`tools/build/voice_script.csv` (plik, profil, postać, tekst). Nagraj kwestię, zapisz jako MP3 pod tą nazwą
w `assets/voice/` – gra sama ją odtworzy, a w ustawieniach pojawi się przełącznik głosów.

## Własna muzyka
Muzyka w `assets/music/` to robocze ścieżki z syntezatora (`tools/pipeline/make_audio.py`): lutnia i pad w dzień,
cichy dron z dzwonkami nocą, bęben i ostinato w walce – celowo skromne, do zastąpienia.
Podmień `day.wav`, `night.wav`, `combat.wav` na swoje utwory (WAV albo OGG – wtedy popraw ścieżki
w `data/music.json`). Utwory grają równocześnie i gra płynnie przełącza głośność, więc dobrze, żeby miały
to samo tempo i długość. Żeby `build_all.sh` nie nadpisał Twojej muzyki: `touch assets/music/.keep_mine`.

## Jak powstaje grafika (tylko darmowe narzędzia)
```
modele 3D (CC0) / modele z kodu ──► Blender: stała kamera, cel-shading, 4 kierunki ──► surowe klatki
                                                                                          │
                 Python: twarda alfa, wspólna paleta 64 kolorów, obrys 1 px ◄─────────────┘
                                                                                          │
              arkusze sprite'ów, ikony, kafelki + JSON ──► Godot: SpriteFrames, TileSet, scena
```
**Styl postaci** (`"style"` w `tools/sprites_job.json`): modele KayKit są z natury „chibi”, więc Blender przy renderze
zmniejsza głowę (60%), wydłuża nogi i ręce, wyszczupla sylwetkę i przygasza kolory – bliżej surowego klimatu wyspy.
Kadr każdej postaci ma zapas (128×120 i więcej), żeby przewrócone ciało czy zamach bronią nie były ucinane.
Przebudowa wszystkiego (ok. 40 s): `tools/build_all.sh`

## Jak dodawać treść
| Co | Gdzie |
|---|---|
| przedmiot | `data/items.json` (+ ikona w `tools/sprites_job.json` → `icons`) |
| dialog / zadanie | `data/dialogues/<npc>.json`, `data/quests.json` – format w `docs/DIALOGI.md`, zasady pisania w GDD (5.3, 5.4) |
| NPC, plan dnia, handel, nauka | `data/npcs.json` (punkty w `make_world.py` → `spots`), `data/teach.json` |
| przeciwnik | `data/enemies.json` |
| postać / animacje / obiekt 3D | `tools/sprites_job.json` → `tools/build_all.sh` |
| rozmieszczenie na mapie | `tools/pipeline/make_world.py` → `tools/build_all.sh` |

Testy logiki (zadania, łupy, handel, nauka, zapis): 
`Godot --path . -- --capture=/tmp/x.png --scenario=selftest` (także `savetest`, `explore`, `livetest`, `schedule`, `tidetest`, `baytest`, `doortest`, `heisttest`, `guardtest`, `defensetest`, `reacttest`, `ecotest`, `crafttest`, `misttest`, `maptest`, `chaptertest`, `factiontest`, `signtest`, `trespasstest`, `voicetest`, `pigeontest`, `ch3test`, `ch4test`, `ch5test`, `ch6test`, `menutest`).
Wygodniej: `tools/run_test.sh <scenariusz>` (z limitem czasu), a wszystkie naraz z podsumowaniem: `tools/run_all_tests.sh` (ok. 10 min).
Zrzuty ekranu do tego pliku: `tools/run_test.sh readme` (w oknie, nie `--headless`), potem `tools/build/test_readme_*.png` → `docs/`.
Robot przechodzący całą fabułę jednej frakcji jak gracz: `tools/run_test.sh play_straznicy 2400` (też `play_wrakarze`, `play_mgla`);
pomiar trudności walk: `tools/run_test.sh duels 600`.

## Struktura
| Ścieżka | Zawartość |
|---|---|
| `scripts/` | gracz, topielec, NPC, skrzynie, znajdźki, świat; autoloady `Game`, `Data`, `State` |
| `scripts/ui/` | HUD, dialogi, ekwipunek, postać, dziennik, handel, nauka, czytanie |
| `data/` | przedmioty, zadania, dialogi, NPC, nauka, przeciwnicy, mapa |
| `assets/` | gotowe sprite'y, ikony, kafelki, UI, czcionka |
| `editor_tools/` | budowanie SpriteFrames, TileSet i `scenes/world.tscn` |
| `tools/` | pipeline grafiki (ignorowany przez Godota) |
| `docs/` | GDD i zrzuty ekranu |

## Licencje zasobów
- Modele 3D: [KayKit](https://kaylousberg.com) – Adventurers, Skeletons, Medieval Hexagon, Dungeon Remastered – **CC0**.
- Czcionki: Alegreya Sans i Alegreya SC (Huerta Tipográfica) – **SIL Open Font License** (`assets/fonts/OFL_Alegreya*.txt`).
- Drzewa, krzaki, kafelki, ikony proceduralne, UI, teksty – stworzone w tym projekcie.
