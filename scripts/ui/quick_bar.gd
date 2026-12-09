class_name QuickBar
extends Control
## The quick bar: six slots for food, potions and gear – keys 1–6, on the pad the D-pad (the first four).
## One copy sits at the bottom of the screen, another in the inventory, where things are put on it.

signal clicked(i: int)

const CELL := 28                     # slot pitch; the slot itself is CELL - 2
const PAD_KEYS := ["↑", "→", "↓", "←", "", ""]

var _cells: Array = []               # [slot, picture, count, key]
var _st := {}


func setup(with_mouse: bool) -> QuickBar:
	size = Vector2(State.QUICK_SLOTS * CELL - 2, CELL - 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_st = {"empty": ItemGrid.box(Color(0.05, 0.05, 0.08, 0.45), Color(1, 1, 1, 0.1)),
		"full": ItemGrid.box(Color(0.05, 0.05, 0.08, 0.82), Color(0.79, 0.66, 0.36, 0.6)),
		"worn": ItemGrid.box(Color(0.1, 0.2, 0.08, 0.85), Color(0.62, 0.83, 0.42, 0.95))}
	for i in State.QUICK_SLOTS:
		var cell := Panel.new()
		cell.position = Vector2(i * CELL, 0)
		cell.size = Vector2(CELL - 2, CELL - 2)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP if with_mouse else Control.MOUSE_FILTER_IGNORE
		cell.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				clicked.emit(i))
		add_child(cell)
		var pic := TextureRect.new()
		pic.size = cell.size
		pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(pic)
		var n := _small(cell, Rect2(0, cell.size.y - 13, cell.size.x - 2, 12), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		var key := _small(cell, Rect2(2, -3, 12, 12), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
		_cells.append([cell, pic, n, key])
	State.changed.connect(refresh)
	Game.input_device_changed.connect(refresh)
	refresh()
	return self


func _small(cell: Control, rect: Rect2, color: Color, align: HorizontalAlignment) -> Label:
	var l := UIKit.label(cell, "", rect, color, align)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func refresh() -> void:
	for i in _cells.size():
		var id: String = State.quick[i]
		var n := State.count(id) if id != "" else 0
		_cells[i][1].texture = Data.icon(id) if id != "" else null
		_cells[i][1].modulate = Color.WHITE if n > 0 else Color(1, 1, 1, 0.3)       # run out: the place stays kept
		var eaten: bool = id != "" and Data.item(id).type in ["food", "potion"]
		_cells[i][2].text = str(n) if eaten else ""
		_cells[i][2].add_theme_color_override("font_color", UIKit.C_TEXT if n > 0 else UIKit.C_BAD)
		_cells[i][3].text = PAD_KEYS[i] if Game.using_pad else str(i + 1)
		_cells[i][3].modulate.a = 1.0 if id != "" else 0.5
		_cells[i][0].add_theme_stylebox_override("panel", _st.empty if id == "" else (_st.worn if State.is_equipped(id) else _st.full))


## A short blink of the slot that was just used.
func flash(i: int) -> void:
	var cell: Panel = _cells[i][0]
	cell.modulate = Color(2.0, 2.0, 1.6)
	cell.create_tween().tween_property(cell, "modulate", Color.WHITE, 0.3)
