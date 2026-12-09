extends Control
## Lockpicking: turn the pick left or right in the right order. A mistake resets the lock
## and may snap the pick. The combination stays the same, so you can learn it.

const BREAK_CHANCE := 0.3

var ui: Node
var _box: Node
var _code := ""
var _pos := 0

var _title: Label
var _pins: Label
var _status: Label


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	var p := UIKit.panel(self, Rect2(110, 70, 260, 124))
	_title = UIKit.label(p, "", Rect2(10, 6, 240, 14), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_pins = UIKit.label(p, "", Rect2(10, 28, 240, 24), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_pins.add_theme_font_size_override("font_size", 20)
	_status = UIKit.label(p, "", Rect2(10, 58, 240, 30), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_CENTER, true)
	UIKit.hint(p, "←  /  →  przekręć wytrych      Esc  przerwij", "←  /  →  przekręć wytrych      B  przerwij",
			Rect2(10, 96, 240, 14), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func open(box: Variant) -> void:
	_box = box
	_code = box.lock_code
	_pos = 0
	_title.text = box.label
	_status.text = "Wytrychy: %d. Słuchaj, jak klika." % State.count("wytrych")
	_status.add_theme_color_override("font_color", UIKit.C_DIM)
	_refresh()


func _refresh() -> void:
	var t := ""
	for i in _code.length():
		t += ("• " if i < _pos else "· ")
	_pins.text = t.strip_edges()


func _try(dir: String) -> void:
	if dir == _code[_pos]:
		_pos += 1
		Audio.sfx("ui_move", 0.05, -4.0)
		_refresh()
		if _pos >= _code.length():
			Audio.sfx("coin")
			ui.close_window()
			_box.unlock_done()
		return
	_pos = 0
	_refresh()
	Audio.sfx("block", 0.1, -8.0)
	if randf() < BREAK_CHANCE:
		State.remove_item("wytrych")
		if State.count("wytrych") == 0:
			State.notify.emit("Wytrych pękł. To był ostatni.", State.C_BAD)
			ui.close_window()
			return
		_status.text = "Trzask! Wytrych pękł. Zostało: %d." % State.count("wytrych")
		_status.add_theme_color_override("font_color", UIKit.C_BAD)
	else:
		_status.text = "Zapadka wróciła. Od początku."
		_status.add_theme_color_override("font_color", UIKit.C_DIM)


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = event.physical_keycode
	if k in [KEY_LEFT, KEY_A]:
		get_viewport().set_input_as_handled()
		_try("L")
	elif k in [KEY_RIGHT, KEY_D]:
		get_viewport().set_input_as_handled()
		_try("R")
