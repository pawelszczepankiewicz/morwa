extends Control
## The end of the game: the choice at the Heart of Tides, then what became of the island, its people and Wit.
## Every page is put together from what the player did on the way (flags), so no two endings read the same.

var ui: Node
var _title: Label
var _text: Label
var _hint: Label
var _pages: Array = []
var _i := 0

const TITLES := {"zamknac": "Zamknięte Serce", "oddac": "Serce oddane koronie", "odwrocic": "Odwrócony pływ"}


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	UIKit.cover(self, Color(0.04, 0.05, 0.08, 0.97))
	_title = UIKit.title(UIKit.label(self, "", Rect2(40, 18, 400, 22), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER), 18)
	_text = UIKit.label(self, "", Rect2(52, 52, 376, 180), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_hint = UIKit.label(self, "", Rect2(40, 244, 400, 14), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	Game.input_device_changed.connect(func() -> void:
		if visible and not _pages.is_empty():
			_show())


func open(ending: Variant) -> void:
	_pages = pages(String(ending))
	_i = 0
	_show()


func _show() -> void:
	_title.text = _pages[_i][0]
	_text.text = _pages[_i][1]
	_hint.text = UIKit.k("E: dalej", "A: dalej") if _i < _pages.size() - 1 \
			else UIKit.k("E / R: menu główne   ·   F9: wczytaj zapis", "A: menu główne   ·   Y: wczytaj zapis")


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var k := 0
	if event is InputEventKey and event.pressed and not event.echo:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:              # pad: A = on, Y = load the last save
		k = {JOY_BUTTON_A: KEY_E, JOY_BUTTON_Y: KEY_F9}.get(event.button_index, 0)
	elif not (event is InputEventJoypadMotion):
		return
	get_viewport().set_input_as_handled()                                 # nothing gets past the ending
	var last := _i == _pages.size() - 1
	if k in [KEY_E, KEY_ENTER, KEY_SPACE] and not last:
		_i += 1
		_show()
	elif k in [KEY_R, KEY_E, KEY_ENTER] and last:
		ui.close_window()
		Game.to_title()
	elif k == KEY_F9 and _i == _pages.size() - 1:
		ui.close_window()
		Game.quick_load()


static func f(name: String) -> bool:
	return State.flag(name)


## [title, text] pages for one of the three endings: "zamknac", "oddac", "odwrocic".
static func pages(e: String) -> Array:
	var out: Array = []
	# --- the choice
	var main: String = {
		"zamknac": "Klucz obraca się w lewo. Serce zwalnia, aż bije tak cicho, że słychać już tylko wodę.\n\nMorze wraca – i nie odchodzi więcej. Grobla znika pod falami na zawsze. Topielce kładą się na dnie i zasypiają.\n\nFlota czeka jeszcze tydzień, potem podnosi kotwice. Morwa jest odcięta od świata. I od korony.",
		"oddac": "Klucz obraca się w prawo. Serce staje.\n\nPrzez chwilę jest cicho. Potem morze cofa się dalej, niż ktokolwiek widział – i nie wraca. Na dnie zalewu błyszczy bursztyn, którego jest więcej niż kamieni.\n\nA z Głębi, stopień po stopniu, wychodzą wszyscy, których morze wzięło przez tysiąc lat.",
		"odwrocic": "Klucz obraca się w kółko, tak jak Budowniczy kazał nigdy go nie obracać. Serce bierze oddech – i wydycha całe morze naraz.\n\nFala idzie przez Łachy, przez Groblę, przez szalupy i przez samą flotę. Kiedy woda opada, nie ma Grobli i nie ma floty.\n\nMorwa jest wolna. Ale drogi na ląd nie ma już żadnej.",
	}[e]
	if e == "oddac":
		main += "\n\nFlota zabiera tych, którzy zdążą dobiec do szalup. Morwa umiera w ciągu jednej nocy."
	if e == "odwrocic" and f("flagship_burned"):
		main += " Spalony flagowiec idzie na dno pierwszy."
	out.append([TITLES[e], main])

	# --- the island
	var isle: String
	if e == "oddac":
		isle = "Z wyspy zostają kamienie, bursztyn i ślady stóp na dnie zalewu. Królewscy alchemicy liczą skarb. Nikt nie liczy topielców, którzy idą w stronę lądu."
	elif f("alliance"):
		isle = "Na Grobli stała cała wyspa – i cała wyspa przeżyła. Pierwszej zimy Wieża, Zatoka i Krąg dzielą się rybami, drewnem z wraków i opałem.\n\nKłócą się co wieczór. Ale przy jednym ogniu."
	else:
		isle = "Grobli broniło niewielu. Po odpływie każdy obóz zamyka się w swoim kącie wyspy, licząc zmarłych i licząc cudze winy.\n\nPierwsza zima jest bardzo długa."
	out.append(["Morwa", isle])

	# --- the people
	var people: PackedStringArray = []
	if f("kamien_commander"):
		people.append("Kamień dowodzi Wieżą. Co wieczór pije z Grubym Teo i obaj twierdzą, że tylko się kłócą.")
	elif not f("halbor_gone"):
		people.append("Halbor otworzył bramę ludziom z lądu." + (" Odpłynął z nimi na pierwszej szalupie." if e == "oddac" else " Czekał na szalupę, która nie przypłynęła."))
	if f("jagna_gone"):
		people.append("Jagna nie wróciła z floty. Mówią, że dowodzi dziś królewskim okrętem – i że nie lubi o tym rozmawiać.")
	else:
		people.append("Jagna przeprowadziła łódź z kości przez rafy. Dwunastu ludzi, ani jednego więcej.")
	if f("oskolm_gone"):
		people.append("Oskolm nie wrócił znad Starego Kamienia. Ivi mówi, że czasem słyszy go w szumie kamieni.")
	else:
		people.append({"zamknac": "Oskolm czekał przy schodach na drzwi, które się nie otworzyły.",
			"oddac": "Oskolm zszedł do Głębi pierwszy. Nikt go więcej nie widział.",
			"odwrocic": "Oskolm patrzył na falę i śpiewał. Nikt nie wie, czy ze strachu, czy z radości."}[e])
	if f("ilma_leader"):
		people.append("Ilma prowadzi Krąg. Uczy dzieci pieśni – wszystkich zwrotek, także tej o drzwiach.")
	if f("tobiasz_mercy"):
		people.append("Tobiasz Hern siedzi u Heli, na swoim starym miejscu. Nikt go nie prowadzi za łokieć. Wszyscy wiedzą, że widzi.")
	elif f("tobiasz_spared"):
		people.append("Tobiasza Herna nikt więcej nie widział. Hela mówi, że on na pewno widzi wszystkich.")
	elif f("tobiasz_killed"):
		people.append("Tobiasz Hern leży przy schodach do Serca. Na kamieniu nie ma imienia, tylko kreska, jak na Znaku.")
	elif f("tobiasz_bought"):
		people.append("Tobiasz Hern dostał swój dom z oknem. Okno wychodzi na suche dno morza.")
	elif f("halbor_knows_tobiasz") and not f("halbor_gone"):
		people.append("Ślepy Tobiasz zniknął w noc przed odpływem. Halbor mówił, że ślepiec za dużo gadał.")
	else:
		people.append("Ślepy Tobiasz wciąż liczy pływy na palcach. Twierdzi, że następny raz policzy jeszcze lepiej.")
	if f("ord_promise") and not f("ord_betrayed"):
		people.append("Ord wrócił na mury. Wacław nie odezwał się do niego ani słowem przez miesiąc. Potem przyniósł mu zupę.")
	elif f("ord_betrayed"):
		people.append("Wacław codziennie czyści jedną kuszę za dużo.")
	if f("seweryn_thinks_dead"):
		people.append("Na lądzie wciąż myślą, że kartograf utonął. Hela nikomu nie mówi, kto podrobił list.")
	if f("ebb_public"):
		people.append("Kostek zarobił na wieści o odpływie więcej niż przez dziesięć lat handlu. Przegrał wszystko w kości w tydzień.")
	if f("mila_saw"):
		people.append("Mila Haczyk siedzi w radzie kapitanów. Nikt nie wie, kiedy śpi.")
	people.append({"zamknac": "Ostatni Budowniczy zasnął przy Sercu. Tym razem bez strażnika.",
		"oddac": "Ostatni Budowniczy patrzył, jak Serce staje. Potem nie było już czego pilnować.",
		"odwrocic": "Ostatni Budowniczy pierwszy raz się uśmiechnął. Potem rozwiał się jak mgła o świcie."}[e])
	out.append(["Ludzie", "\n".join(people)])

	# --- Wit
	var wit: String = {
		"zamknac": "Wit nigdy nie wraca na ląd. Rysuje mapy Morwy – dokładniejsze niż wszystkie mapy królestwa razem wzięte.",
		"oddac": "Wit wraca na ląd z ułaskawieniem z pieczęcią kanclerza i sakwą bursztynu.",
		"odwrocic": "Wit zostaje na wyspie, która nie ma już drogi na ląd. Pierwszą mapę nowej Morwy podpisuje własnym imieniem.",
	}[e]
	if f("proof_master"):
		wit += {"zamknac": "\n\nOdpis rozkazu kanclerza leży w jego skrzyni. Może kiedyś ktoś z lądu przypłynie go przeczytać.",
			"oddac": "\n\nZ odpisem rozkazu w kieszeni idzie prosto do króla. Kanclerz wie, że Wit go ma. Żaden z nich nie śpi spokojnie.",
			"odwrocic": "\n\nOdpis rozkazu kanclerza wrzuca do ognia. Na wyspie bez drogi na ląd nikt już go o nic nie oskarży."}[e]
	else:
		wit += "\n\nCzy zabił swojego mistrza? Na lądzie wciąż tak mówią. Wit przestał im odpowiadać."
	out.append(["Wit, kartograf", wit])
	out.append(["Koniec", "Morwa\n\nGra o wyspie, której nie było na żadnej mapie.\n\nDzień %d · poziom %d" % [State.day(), State.h("level")]])
	return out
