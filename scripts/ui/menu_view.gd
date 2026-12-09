extends Control
## The title menu (when the game starts, over the sleeping island) and the pause menu (Esc):
## continue, new game, save and load slots (with a small picture), settings, back to the title, quit.
## Keyboard (W/S or arrows, E/Enter, Esc, A/D for sliders) and mouse.

var ui: Node
var thumb: Image                       # the screen as it was when the pause menu opened – stored with a save

var _mode := "title"                   # title / pause
var _page := "main"                    # main / save / load / settings / confirm
var _items: Array = []                 # {text, act, on, slot}
var _sel := 0
var _first := 0                        # first visible row of a long list of saves
var _confirm := ""                     # what "Tak" does on the confirm page
var _message := ""
var _shade: ColorRect
var _band: TextureRect
var _title: Label
var _sub: Label
var _box: Control
var _hint: Label

const ROMAN := ["", "I", "II", "III", "IV", "V", "VI"]
const SLOT_NAMES := {"auto": "Autozapis", "auto2": "Wcześniejszy autozapis", "quick": "Szybki zapis", "old": "Poprzednia gra"}
const SLOT_ROWS := 7                   # rows of saves that fit on the page; more of them scroll


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	Game.input_device_changed.connect(func() -> void:
		if visible:
			_refresh())
	_shade = UIKit.cover(self, Color(0, 0, 0, 0))
	_band = TextureRect.new()                 # darker on the left, where the menu is: the island shows on the right
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.03, 0.05, 0.92))
	g.set_color(1, Color(0.02, 0.03, 0.05, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.55, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 480
	gt.height = 16
	_band.texture = gt
	_band.size = size
	_band.stretch_mode = TextureRect.STRETCH_SCALE
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.add_to_group("ui_cover")
	add_child(_band)
	_title = UIKit.label(self, "", Rect2(28, 6, 300, 38), UIKit.C_GOLD)
	UIKit.title(_title, 32)
	_sub = UIKit.label(self, "", Rect2(30, 46, 400, 14), UIKit.C_DIM)
	_box = Control.new()
	_box.position = Vector2(24, 64)
	_box.size = Vector2(432, 186)
	add_child(_box)
	_hint = UIKit.label(self, "", Rect2(24, 252, 360, 14), UIKit.C_DIM)
	UIKit.label(self, Game.version(), Rect2(330, 252, 140, 14), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)


func open(mode: Variant) -> void:
	_mode = String(mode) if mode != null else "pause"
	_message = ""
	_go("main")


# ------------------------------------------------------------ pages
func _go(page: String) -> void:
	_page = page
	_first = 0
	_items = []
	match page:
		"main":
			if _mode == "title":
				_add("Kontynuuj", "continue", State.latest_slot() != "")
				_add("Nowa gra", "new")
				_add("Wczytaj grę", "load_page", State.latest_slot() != "")
				_add("Ustawienia", "settings")
				_add("Sterowanie", "controls")
				_add("Autorzy", "credits")
				_add("Wyjdź z gry", "quit")
			else:
				_add("Wróć do gry", "resume")
				_add("Szybki zapis (F5)", "quicksave", _can_save())
				_add("Wczytaj szybki zapis (F9)", "quickload", State.latest_slot() != "")
				_add("Zapisz grę", "save_page", _can_save())
				_add("Wczytaj grę", "load_page", State.latest_slot() != "")
				_add("Ustawienia", "settings")
				_add("Sterowanie", "controls")
				_add("Zgłoś błąd (F8)", "report")
				_add("Menu główne", "ask_title")
				_add("Wyjdź z gry", "ask_quit")
		"save":
			for id in ["1", "2", "3", "4", "5", "6"]:
				_items.append({"text": "", "act": "save", "on": true, "slot": id})
			_add("Wróć", "back")
		"load":
			var filled: Array = State.SAVE_SLOTS.filter(func(id: String) -> bool: return not State.slot_info(id).is_empty())
			filled.sort_custom(func(a: String, b: String) -> bool: return float(State.slot_info(a).unix) > float(State.slot_info(b).unix))
			for id in filled:
				_items.append({"text": "", "act": "load", "on": true, "slot": id})
			_add("Wróć", "back")
		"settings":
			for a in ["difficulty", "music", "sfx", "voices", "view", "fullscreen", "window_scale", "pixel_perfect", "vsync", "show_fps"]:
				if a == "voices" and not Audio.has_voices():         # no recordings yet: nothing to switch
					continue
				_add("", a, a != "window_scale" or not Game.settings.fullscreen)
			_add("Wróć", "back")
		"confirm":
			_add("Tak", _confirm)
			_add("Nie", "back")
		"controls", "credits":
			_add("Wróć", "back")
	_sel = 0
	while _sel < _items.size() - 1 and not _items[_sel].on:
		_sel += 1
	_refresh()


func _add(text: String, act: String, on: bool = true) -> void:
	_items.append({"text": text, "act": act, "on": on, "slot": ""})


func _can_save() -> bool:
	return Game.can_save()


func _setting_text(act: String) -> String:
	var s: Dictionary = Game.settings
	match act:
		"difficulty": return "Trudność walki:  %s   ← →" % Game.difficulty()[0]
		"music": return "Muzyka:  %d%%   ← →" % roundi(float(s.music) * 100)
		"sfx": return ("Efekty i głosy:  %d%%   ← →" if Audio.has_voices() else "Efekty:  %d%%   ← →") % roundi(float(s.sfx) * 100)
		"voices": return "Głosy postaci:  " + ("włączone" if s.voices else "wyłączone")
		"fullscreen": return "Pełny ekran:  " + ("tak" if s.fullscreen else "nie")
		"view":
			var v: Array = Game.VIEWS[String(s.view)]
			return "Widok:  %s (%d×%d)   ← →" % [v[1], v[0].x, v[0].y]
		"window_scale":
			var k := clampi(int(s.window_scale), 1, Game.max_window_scale())
			return "Rozmiar okna:  %d×%d   ← →" % [Game.view_size().x * k, Game.view_size().y * k]
		"pixel_perfect": return "Wierne piksele:  " + ("tak (ostre)" if s.pixel_perfect else "nie (płynne skalowanie)")
		"vsync": return "Synchronizacja pionowa:  " + ("tak" if s.vsync else "nie")
		"show_fps": return "Licznik klatek:  " + ("pokazuj" if s.show_fps else "ukryj")
	return ""


# ------------------------------------------------------------ drawing
func _refresh_header() -> void:
	_shade.color = Color(0.03, 0.04, 0.07, 0.45 if _mode == "title" else 0.8)
	_band.visible = _mode == "title"
	match _page:
		"main":
			_title.text = "MORWA" if _mode == "title" else "Pauza"
			_sub.text = "Wyspa, której nie było na żadnej mapie" if _mode == "title" else State.clock_text()
		"save":
			_title.text = "Zapisz grę"
			_sub.text = "Wybierz miejsce. Zajęte zostanie nadpisane."
		"load":
			_title.text = "Wczytaj grę"
			_sub.text = "Najnowsze na górze. Autozapis powstaje przy drzwiach i z nowym rozdziałem."
		"settings":
			_title.text = "Ustawienia"
			_sub.text = ""
		"confirm":
			_title.text = "Na pewno?"
			_sub.text = "Niezapisane postępy przepadną."
		"controls":
			_title.text = "Sterowanie"
			_sub.text = "Klawiatura  ·  pad"
		"credits":
			_title.text = "Autorzy"
			_sub.text = "Morwa " + Game.version()


const CONTROLS := "Ruch: W A S D / strzałki  ·  pad: lewa gałka\nAtak (w rytm): Spacja  ·  pad: X\nBlok: Shift  ·  pad: LB      Unik: Q  ·  pad: B\nBroń wyciągnij / schowaj: X  ·  pad: RB\nAkcja, rozmowa, dalej: E / Enter  ·  pad: A\nPasek (mikstury, jedzenie, broń): 1–6  ·  pad: krzyżak\nEkwipunek: I  ·  pad: Y   (kategorie: Tab  ·  pad: LB / RB)\nPostać: C      Dziennik: L\nMapa: M  ·  pad: Select      Pauza i menu: Esc  ·  pad: Start\nSzybki zapis: F5   ·   wczytanie: F9{mac}\nZgłoś błąd: F8"
const CREDITS := "Projekt, fabuła, kod i grafika: zespół Morwy (z pomocą Claude)\nMuzyka: robocze ścieżki – docelowo kompozytor projektu\nModele 3D: KayKit – Kay Lousberg (CC0)\nCzcionki: Alegreya Sans i Alegreya SC – Huerta Tipográfica (SIL Open Font License)\nNarzędzia: Godot, Blender, Python, ffmpeg\n\nDziękujemy testerom bety!"


func _refresh() -> void:
	_refresh_header()
	for c in _box.get_children():
		c.queue_free()
	if _page in ["controls", "credits"]:
		var t := UIKit.label(_box, CONTROLS.replace("{mac}", "   (MacBook: fn + F5, fn + F9)" if OS.get_name() == "macOS" else "")
				if _page == "controls" else CREDITS, Rect2(4, 0, 424, 164), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var slots := _page in ["save", "load"]
	var row_h := 26 if slots else 18
	var top := 168 if _page in ["controls", "credits"] else 0
	var rows := SLOT_ROWS if slots else _items.size()
	_first = clampi(_first, maxi(0, _sel - rows + 1), _sel)           # scroll just enough to show the chosen row
	if _first > 0:
		UIKit.label(_box, "↑", Rect2(438, top, 12, 14), UIKit.C_DIM)
	if _first + rows < _items.size():
		UIKit.label(_box, "↓", Rect2(438, top + (rows - 1) * row_h + 6, 12, 14), UIKit.C_DIM)
	for i in range(_first, mini(_items.size(), _first + rows)):
		var it: Dictionary = _items[i]
		var row := Control.new()
		row.position = Vector2(0, top + (i - _first) * row_h)
		row.size = Vector2(432 if slots else 220, row_h - 2)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_entered.connect(func() -> void:
			if it.on and _sel != i:
				_sel = i
				_refresh())
		row.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_sel = i
				_activate()
			elif slots and ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_move(1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		_box.add_child(row)
		var bg := ColorRect.new()
		bg.size = row.size
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.color = Color(0.95, 0.8, 0.4, 0.16) if i == _sel else Color(0, 0, 0, 0.25 if slots else 0.0)
		row.add_child(bg)
		var col: Color = (UIKit.C_GOLD if i == _sel else UIKit.C_TEXT) if it.on else UIKit.C_DIM
		if slots and it.slot != "":
			_slot_row(row, it, col)
		else:
			var text: String = it.text if it.text != "" else _setting_text(it.act)
			var l := UIKit.label(row, ("› " if i == _sel else "  ") + text, Rect2(4, 1, row.size.x - 8, 14), col)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var keys := UIKit.k("W/S: wybór  ·  E: zatwierdź", "góra/dół: wybór  ·  A: zatwierdź")
	if _page == "settings":
		keys += UIKit.k("  ·  A/D: zmień", "  ·  ← →: zmień")
	if not (_page == "main" and _mode == "title"):
		keys += UIKit.k("  ·  Esc: wróć", "  ·  B: wróć")
	_hint.text = _message if _message != "" else keys


func _slot_row(row: Control, it: Dictionary, col: Color) -> void:
	var id: String = it.slot
	var m := State.slot_info(id)
	var name: String = SLOT_NAMES.get(id, "Miejsce " + id)
	var png := ProjectSettings.globalize_path(State.slot_path(id).replace(".json", ".png"))
	if not m.is_empty() and FileAccess.file_exists(png):
		var pic := TextureRect.new()
		pic.texture = ImageTexture.create_from_image(Image.load_from_file(png))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.position = Vector2(1, 1)
		pic.size = Vector2(39, 22)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pic)
	var top := UIKit.label(row, name, Rect2(46, -2, 200, 14), col)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var details := "— puste —"
	if not m.is_empty():
		var ch := int(m.get("chapter", 1))
		details = "Rozdział %s  ·  %s  ·  poziom %d" % [ROMAN[clampi(ch, 1, 6)], String(m.get("clock", "")).replace("  ·  ", ", "), int(m.get("level", 1))]
		if String(m.get("place", "")) != "":
			details += "  ·  " + m.place
	var d := UIKit.label(row, details, Rect2(46, 11, 380, 12), UIKit.C_DIM)
	d.add_theme_font_size_override("font_size", 11)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not m.is_empty() and String(m.get("saved_at", "")) != "":
		var when := UIKit.label(row, String(m.saved_at).substr(0, 16).replace("T", " "), Rect2(310, 0, 118, 12), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		when.add_theme_font_size_override("font_size", 11)
		when.size = Vector2(118, 12)              # the bigger font had stretched it past the row
		when.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:      # pad: the same as the keys
		get_viewport().set_input_as_handled()
		var pk := UIKit.pad_key(event)
		if event.is_action_pressed("ui_cancel"):                              # Start
			pk = KEY_ESCAPE
		if pk != 0:
			var ev := InputEventKey.new()
			ev.physical_keycode = pk as Key
			ev.pressed = true
			_input(ev)
		return
	if not (event is InputEventKey) or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	if _mode == "pause" and not event.echo and (event.is_action("quicksave") or event.is_action("quickload")):
		var act := "quicksave" if event.is_action("quicksave") else "quickload"      # F5 / F9 work in the pause menu too
		_go("main")
		_sel = _items.map(func(i) -> String: return i.act).find(act)
		_activate()
		return
	var k: int = event.physical_keycode
	if k in [KEY_W, KEY_UP]:
		_move(-1)
	elif k in [KEY_S, KEY_DOWN]:
		_move(1)
	elif k in [KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT] and _page == "settings":
		_adjust(_items[_sel].act, -1 if k in [KEY_A, KEY_LEFT] else 1)
	elif k in [KEY_E, KEY_ENTER, KEY_SPACE] and not event.echo:
		_activate()
	elif k == KEY_ESCAPE and not event.echo:
		if _page != "main":
			_go("main")
		elif _mode == "pause":
			ui.close_window()


func _move(d: int) -> void:
	for _n in _items.size():
		_sel = wrapi(_sel + d, 0, _items.size())
		if _items[_sel].on:
			break
	Audio.sfx("ui_open", 0.1, -16.0)
	_refresh()


func _adjust(act: String, d: int) -> void:
	var s: Dictionary = Game.settings
	match act:
		"difficulty":
			s[act] = Game.DIFFICULTY_ORDER[wrapi(Game.DIFFICULTY_ORDER.find(String(s.get("difficulty", "normal"))) + d, 0, 3)]
		"music", "sfx":
			s[act] = clampf(snappedf(float(s[act]) + 0.1 * d, 0.1), 0.0, 1.0)
		"window_scale":
			s[act] = clampi(int(s[act]) + d, 1, Game.max_window_scale())
		"view":
			s[act] = Game.VIEW_ORDER[wrapi(Game.VIEW_ORDER.find(String(s[act])) + d, 0, Game.VIEW_ORDER.size())]
		"voices", "fullscreen", "pixel_perfect", "vsync", "show_fps":
			s[act] = not s[act]
		_:
			return
	Game.save_settings()
	if act == "fullscreen":
		_go("settings")                     # the window size row turns on/off
		_sel = _items.map(func(i) -> String: return i.act).find("fullscreen")
	_refresh()


func _activate() -> void:
	var it: Dictionary = _items[_sel]
	if not it.on:
		return
	_message = ""
	match it.act:
		"continue":
			Game.load_slot(State.latest_slot())
		"new":
			ui.close_window()
			Game.show_title = false
			if not State.flag("intro_shown"):
				ui.open_window("intro")           # a few pages of story, then the island
		"resume":
			ui.close_window()
		"quicksave":
			ui.close_window()
			Game.quick_save(thumb)
		"quickload":
			Game.quick_load()
		"save_page":
			_go("save")
		"load_page":
			_go("load")
		"settings":
			_go("settings")
		"controls", "credits":
			_go(it.act)
		"report":
			ui.close_window()
			ui.open_report.call_deferred()
		"save":
			if Game.save_to(it.slot, thumb):
				_refresh()
				_message = "Zapisano: Miejsce %s" % it.slot
				_refresh()
		"load":
			Game.load_slot(it.slot)
		"difficulty", "music", "sfx", "voices", "view", "fullscreen", "window_scale", "pixel_perfect", "vsync", "show_fps":
			_adjust(it.act, 1)
		"ask_title":
			_confirm = "title"
			_go("confirm")
		"ask_quit":
			_confirm = "quit"
			_go("confirm")
		"title":
			Game.to_title()
		"quit":
			get_tree().quit()
		"back":
			_go("main")
