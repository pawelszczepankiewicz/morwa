extends Control
## The opening of a new game: a few short pages on who Wit is and how he came to Morwa,
## then the island and the first chapter. E / Enter / A: next page · Esc / B: skip.

var ui: Node
var _title: Label
var _text: Label
var _hint: Label
var _page := 0
var _box: Control

const PAGES := [
	["Królewski kartograf",
		"Przez dwanaście lat Wit rysował mapy dla korony Wilgarii: wybrzeża, rzeki, mielizny. I pływy – bo jego mistrz liczył wodę tak, jak inni liczą pieniądze, i nauczył go tego samego.\n\nMistrz miał stanąć przed królem z czymś, czego nikomu nie pokazał. Nie zdążył."],
	["Wyrok",
		"Mistrza znaleziono martwego nad jego własnymi mapami. Wita znaleziono przy ciele.\n\nSąd nie trwał długo. Ktoś na dworze bardzo chciał, żeby nie trwał.\n\nZa takie zbrodnie nie wiesza się kartografów. Wysyła się ich na Morwę."],
	["Morwa",
		"Wyspa, której nie ma na żadnej mapie. Otaczają ją rafy i prądy; łodzie skazańców podpływają tylko przy odpływie, zostawiają ludzi na mieliznach i uciekają, zanim wróci woda.\n\nRaz na siedem lat morze cofa się tak daleko, że z dna wychodzi kamienna grobla na ląd. Mówią na to Wielki Odpływ.\n\nDo następnego zostało czterdzieści dni."],
	["Łachy, o świcie",
		"Łódź odbiła, zanim słońce wyszło znad wody. Strażnik krzyknął jeszcze przez ramię: na północ, do Przystani – i nie oglądaj się na morze.\n\nWit ma łachmany, zardzewiały kord, kilka bryłek bursztynu.\n\nI czterdzieści dni."],
]


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	UIKit.cover(self, Color(0.03, 0.04, 0.07, 0.9))
	_box = Control.new()
	_box.size = size
	add_child(_box)
	_title = UIKit.title(UIKit.label(_box, "", Rect2(40, 40, 400, 24), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER), 20)
	_text = UIKit.label(_box, "", Rect2(70, 76, 340, 150), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_text.add_theme_constant_override("line_spacing", 2)
	_hint = UIKit.label(self, "", Rect2(40, 244, 400, 14), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	Game.input_device_changed.connect(func() -> void:
		if visible:
			_show_hint())


func open(_arg: Variant) -> void:
	_page = 0
	_show()


func _show() -> void:
	_title.text = PAGES[_page][0]
	_text.text = PAGES[_page][1]
	_show_hint()
	_box.modulate.a = 0.0
	create_tween().tween_property(_box, "modulate:a", 1.0, 0.6)


func _show_hint() -> void:
	var last := _page == PAGES.size() - 1
	_hint.text = UIKit.k("E: %s   ·   Esc: pomiń" % ("na wyspę" if last else "dalej"),
			"A: %s   ·   B: pomiń" % ("na wyspę" if last else "dalej"))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var k := 0
	if event is InputEventKey and event.pressed and not event.echo:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		k = {JOY_BUTTON_A: KEY_E, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_START: KEY_ESCAPE}.get(event.button_index, 0)
	elif not (event is InputEventJoypadMotion):
		return
	get_viewport().set_input_as_handled()                 # nothing else happens while the story is told
	if k in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if _page < PAGES.size() - 1:
			_page += 1
			_show()
		else:
			finish()
	elif k == KEY_ESCAPE:
		finish()


## Onto the island: the first chapter begins (banner, first quest).
func finish() -> void:
	ui.close_window()
	var w := get_tree().get_first_node_in_group("world")
	if w and not State.flag("intro_shown"):
		w.intro()
