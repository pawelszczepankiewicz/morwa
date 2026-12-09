# MORWA – dokument projektowy (GDD)

> Wersja robocza 0.19 · 2026-12-05 · gra w wersji 0.9.0-beta.2
> Pixel-artowe RPG akcji z widokiem z góry. Zamknięty świat wyspy, frakcje, bohater zaczynający od zera,
> rozwój u nauczycieli. Inspirowane klimatem klasycznych europejskich RPG z przełomu wieków
> – z własnym światem, postaciami i fabułą.

---

## 1. Wizja w trzech zdaniach

Wygnaniec trafia na wyspę, z której nie da się uciec – poza jednym momentem: **Wielkim Odpływem**,
kiedy raz na siedem lat morze cofa się i odsłania kamienną groblę na ląd. Do odpływu zostało **40 dni**,
a każda frakcja na wyspie chce o nim decydować. Gracz musi przetrwać, zdobyć zaufanie, wybrać stronę
– i odkryć, dlaczego tym razem odpływ będzie inny.

**Filary**
1. **Świat się nie skaluje** – silne potwory są silne od początku. Rozwój naprawdę czuć.
2. **Rozwój trzeba wypracować** – punkty nauki wydaje się u nauczycieli w świecie, nie w menu.
3. **Frakcje mają własne interesy** – żadna nie jest „ta dobra”.
4. **Odliczanie** – 40 dni do odpływu porządkuje fabułę w rozdziały i daje jasny cel.
5. **Surowy świat, rubaszny humor** – mroczne tło, żywe, czasem chamskie dialogi.

### Filary w praktyce – co bierzemy z ducha klasyków i jak
| Wartość | Jak na Morwie | Status |
|---|---|---|
| **Żyjący świat** | Pora dnia (1 doba = 24 min gry), noc z latarniami i ogniskiem. Każdy NPC ma plan dnia w danych: praca (Marta przy stawie, Brog przy osełce), przerwa, wieczór przy ognisku, sen; strażnik chodzi na patrol. Budzony NPC reaguje, rozmowy zależą od pory dnia. Odpoczynek przy ognisku. Dalej: karczma, reakcje na broń, kradzież, wejście do cudzej chaty. | ✅ wersja 0.4 (bez reakcji na broń i kradzież) |
| **Od zera do bohatera** | Wit zaczyna słaby, topielec to realne zagrożenie. **Umiejętność widać w animacji:** nowicjusz – wolne, niezgrabne cięcia znad głowy; wprawny – płynne cięcia; mistrz – szybkie serie z pchnięciem. Silni przeciwnicy stoją na mapie od początku. | ✅ animacje zależne od talentu |
| **Bez prowadzenia za rękę** | Żadnych znaczników ani kompasu. Wskazówki w dialogach przez punkty orientacyjne, dziennik pisany słowami Wita. Mapę Wit-kartograf rysuje sam (przybory od Kostka): pokazuje tylko to, co zobaczył, bez znaczników zadań. | ✅ |
| **Eksploracja się opłaca** | Znajdźki: zioła, bursztyn w zakamarkach, skrzynie, ciała poszukiwaczy z notatkami, skrytki na klucz, które składają się w małe historie. | ✅ 13 znajdziek w Przystani |
| **Surowy, brudny klimat** | Wygnańcy, wrakarze topiący statki dla łupu, proszek z kości „na zęby”, grog i kości w karczmie, długi spłacane krwią. Bez baśniowości – także w wyglądzie: postacie o dorosłych proporcjach (mała głowa, długie kończyny), przygaszone, ziemiste barwy, kaptury zamiast spiczastych kapeluszy; czytelna, książkowa czcionka. | ✅ treść, ✅ styl postaci (beta 2) |
| **Wybór frakcji, nieliniowość** | Trzy frakcje z innymi zbrojami, nauczycielami i ścieżką rozdziałów I–III; wspólny finał z wariantami. | zaplanowane |
| **Głosy postaci** | Syntezator mowy jako głosy robocze został porzucony po uwagach z bety (brzmiał źle). Docelowo nagrania: `tools/pipeline/make_voices.py` zapisuje scenariusz (`tools/build/voice_script.csv`: plik, profil, postać, tekst), gra odtwarza każdy plik, który istnieje. Zasada: nie naśladujemy głosów prawdziwych aktorów. | ⏳ czeka na nagrania |
| **Granice świata z fabuły** | Wyspę zamykają rafy i prądy – morze jest ścianą, która ma sens. Grobla wychodzi z wody tylko w Wielki Odpływ. | ✅ |
| **Brak skalowania poziomów** | Przeciwnicy mają stałą siłę; trudne miejsca (wrak przy przypływie, nocne Łachy, później Głębia) bronią się same. | ✅ (rozwijane z treścią) |
| **Gęsta mapa z sekretami** | Skrytki, ciała z notatkami, skrzynie na klucz, bursztyn odsłaniany przez odpływ. Dalej: jaskinie, skróty, półki skalne. | w toku |
| **Logiczny ekosystem** | Kraby skalne wychodzą na Łachy i plaże tylko przy odpływie, grupami; najpierw ostrzegają (szczypce w górę), zignorowane atakują razem. Nocą z morza wychodzą dodatkowe topielce, a wszystkie widzą dalej. Mewy siedzą na plaży i zrywają się, gdy podejdziesz. | ✅ wersja 0.8 |
| **Reakcje otoczenia** | Kradzież przy świadkach, nocny strażnik i łapówka, wyciągnięta broń w obozie (ostrzeżenie → strażnicy atakują), bójki bez zabijania: pobity pada nieprzytomny, można go przeszukać, wstaje po godzinie i pamięta. Pobity przez straż Wit budzi się okradziony. Dalej: wejście do cudzej chaty. | ✅ wersja 0.7 |
| **Rzemiosło przy stanowiskach** | Pieczenie mięsa kraba przy ognisku, napar z mchu i esencja pływów (talent od Ilmy) na stole alchemicznym, z animacją pracy bohatera. Receptury w `data/recipes.json`. Dalej: kuźnia, pancerz krabi. | ✅ wersja 0.9 |
| **Nastrojowa muzyka** | Muzyka adaptacyjna: dzień / noc / walka z płynnymi przejściami. Na razie robocze ścieżki z syntezatora – docelowo kompozycje autora gry (pliki w `assets/music/`, lista w `data/music.json`). | ✅ system; muzyka robocza |

---

## 2. Świat

### Morwa
Skalista wyspa na Mglistym Zalewie, otoczona rafami i zdradliwymi prądami. Żaden statek nie przybije
do brzegu – skazańców zostawia się na łachach piasku w czasie przypływu, resztę drogi przechodzą sami.
Wyspa była kiedyś domem **Ludu Mgieł**, budowniczych Grobli. Od stu lat królestwo **Wilgarii**
zsyła tu wygnańców.

### Wielki Odpływ
Co siedem lat morze cofa się na trzy dni i odsłania **Groblę Przodków** – kamienną drogę na ląd.
Kto zdąży nią przejść, jest wolny. Każdy odpływ to krwawe trzy dni: wszyscy chcą przejść,
a grobla ma tylko jedno wejście.

### Regiony (plan mapy)
| Region | Opis | Kto tam rządzi |
|---|---|---|
| **Przystań** | osada na skraju lasu, miejsce startu; studnia, kilka chat, handel | neutralna |
| **Wieża Odpływu** | stara latarnia przy wejściu na groblę, ufortyfikowana | Strażnicy Grobli |
| **Zatoka Wraków** | wioska zbudowana z kadłubów rozbitych statków | Wrakarze |
| **Mglisty Las** | gęsty las, kamienne kręgi, mgła o świcie | Lud Mgieł |
| **Łachy** | mielizny odsłaniane przez pływy (odpływ 3:30–10:30 i 15:30–22:30), wrak „Szczupaka”, bursztyn wyrzucany przez morze, topielce; przypływ spowalnia | nikt |
| **Serce Pływów** | ruiny pod wyspą (późniejsze rozdziały) | ? |

---

## 3. Bohater

**Wit** – były królewski kartograf, oskarżony o zabójstwo swojego mistrza. Niewinny, ale bez dowodów.
Zna mapy pływów, co później okaże się ważne dla wszystkich frakcji. Na wyspę trafia z niczym:
łachmany, zardzewiały kord, kilka bryłek bursztynu.

---

## 4. Frakcje

| | **Strażnicy Grobli** | **Wrakarze** | **Lud Mgieł** |
|---|---|---|---|
| Kim są | dawni żołnierze i starzy wygnańcy, którzy przejęli groblę | piraci i zbieracze, wabią statki fałszywymi światłami | pierwotni mieszkańcy wyspy |
| Czego chcą | decydować, kto przejdzie odpływ – i brać za to opłatę | zdobyć statek i wypłynąć przez odsłonięte rafy | żeby obcy zniknęli; odpływ to dla nich „Oddech Morza” |
| Przywódca | Komendant **Halbor** | **Ruda Jagna** | Wiedząca **Ilma** (rada starszych) |
| Styl gry | broń ciężka, pancerze, kusze | zręczność, sztylety, łuki, złodziejstwo | magia pływów, łowiectwo |
| Nauczyciel w Przystani | **Brog** (zbrojmistrz) | **Kostek** (paser) | **Ilma** |

Wybór frakcji (koniec rozdziału 1) otwiera: zbroję frakcji, nauczycieli wyższych stopni, wątek fabularny.

### Obozy – każdy w innym stylu
| | **Wieża Odpływu** (Strażnicy) | **Zatoka Wraków** (Wrakarze) | **Kamienne Kręgi** (Lud Mgieł) |
|---|---|---|---|
| Wygląd | kamienna latarnia, mury z palisadą, brama na groblę | chaty z odwróconych kadłubów, pomosty, sieci, maszty jako wieże | kamienne kręgi i ziemianki w mgle, totemy z kości wielorybów |
| Porządek | warty, apele, kary chłosty, racje żywności | rada kapitanów, prawo łupu, długi spłaca się krwią lub bursztynem | starszyzna, rytuały pływów, milczenie wobec obcych |
| Rytm dnia | musztra o świcie, warty nocne | życie nocą (fałszywe światła), sen w dzień | rytuał przy każdym przypływie |
| Muzyka/klimat | werble, wiatr na murach | szanty, mewy, skrzypienie drewna | dudy, szum lasu, pieśni |
| Co oferuje | broń ciężka, kusze, pancerze | handel, złodziejstwo, łodzie | magia pływów, łowiectwo, zioła |

---

## 5. Fabuła (6 rozdziałów)

**Sekret świata (nie zdradzamy wcześnie):** pod Morwą leży **Głębia** – zatopione miasto Ludu Mgieł.
Grobla to nie droga, tylko zapora, a **Serce Pływów** w ruinach co siedem lat „oddycha” – stąd odpływ.
Pod dnem zalewu są złoża bursztynu, o jakich Wilgaria może tylko marzyć. Królewscy alchemicy chcą
zniszczyć Serce, by morze cofnęło się na zawsze. Złoża wtedy wyjdą na wierzch, ale Głębia wypuści wszystkich
topielców, a wyspa umrze. Mistrz Wita odkrył to z map pływów – i dlatego zginął.

| # | Rozdział | Dni | O czym |
|---|---|---|---|
| I | **Wygnaniec** | 1–8 | przybycie, Przystań, trzy frakcje zabiegają o Wita; wybór strony |
| II | **Fałszywe światła** | 9–16 | rozbija się królewski statek; listy z pieczęcią; topielców przybywa |
| III | **Mapa pływów** | 17–24 | Wit mierzy pływy w czterech starych Znakach; odpływ przyjdzie wcześniej i potrwa dłużej |
| IV | **Serce Pływów** | 25–32 | zejście do Głębi; prawdziwe plany przywódców frakcji wychodzą na jaw |
| V | **Flota u raf** | 33–38 | królewska flota czeka na odpływ; Klucz Pływów; sojusz albo samotność |
| VI | **Wielki Odpływ** | 39–40 | trzy dni na grobli; decyzja przy Sercu Pływów; zakończenia |

**Zakończenia:** *Zamknąć Serce* (wyspa odcięta na zawsze, topielce zasypiają) ·
*Oddać Serce koronie* (ułaskawienie i bogactwo, wyspa ginie) ·
*Odwrócić pływ* (morze zalewa groblę razem z flotą – Morwa wolna, ale bez drogi na ląd).
Wariant zależy od frakcji i od tego, kogo Wit ocalił po drodze.

### 5.1 Postacie
| Gdzie | Postacie |
|---|---|
| Przystań | **Ilma** (Wiedząca, wysłanniczka Ludu Mgieł) · **Brog** (zbrojmistrz Strażników) · **Kostek** (paser Wrakarzy) · **Hela** (karczmarka, wdowa) · **Marta Sieciarka** (rybaczka) · **Ślepy Tobiasz** (przeżył dwa odpływy) · **Lucek** (pijak, dłużnik) |
| Wieża Odpływu | Komendant **Halbor** · sierżant **Wiesław „Kamień”** · kwatermistrz **Bodo** · kusznik **Ord** |
| Zatoka Wraków | **Ruda Jagna** · szyper **Krzywonos** · złodziejka **Mila Haczyk** · bosman **Gruby Teo** · płatnerz **Kleszcz** |
| Kamienne Kręgi | starszy **Oskolm** · łowca **Tarn** · **Ivi** (słyszy kamienie) |
| Ląd / tajemnica | lord **Seweryn z Wilgarii** (wrobił Wita) · **Ostatni Budowniczy** (duch w Głębi) |

### 5.2 Zadania
PD = punkty doświadczenia. Wynagrodzenia w bursztynie (b).

**Rozdział I – Wygnaniec**
| Zadanie | Zleceniodawca | Treść | Nagroda |
|---|---|---|---|
| Ląd pod nogami | – (prolog) | przejść łachę i dotrzeć do Przystani przed przypływem | 100 PD |
| Topielce przy Przystani | Ilma | oczyścić okolicę z topielców | 400 PD, 60 b |
| Kości na proszek | Kostek | przynieść 5 kości topielca (nie pytaj, po co) | 150 PD, 40 b |
| Sieci Marty | Marta Sieciarka | odzyskać sieć, w którą zaplątał się topielec przy stawie | 250 PD, codziennie ryba u Marty |
| Dług Heli | Hela | odzyskać dług od Lucka – słowem albo pięścią | 200 PD, 30 b |
| Zaginiony kusznik | sierż. Kamień | kusznik Ord nie wrócił z patrolu na Łachach | 300 PD, poparcie Kamienia |
| Fałszywe światło | Krzywonos | zapalić fałszywą latarnię na cyplu w noc sztormu – albo ostrzec statek | 400 PD + 80 b / poparcie Strażników |
| Haczyk na Haczyk | Mila Haczyk | ukraść klucz kwatermistrza Bodo | 300 PD, nauka otwierania zamków |
| Biały jeleń | Tarn | wytropić jelenia mgieł i nie spłoszyć stada | 300 PD, nauka zdejmowania skór |
| Śpiewające kamienie | Ivi | znaleźć trzy śpiewające kamienie w Mglistym Lesie | 350 PD, Pierścień mgły |
| Kufer z „Szczupaka” | Gruby Teo | wydobyć kufer z wraku zanim wróci przypływ | 300 PD, zawartość kufra |
| Racje dla Wieży | Bodo | dostarczyć ryby do Wieży – albo sprzedać je Wrakarzom | 200 PD, 50 b |
| Notatki Tobiasza | Ślepy Tobiasz | przeczytać mu zapiski z poprzedniego odpływu | 150 PD |
| Skrytka Tobiasza | Ślepy Tobiasz | znaleźć skrytkę, o której mówią zapiski | 400 PD, mapa Łach |
| Pierwsza mapa | Wit (wątek osobisty) | zdobyć papier i atrament, odwiedzić 5 punktów wokół Przystani | 300 PD, mapa okolicy |
| Kto mnie wrobił? | list przy topielcu | początek osobistego wątku – trwa całą grę | 200 PD |
| Próba Strażników | Halbor | zdobyć poparcie 3 strażników i obronić Wieżę przed nocnym atakiem | 1000 PD, pancerz rekruta, frakcja |
| Próba Wrakarzy | Ruda Jagna | zdobyć poparcie 3 wrakarzy i przynieść coś z kwatery Halbora | 1000 PD, kurtka wrakarza, frakcja |
| Próba Mgły | Oskolm | przejść Ścieżkę Mgły nocą, bez broni; poparcie 3 osób z Ludu | 1000 PD, płaszcz mgieł, frakcja |

**Rozdział II – Fałszywe światła**
| Zadanie | Zleceniodawca | Treść | Nagroda |
|---|---|---|---|
| Królewski wrak | przywódca frakcji | dotrzeć pierwszym do skrzyni z pieczęcią na wraku | 800 PD |
| Pieczęć Seweryna | Wit | listy z wraku – trop do człowieka, który go wrobił | 600 PD |
| Głębsza woda | Wiedząca Ilma | topielce w starych królewskich zbrojach wychodzą nocą z morza – napierśnik z herbem (czapla z kotwicą) → Tobiasz pamięta piechotę morską sprzed siedmiu lat → kamienne schody pod wodę na wschodnim krańcu Łach (tylko przy odpływie) | 1000 PD + 200 |
| Pancerz z krabich skorup | Kleszcz | zebrać skorupy wielkich krabów na pancerz | 1500 PD, pancerz krabi |
| Patrol na grobli | Kamień (Strażnicy) | nocny obchód: wschodnia plaża → głowa Grobli → zachodnia plaża; z wody wychodzą topielce w zbrojach; Halbor każe „zapomnieć o herbach” | 1200 PD, awans na strażnika Grobli, Miecz Grobli |
| Statek z kości | Jagna (Wrakarze) | lekka łódź na rafy: 3 żebra wieloryba (Łachy, przy odpływie), smoła od Bodo (120 b dla wrakarza albo kradzież ze skrzyni), żagiel z „Białej Czapli”; Teo buduje przez noc | 1200 PD, prawo łupu, kordelas |
| Pieśń przypływu | Ivi / Oskolm (Lud Mgieł) | śpiewający kamień w trzech miejscach: Łachy przy najniższej wodzie, pod Groblą nocą, pomost w Zatoce przy najwyższej wodzie; trzy zwrotki pieśni | 1200 PD, słuchający, Ząb Oddechu |

**Rozdział III – Mapa pływów**
| Zadanie | Zleceniodawca | Treść | Nagroda |
|---|---|---|---|
| Cztery Znaki | Wit | zmierzyć wodę przy czterech starych Znakach (Wieża, Zatoka, Las, Łachy) przy najniższym odpływie – potrzebne przybory kartografa | 4 × 1500 PD |
| Rachuba Tobiasza (koniec „Czterech Znaków”) | Tobiasz | najpierw „Notatki Tobiasza”; pomiary + zapiski: odpływ przyjdzie 4 dni wcześniej i potrwa dłużej (licznik dni się zmienia) | 2000 PD |
| Gołębie w Przystani | Hela | o świcie z Przystani wylatują gołębie na ląd: Lucek przy gołębniku (tylko świt, rozdz. III) → listy z beczki przy studni → list do „S.” podpisany „H.”: „kartograf żyje”. Wybór: spalić / zatrzymać jako dowód / podrobić („kartograf utonął” – tylko z przyborami kartografa; Seweryn uważa Wita za martwego) | 1200–1500 PD, 80 b |
| Komu powiedzieć? (po „Rachubie Tobiasza”) | Wit | wieść o wcześniejszym odpływie: Halbor (pyta, kto jeszcze wie – wydanie Tobiasza ma skutki), Jagna, Ilma (pierwsza wzmianka o sercu pod wyspą), Kostek (sprzedaje ją całej wyspie) – albo nikomu | 300 PD, 100–150 b |
| Rozkaz z lądu | Halbor (Strażnicy) | nocą, przy wysokiej wodzie, do głowy Grobli przypływa łódź bez światła; skrzynka z pieczęcią Seweryna. Wybór: oddać zamkniętą / złamać pieczęć i przepisać rozkaz (przybory kartografa – lak jak nowy) / zatrzymać oryginał / włożyć z powrotem (Halbor widzi pęknięty lak). Odpis albo oryginał można pokazać Kamieniowi (sojusznik na później). Treść rozkazu zależy od „Gołębi” | 1500 PD, dziesiętnik Wieży, Sygnet dziesiętnika |
| Kradzież map | Jagna (Wrakarze) | mapa raf na skórze foki przy ziemiance Oskolma; Mila zdradza, że między 2 a 5 w Kręgach wszyscy śpią. Zdjąć skórę (Kręgi rano wiedzą) / przerysować przyborami kartografa (nikt się nie dowie, +100 b) / ostrzec Oskolma (zadanie przepada). Jagna chce mapę „pokazać właściwym ludziom” | 1500 PD, sternik Jagny, Pierścień sternika |
| Głos Głębi | Oskolm (Lud Mgieł) | Ivi uczy zwrotki o drzwiach; o świcie, w najniższej wodzie, ze śpiewającym kamieniem na zatopionych schodach. Głębia odpowiada: serce bije za szybko, drzwi otworzą się przy odpływie, „drzwi nie są dla starszych” – i zna mistrza Wita. Powtórzyć Oskolmowi wszystko albo przemilczeć; Ilma też chce wiedzieć | 1500 PD, niosący pieśń, Łuska Głębi |

**Rozdział IV – Serce Pływów** (zaczyna się kilka godzin po zadaniu frakcyjnym III – wykonanym albo nie)
| Zadanie | Zleceniodawca | Treść | Nagroda |
|---|---|---|---|
| Zejście | Ilma | drzwi pod ostatnim stopniem zatopionych schodów otwiera tylko odpływ; w dół do Głębi – zatopionego miasta pod wyspą (komnata Serca, sala Budowniczego, zalane archiwum z Tablicą Budowniczych, topielce z Głębi). Wyjście schodami tylko przy odpływie albo wąskim przejściem pod Kamienne Kręgi (potem drzwi w Kręgach zostają otwarte) | 2500 PD |
| Ostatni Budowniczy | duch w Głębi | rozmowa krok po kroku: Grobla to zapora, Wielki Odpływ to oddech Serca, ląd chce zatrzymać Serce dla bursztynu, a wtedy Głębia wypuści wszystkich topielców; mistrz Wita był tu siedem lat temu i chciał ostrzec króla; Klucz Pływów rozbity na trzy części (droga, rafy, pieśni) | 2000 PD |
| Strażnik Serca | – | kamienny posąg przed Sercem budzi się, gdy Wit wnosi żelazo (albo go uderzy) – walka z bossem; bez broni posąg mówi „Bez żelaza. Przejdź.” (nagroda za słuchanie Głosu i Budowniczego). Przy Sercu trzy puste gniazda | 3000 PD, Oko Strażnika (po walce) |
| Prawdziwe barwy | przywódca frakcji | każdy przywódca ma układ z koroną: Halbor (ułaskawienie i ziemia za bramę), Jagna (list kaperski dla 12 osób na łodzi z kości za mapę raf), Oskolm (zatopione miasto dla Ludu za pieśń drzwi). Współpraca (list żelazny / miejsce na łodzi / obietnica pieśni) albo zdemaskowanie ze świadkiem: Kamień (rozkaz albo list z pieczęcią), Mila → rada u Teo, Tarn → krąg u Ilmy. Zdemaskowany przywódca znika, a frakcję przejmuje Kamień / Teo / Ilma | 2000 PD |

**Rozdział V – Flota u raf** (kilka godzin po „Prawdziwych barwach”: za rafami kotwiczy królewska flota – widać ją z Łach)
| Zadanie | Zleceniodawca | Treść | Nagroda |
|---|---|---|---|
| Klucz Pływów | Budowniczy | trzy części: **kamienny klin** (przycisk do papierów Halbora – oddaje Kamień-komendant albo Halbor sojusznikowi; inaczej kradzież z biurka nocą), **kościana róża** (Jagna oddaje sojusznikowi albo sprzedaje za 400 b; jeśli Jagna uciekła – leży w skrzyni kanclerza na flagowcu), **Kamień pieśni** (Oskolm oddaje sojusznikowi; inaczej kradzież z ziemianki między 2 a 5; jeśli Oskolm odszedł – leży przy Starym Kamieniu). Budowniczy składa je w Klucz | 5000 PD, Klucz Pływów |
| Sojusz albo samotność | Wit | obecni przywódcy Wieży, Zatoki i Kręgu muszą zgodzić się stanąć razem na Grobli. Kamień, Teo i Ilma się zgadzają; Halbor, Jagna i Oskolm odmawiają – trzeba ich obalić tymi samymi świadkami co w „Prawdziwych barwach”, także w obcych frakcjach. Bez kompletu – samotność | 3000 PD, sojusz |
| Ogień na flagowcu | Kamień / Teo / Ilma (wg frakcji) | łódka przy głowie Grobli, tylko nocą → pokład flagowca „Korona Pływów” (żołnierze korony), kajuta kanclerza (odpis rozkazu: mistrz miał zginąć, a Wit zostać wrobiony – koniec „Kto mnie wrobił?”), prochownia na dziobie: lont pali się ~40 minut gry; kto nie zdąży do łódki, ląduje ranny na brzegu. Spalony flagowiec widać z wyspy | 4000 PD (+1000 za ucieczkę) |

**Zwroty akcji (uwaga: zdradza fabułę).** Zagadka biegnąca przez całą grę: kto podpisuje się „H.”? Ślepy Tobiasz widzi.
Tobiasz Hern wydał mistrza Wita siedem lat temu, a liczby z czterech Znaków, które Wit mu dyktuje, ustawiają flotę.
- *Tropy:* ostatni topielec spod Przystani klęka i mówi „nie licz z nim” (cyrkiel mistrza, `topielec_mowi`); kamienie Ivi
  mówią głosem mistrza „on patrzy” (`piesn:master_voice`); Tobiasz w powitaniach widzi kolory; kartka najemnika;
  Hela: papier jest z jej lady; Halbor: to nie moja ręka; rozdz. V: „ominął wiadro”, siennik (`brudnopis_h`).
- *Nocna wizyta* (rozdz. II–III): pierwszy dłuższy sen po raporcie o wraku przerywa dwóch najemników (`State.sleep_until`).
- *Człowiek przy Sercu* (rozdz. VI, `tobiasz_serce`): oddać Klucz / walczyć i osądzić / pokazać cyrkiel. Epilog to pamięta.
- *Ord żyje:* ciało na Łachach jest podłożone; kłamstwo daje zeznanie (dowód dla Kamienia) i kuszę na murach w rozdz. VI.
- *Marta:* topielec w sieci to jej mąż (obrączka: oddać / sprzedać Kostkowi). *Paczka:* Wacław zatrzymuje Wita.
  *Kufer:* rejestr skazańców z datą sprzed zbrodni. *Próba Strażników:* ktoś otworzył bramę od środka, kogo wskazać?
  *Próba Wrakarzy:* Kamień czeka w ciemnej Wieży z fałszywą mapą.

**Rozdział VI – Wielki Odpływ** (kilka godzin po złożeniu Klucza: morze odchodzi, Łachy suche aż po rafy)
| Zadanie | Zleceniodawca | Treść | Nagroda |
|---|---|---|---|
| Trzy dni | – | trzy fale na głowie Grobli (topielce z morza, żołnierze korony z Grobli, w trzeciej dowódca). Sojusz: mniej topielców i wsparcie (bełty z Wieży, harpuny z Zatoki, mgła Kręgu); bez sojuszu pomaga tylko własny obóz. Spalony flagowiec = mniej żołnierzy. Między falami świta kolejny dzień | 5000 PD |
| Serce w twoich rękach | – | z Kluczem przy Sercu: zamknąć / oddać koronie / odwrócić pływ → epilog (wyspa, ludzie, Wit) zależny od sojuszu, obalonych przywódców, Tobiasza, gołębi, Kostka, dowodu niewinności | zakończenie gry |

### 5.3 Zasady pisania dialogów
Własne teksty, ale z warsztatem, który sprawia, że świat w RPG „żyje” i trzyma się razem:

1. **Krótko i w rytmie.** Kwestia NPC to 1–2 zdania (6–20 słów). Dłuższa odpowiedź = 2–4 osobne kwestie,
   nie jeden akapit. Monolog tylko przy ważnym wyjaśnieniu.
2. **Gracz wybiera intencję, nie tekst.** Opcje Wita mają 2–8 słów. Każdy NPC ma stały zestaw tematów:
   *Kim jesteś? · Co to za miejsce? · Kto tu rządzi? · Jak mogę dołączyć? · Masz dla mnie robotę? · Bywaj.*
   Dzięki temu gracz wie, o co pytać, a różnice robią odpowiedzi.
3. **Nowy jest „oznaczony”.** Na pierwszym spotkaniu NPC rozpoznaje przybysza, testuje go drwiną, ostrzeżeniem
   albo żartem z groźbą. Szacunek trzeba zdobyć – ton zmienia się po zadaniach i dołączeniu do frakcji.
4. **Sieć odsyłaczy.** Zlecenia rzadko padają wprost: „pogadaj z…”, „Kostek coś o tym wie”. Miejsca opisujemy
   punktami orientacyjnymi („za studnią”, „przy starym wraku”). Ta sama ważna wskazówka jest u 2–3 osób,
   żeby gracz nie utknął.
5. **Każdy ma zdanie o innych.** Swoi mówią o frakcji z dumą albo z ironią, obcy – przezwiskami
   („szczury z wraków”, „blaszaki z Wieży”, „mgłowcy”). Krótkie, subiektywne opinie o innych NPC = sieć plotek.
6. **Humor surowy, nie głupi.** Sarkazm, deadpan, samoironia, czarny humor o śmierci. Przekleństwa z umiarem.
   Rejestr zależy od mówcy: Strażnicy – urzędowo-wojskowy, Wrakarze – uliczny, Lud Mgieł – oszczędny, obrazowy.
7. **Świat pamięta.** Osobne warianty: pierwsze spotkanie / kolejne, „nie masz jeszcze tego, co chciałem”,
   po wykonaniu zadania, po wyborze frakcji (inna frakcja = chłodniej).
8. **Handlarze, nauczyciele, straż mają stały schemat.** Handel: pytanie o towar → cena w bursztynie →
   „wróć z pełniejszą sakiewką”. Nauka: oferta → 1–2 kwestie „jak to działa” → zachęta. Straż: rosnące ostrzeżenia,
   łapówka negocjowana w kilku krokach.
9. **Spójność danych.** Identyfikatory zadań i flag są wspólne dla wszystkich dialogów (`data/dialogues/*.json`),
   więc każda postać może zareagować na postęp gracza.

### 5.4 Zasady projektowania zadań i prowadzenia historii
1. **Szkielet zadania: hak → próba → komplikacja → powrót.** 3–5 kroków. Komplikacja w środku
   (miejsce puste, ktoś był pierwszy, zleceniodawca coś ukrył). Bez „przynieś 10 skór” bez historii.
2. **Kilka dróg.** Gdzie się da: zapłacić / przekonać / skłamać / ukraść / walczyć. Wybór zmienia cenę,
   dostęp i to, co NPC o nas myśli. Kłamstwo może wyjść na jaw później. Porażka nie zamyka drogi:
   „wróć, jak będziesz miał”.
3. **Zadania się zazębiają.** Jedno odblokowuje drugie, daje dostęp do miejsca albo nauczyciela.
   Przedmioty wracają jako przepustki i dowody („pokaż list z pieczęcią”). Przysługi sumują się w **poparcie**,
   a poparcie trzech osób + próba = przyjęcie do frakcji. Wrogie frakcje wymuszają wybór.
4. **Historia z kawałków.** Tajemnicę Morwy podają różne osoby, każda tylko fragment: plotka u karczmarki,
   pomiar u Tobiasza, sen u Ivi, list przy topielcu. Zapowiedzi (dziwne pływy, częstsze topielce) spłacają się
   rozdziały później. Część pytań zostaje otwarta do końca.
5. **Rozdział zmienia świat.** Po przejściu rozdziału NPC mówią inaczej, część ofert znika, pojawiają się
   nowi przeciwnicy i miejsca. Nowy cel przychodzi od postaci, którą gracz już zna.
6. **Świat zapamiętuje czyny gracza.** NPC komentują, co Wit zrobił, także jeśli nie widzieli tego sami
   („słyszałem, że…”). Kradzież i bijatyka mają stopniowane reakcje: prośba → ostrzeżenie → alarm.
7. **Nagrody z sensem.** Mieszanka: PD, bursztyn, przedmiot do wyboru, **dostęp** (miejsce, nauczyciel,
   frakcja). Ranga zlecenia widać po nagrodzie. Czasem da się wytargować więcej.
8. **Poboczne zadania pracują na fabułę.** Każde ma choć jeden wątek prowadzący do głównej osi:
   artefakt, sojusznika albo informację o pływach, Grobli lub Sewerynie.
9. **Powtarzalne wzorce w danych:** stałe tematy rozmów, warianty zależne od stanu (zrobione / niezrobione /
   brak przedmiotu), towarzysz „prowadź, pójdę za tobą”, blef („Halbor mówił, że…”), plotka zwrotna
   („ktoś mi doniósł”).

---

## 6. Systemy

### 6.1 Atrybuty i rozwój
| Atrybut | Start | Działanie |
|---|---|---|
| Siła | 10 | dodawana do obrażeń broni białej |
| Zręczność | 10 | cios krytyczny +0,5% za punkt ponad 10, szybszy unik (0,7 → 0,3 s), obrażenia lekką bronią (zamiast Siły, jeśli wyższa) |
| Życie | 40 | +10 maks. za poziom |

- **Doświadczenie → poziom:** próg na poziom L+1 = `200 · L · (L+1)` PD → 400, 1200, 2400, 4000, 6000…
- **Za poziom:** +8 **punktów nauki (PN)**, +10 maks. życia (bez leczenia).
- **PN wydaje się tylko u nauczycieli**, zwykle za PN + bursztyn.

### 6.2 Nauczyciele (rozdział 1)
| Co | Koszt | Kto |
|---|---|---|
| Siła +1 / +5 | 1 PN + 10 / 5 PN + 50 bursztynu | Brog |
| Zręczność +1 / +5 | 1 PN + 10 / 5 PN + 50 bursztynu | Ilma |
| Broń jednoręczna – Wprawny | 10 PN + 50 bursztynu | Brog |
| Broń jednoręczna – Mistrz | 20 PN + 150 bursztynu (wymaga Wprawny) | własna frakcja: Brog (Strażnicy), Kleszcz (Wrakarze), Tarn (Lud Mgieł) |

### 6.3 Walka
Walka w czasie rzeczywistym. **Cios trafia, gdy animacja dojdzie do momentu uderzenia.**

- **Serie ciosów:** kolejny cios trzeba wcisnąć w *oknie* pod koniec poprzedniego.
  Wciśnięty za wcześnie – seria się rwie. Talent decyduje o długości serii i szybkości:

  | Stopień | Maks. seria | Szybkość animacji | Okno na kolejny cios | Szansa na krytyk (×1,5) |
  |---|---|---|---|---|
  | Nowicjusz | 2 (niezgrabne cięcia znad głowy) | 85% | ostatnie 40% animacji | 0% |
  | Wprawny | 3 (płynne cięcia) | 110% | ostatnie 55% | 10% |
  | Mistrz | 4 (cięcia + pchnięcie) | 130% | ostatnie 65% | 20% |

- **Obrażenia:** `(broń + Siła) × 100 / (100 + 7 × ochrona celu)`, co najmniej 1. Lekka broń: Siła albo Zręczność, co wyższe.
  Cios trafia najbliższego wroga, drugiego w połowie.
- **Parada:** blok podniesiony do 0,22 s przed ciosem: zero obrażeń, wróg 1,2 s bez równowagi (każdy cios krytyczny).
- **Wrogowie** (`data/enemies.json`): `windup` zamach, `lunge` doskok, `poise` ile ciosów trzeba, by nim zachwiać,
  `guard` tarcza, `charge` szarża, `slam` uderzenie w ziemię, `shoot` kusza, `heavy` cios nie do zablokowania.
- **Leczenie w walce:** co 8 s. **Trudność** (ustawienia) skaluje obrażenia i życie wrogów. Pomiar: `tools/run_test.sh duels`.
- **Blok** (trzymaj Shift): obrażenia z przodu −75%, ruch spowolniony.
- **Unik** (Q): odskok w stronę ruchu (albo do tyłu), krótka nietykalność, odnowienie zależne od Zręczności.
- Pokonani przeciwnicy zostają na ziemi, można ich **przeszukać** (E).

### 6.4 Ekwipunek i handel
- Sloty: **broń**, **zbroja**, **pierścień**, **amulet**. Zbroja zmienia wygląd postaci.
- Broń ma wymagania (Siła). Bez nich nie da się jej założyć.
- **Waluta: bursztyn.** Handlarz sprzedaje po wartości, skupuje za 50%.
- Zakładki: wszystko / broń / zbroje / mikstury i jedzenie / inne.

### 6.5 Przedmioty (rozdział 1)
| Przedmiot | Typ | Parametry | Wartość |
|---|---|---|---|
| Zardzewiały kord | broń | obr. 6 | 10 |
| Topór wrakarza | broń | obr. 11, Siła 13 | 70 |
| Miecz strażnika | broń | obr. 16, Siła 17 | 180 |
| Łachmany wygnańca | zbroja | ochr. 2 | 5 |
| Kurtka wrakarza | zbroja | ochr. 7 | 110 |
| Pancerz strażnika | zbroja | ochr. 14 | 300 |
| Pierścień mgły | pierścień | Zręczność +5 | 120 |
| Suszona ryba | jedzenie | +10 życia | 4 |
| Napar z mchu | mikstura | +25 życia | 15 |
| Esencja pływów | mikstura | +60 życia | 45 |
| Kość topielca | inne | – | 5 |
| Bursztyn | waluta | – | 1 |

### 6.6 Przeciwnicy
| Przeciwnik | Życie | Obrażenia | Ochrona | Dośw. | Łup |
|---|---|---|---|---|---|
| Topielec | 30 | 8 | 2 | 60 | kość topielca, 40%: 3–8 bursztynu |
| Topielec nocny | 30 | 8 | 2 | 60 | jak wyżej; wychodzi z morza tylko nocą |
| Krab skalny | 18 | 5 | 4 | 25 | mięso kraba (80%), skorupa (50%); tylko przy odpływie, broni terytorium |
| Topielec-kapitan | 90 | 13 | 6 | 300 | 20–40 bursztynu, 2 kości; od rozdziału II pilnuje królewskiego wraku |
| *(dalej)* wilk mgieł, krab skalny, wrakarz-bandyta, topielec-kapitan | | | | | |

### 6.7 Zadania i dziennik
- Zadania mają stan (trwa / ukończone / nieudane / nieaktualne) i wpisy w dzienniku. Nieaktualne są próby dwóch
  pozostałych frakcji, kiedy Wit dołączy do jednej.
- Dziennik otwiera się na „Co dalej?” (`scripts/story.gd`): następny krok głównego wątku słowami Wita, z punktami
  orientacyjnymi i porą dnia, bez znaczników na mapie.
- Dialogi z wyborami; wybory mogą mieć warunki (zadanie, przedmiot, flaga) i skutki
  (przedmiot, doświadczenie, zadanie, handel, nauka).

### 6.8 Zapis
Szybki zapis F5 / wczytanie F9: postać, ekwipunek, zadania, flagi, pokonani przeciwnicy,
podniesione przedmioty, pozycja.

---

## 7. Sterowanie
| Klawisz | Akcja |
|---|---|
| WASD / strzałki | ruch |
| Spacja | atak (serie: wciskaj w rytm) |
| Shift (trzymaj) | blok |
| Q | unik |
| E / Enter | rozmowa, przeszukanie, podniesienie, wybór w menu |
| 1–6 | pasek szybkiego użycia (mikstury, jedzenie, broń) |
| I / Tab | ekwipunek |
| C | postać |
| L | dziennik |
| F5 / F9 | szybki zapis / wczytanie |
| Esc | zamknij okno |

---

## 8. Zakres wersji 0.1 (aktualny prototyp)
- [x] Przystań: Ilma, Brog, Kostek; 6 topielców; zadania „Topielce przy Przystani”, „Kości na proszek”, „Kto mnie wrobił?”
- [x] Znajdźki: zioła, bursztyn, skrzynia, ciało poszukiwacza z kartką dziennika i kluczem, skrytka „pod trzema sosnami”
- [x] Atrybuty, poziomy, PN, nauczyciele, talent broni jednoręcznej
- [x] Ekwipunek, wymagania, zmiana wyglądu zbroi, handel bursztynem
- [x] Walka: serie z oknem czasowym, blok, unik, krytyki, łupy z ciał
- [x] Dialogi z wyborami, zadania, dziennik, szybki zapis
- [x] Animacje ataku zależne od talentu (od niezgrabnych do płynnych)
- [x] Dzień/noc (zegar, światło, latarnie, ognisko), odpoczynek przy ognisku i we własnym łóżku w karczmie
- [x] Plany dnia NPC (praca, przerwa, ognisko, sen, patrol), ścieżki omijające przeszkody
- [x] Budzenie śpiących, powitania zależne od pory dnia i postępów
- [x] Nowe postacie: Wacław (Strażnik Grobli), Marta (rybaczka) + zadanie „Sieci Marty”, codzienna ryba
- [x] Muzyka adaptacyjna (dzień / noc / walka) + efekty dźwiękowe (robocze, z syntezatora)
- [x] Mapa wyspy 80×56: Przystań, Skraj Mglistego Lasu, Łachy, Zatoka Wraków; nazwy krain przy wejściu
- [x] Pływy: odpływ dwa razy na dobę odsłania Łachy, przypływ spowalnia (nie rani); odpoczynek „do odpływu”
- [x] Prolog „Ląd pod nogami” – start o świcie na Łachach
- [x] Zatoka Wraków: Ruda Jagna, Gruby Teo, Mila Haczyk; „Próba Wrakarzy” (poparcie 3 osób), „Kufer ze Szczupaka”, „Paczka Mili” (wybór: zajrzeć czy nie)
- [x] Wnętrza i przejścia między scenami: karczma „Pod Mokrym Wiosłem”, Wieża Odpływu
- [x] Twierdza Strażników na cyplu (mury, latarnia, koszary, Grobla), Halbor, Bodo, Kamień; Hela, Tobiasz, Lucek
- [x] Postacie przechodzą między scenami według planu dnia (Halbor i Bodo jedzą wieczorem na dziedzińcu)
- [x] Kradzież: skrzynie mają właścicieli, świadkowie reagują (kara, łapówka albo opinia złodzieja)
- [x] Otwieranie zamków (uczy Mila) – minigra lewo/prawo, pękające wytrychy; nocny strażnik bramy i łapówka
- [x] Finał „Próby Wrakarzy” (mapa pływów Halbora) i „Próba Strażników” (3 poręczenia + nocna obrona Wieży); dołączenie do frakcji
- [x] Zadania: Okłady dla rannych, Zaginiony kusznik, Racje dla Wieży, Dług Heli (siła / grog / zapłata), Notatki Tobiasza
- [x] Broń w ręku / schowana (X), osobne animacje; ludzie reagują na wyciągniętą broń
- [x] Bójki z ludźmi: nieprzytomność zamiast śmierci, przeszukiwanie pobitych, pamięć w dialogach, straż wzywa pomoc
- [x] Ekosystem: kraby skalne (model i animacje z kodu), nocne topielce, mewy
- [x] Rzemiosło: ognisko (gotowanie), stół alchemiczny (napary, esencja), talent alchemii
- [x] Mapa rysowana przez Wita (M): odkrywa się podczas wędrówki, nazwy poznanych krain; zadanie „Pierwsza mapa”
- [x] Kamienne Kręgi (Lud Mgieł): krąg menhirów, ziemianki, żebra wieloryba, mgła nad lasem (najgęstsza o świcie)
- [x] Oskolm, Tarn, Ivi; „Próba Mgły” (poparcie Ilmy, Tarna i Ivi + nocna Ścieżka Mgły bez broni), Płaszcz mgieł; zadania „Skorupy dla Tarna”, „Śpiewające kamienie”
- [x] Rozdział II „Fałszywe światła” zaczyna się kilka godzin po dołączeniu do frakcji: królewski wrak „Biała Czapla” na wschodnich Łachach, topielec-kapitan, „Królewski wrak” (raport u przywódcy – Halbor reaguje podejrzanie), „Pieczęć Seweryna” (list do „komendanta H.”)
- [x] Płatnerz Kleszcz w Zatoce: „Pancerz z krabich skorup” (6 skorup + 100 bursztynu) – nowy wygląd Wita
- [x] Zadania frakcyjne rozdziału II (Patrol na grobli / Statek z kości / Pieśń przypływu) z awansem w frakcji (ranga w karcie postaci) i nagrodą; „Głębsza woda” (topielce w zbrojach, schody pod wodę)
- [x] Rozdział III „Mapa pływów” zaczyna się po raporcie z wraku i zadaniu frakcyjnym: cztery stare Znaki z kreskami pływów, pomiar tylko przy odpływie, „Rachuba Tobiasza” przesuwa Wielki Odpływ o 4 dni
- [x] „Gołębie w Przystani” (śledztwo o świcie, trzy zakończenia); plany dnia NPC mogą mieć warunki (rozdział, flagi)
- [x] Zadania frakcyjne rozdziału III (Rozkaz z lądu / Kradzież map / Głos Głębi) z trzecią rangą; „Komu powiedzieć?” o wcześniejszym odpływie; rozgałęzienia dialogów zależne od sytuacji, praca bohatera w trakcie dialogu (przepisywanie, przerysowywanie), przedmioty otwierane przez dialog, „ktoś patrzy” w obozie
- [x] Cudze kąty we wnętrzach (kwatera Halbora, magazyn Bodo, kąt Heli): ostrzeżenie, po kilku sekundach wyrzucenie pięściami; śpiący nic nie widzą; postacie pamiętają intruza
- [x] Głosy robocze: wszystkie kwestie NPC i Wita (syntezator offline + profile głosu), manifest dla aktorów, F2 wyłącza
- [x] Rozdział IV „Serce Pływów”: Głębia (podziemia z komnatami, wodą, niebieskim światłem, dwoma wyjściami), duch Ostatniego Budowniczego, Strażnik Serca (posąg budzony żelazem albo przejście bez broni), Serce z trzema gniazdami, „Prawdziwe barwy” z obaleniem przywódcy; drzwi z warunkami (rozdział, odpływ), postacie, które odchodzą z wyspy na zawsze
- [x] Rozdział V „Flota u raf”: flota widoczna z Łach, trzy części Klucza Pływów (każda na kilka sposobów, zależnie od przywódcy i strony Wita), sojusz albo samotność (obalanie przywódców także obcych frakcji), „Ogień na flagowcu” (nocna łódka, pokład z żołnierzami korony, dowód niewinności Wita, lont z odliczaniem). Szybszy chód bohatera
- [x] Rozdział VI „Wielki Odpływ”: trzy fale na Grobli (zależne od sojuszu i flagowca), wybór przy Sercu, trzy zakończenia z epilogiem
- [x] Beta 0.9: menu główne i pauzy, 6 miejsc na zapis + szybki + autozapis (z miniaturką), ustawienia dźwięku i grafiki (pełny ekran, rozmiar okna, wierne piksele, vsync, licznik klatek), pad, zgłaszanie błędów F8, pauza przy utracie fokusu, ikona, numer wersji, eksport (macOS/Windows/Linux), instrukcja dla testerów (docs/BETA.md)
- [ ] Mapa całej wyspy, kolejne regiony i frakcje w akcji
- [ ] Magia pływów, łuk, złodziejstwo, łowiectwo
- [ ] Muzyka, dźwięki, portrety w dialogach
