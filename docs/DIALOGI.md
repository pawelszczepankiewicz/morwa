# Jak pisać dialogi i zadania (ściąga)

Każda postać ma plik `data/dialogues/<id>.json`. Zadania (tytuł, zleceniodawca, rozdział) są w `data/quests.json`,
przedmioty w `data/items.json`, postacie w `data/npcs.json`. Po zmianie wystarczy uruchomić grę,
a głosy robocze dla nowych kwestii dorobi `python3 tools/pipeline/make_voices.py`.

## Budowa pliku
```json
{
 "intro": "first",                       // węzeł przy pierwszym spotkaniu (opcjonalnie)
 "greet": [                              // powitanie: pierwsze pasujące
  {"if": [["night"]], "say": [["npc", "Nocą tu się pracuje, a nie gada."]]}
 ],
 "nodes": {
  "start": {"choices": [
   {"text": "Masz dla mnie robotę?", "goto": "job", "if": [["quest", "racje", "none"]]},
   {"text": "Bywaj.", "goto": "bye"}
  ]},
  "job": {
   "say": [["npc", "Przynieś dziesięć ryb."], ["hero", "Dziesięć?"], ["narr", "Kamień tylko kiwa głową."]],
   "do": [["quest_start", "racje", "Kamień chce dziesięciu suszonych ryb."]],
   "goto": "start"
  }
 }
}
```
- **say**: lista kwestii `[kto, tekst]`, gdzie kto to `npc`, `hero` (Wit) albo `narr` (opis).
  Trzeci element to warunek: `["npc", "…", [["night"]]]` (kwestia tylko nocą).
- **choices**: opcje Wita. `if` to warunki, `once: true` pokazuje opcję tylko raz. Po wyborze od razu pada odpowiedź –
  Wit nie powtarza tekstu opcji, więc `say` zaczyna się od reakcji rozmówcy.
- **goto**: następny węzeł. `start` to menu rozmowy, `end` kończy rozmowę.
- **do**: akcje wykonywane przy wejściu do węzła (albo przy wyborze opcji).
- **branch**: skok zależny od sytuacji, sprawdzany przed resztą węzła; pierwszy pasujący wygrywa:
  `"branch": [{"if": [["flag", "seweryn_thinks_dead"]], "goto": "arrive_b"}]`.

## Warunki (`if`)
Lista warunków, które muszą być spełnione wszystkie. `!` na początku odwraca warunek: `["!has", "wytrych"]`.

| Warunek | Znaczenie |
|---|---|
| `["flag", f]` | flaga ustawiona |
| `["quest", id, stan]` | stan zadania: `none`, `running`, `done`, `failed`, `closed` (próba innej frakcji po dołączeniu) |
| `["has", przedmiot, n]` | Wit ma co najmniej n sztuk |
| `["said", "npc:węzeł"]` | ta opcja była już wybrana |
| `["level", n]` · `["stat", "str", n]` | poziom / atrybut (str, dex, talent_…) |
| `["night"]` · `["day"]` | noc 21–5 / dzień |
| `["low_tide"]` · `["high_tide"]` | odpływ / przypływ |
| `["daily", f]` | dziś jeszcze nie (razem z akcją `mark_today`) |
| `["faction", id]` · `["no_faction"]` | frakcja Wita: `straznicy`, `wrakarze`, `mgla` |
| `["rank", n]` | ranga we frakcji co najmniej n (1–3) |
| `["chapter", n]` | rozdział co najmniej n |
| `["no_weapon"]` | bez broni w ręku |
| `["watched", frakcja]` | ktoś z tej frakcji nie śpi i widzi Wita (kradzież, skradanie się) |

## Akcje (`do`)
| Akcja | Co robi |
|---|---|
| `["flag", f]` · `["unflag", f]` | ustawia / kasuje flagę |
| `["flag_at", f, minuty]` | flaga ustawi się sama po tylu minutach gry (łódź budowana przez noc) |
| `["quest_start", id, wpis]` · `["quest_entry", id, wpis]` | nowe zadanie / wpis w dzienniku |
| `["quest_done", id, wpis, wpis2]` · `["quest_fail", id, wpis]` | koniec zadania; `wpis2` (opcjonalny): kiedy Wit jest już w jakiejś frakcji |
| `["xp", n]` · `["heal", n]` | doświadczenie / leczenie |
| `["give", p, n]` · `["take", p, n]` · `["lose", p, n]` | daje / zabiera z komunikatem / zabiera po cichu |
| `["join", frakcja]` · `["promote"]` | dołączenie do frakcji / awans o rangę |
| `["mark_today", f]` | zapamiętuje, że dziś już było |
| `["look_away"]` | przekupiony świadek: jego ludzie przez godzinę nie widzą kradzieży |
| `["sleep", godzina]` · `["sleep", godzina, "half"]` | sen do danej godziny (albo `"ebb"`: do odpływu): leczy całe życie / połowę (ognisko) |
| `["trade"]` · `["teach"]` | po rozmowie otwiera handel / naukę |
| `["work", sekundy, npc, węzeł]` | po rozmowie Wit pracuje (przepisuje, przerysowuje), a potem rozmowa wraca od węzła |
| `["thief"]` | Wit zostaje złodziejem w oczach frakcji świadka |
| `["ebb_shift", dni]` | Wielki Odpływ przychodzi wcześniej |

## Przedmioty, które coś uruchamiają
- `"type": "document"` z `"read": {"title", "text", "do"}`: list do czytania; `do` wykona się przy pierwszym czytaniu.
- `"type": "openable"` z `"open": {"text", "give", "do"}`: otwiera się od razu (paczka Mili).
- `"type": "openable"` z `"talk": [npc, węzeł]`: otwarcie zaczyna rozmowę z wyborem (skrzynka z pieczęcią).
  Taki „rozmówca” to wpis w `npcs.json` bez `frames`, np. `"skrzynka": {"name": "Skrzynka z pieczęcią", "dialogue": "skrzynka"}`.

## Postacie i drzwi (`npcs.json`, mapy)
- `"prompt": [[warunki, tekst], …]` – podpowiedź przy rzeczy, której się używa (łóżko: inna przed kupnem, inna po).
- `"ghost": true` – duch: półprzezroczysty, broń go nie rani, nie reaguje na wyciągniętą broń.
- `"gone_if": [["flag", "halbor_gone"]]` – postać znika z wyspy na zawsze, gdy warunek się spełni.
- `"if"` we wpisie planu dnia – wpis obowiązuje tylko wtedy (Lucek przy gołębniku w rozdziale III).
- Drzwi w `make_world.py` / `make_interiors.py`: `show_if` (kiedy w ogóle są), `enter_if` + `closed_text`
  (kiedy da się przejść, np. tylko przy odpływie), `set_flag` (zapamiętanie przejścia), `verb` („Zejdź”).

## Zasady pisania
Ton, długość kwestii i budowa zadań są opisane w `docs/GDD.md` (rozdziały 5.3 i 5.4). Najważniejsze:
krótkie kwestie (1–2 zdania), Wit wybiera intencję, a nie gotowy tekst, wskazówki podajemy przez punkty
orientacyjne, a każdy wybór powinien mieć skutek, który wraca później.
