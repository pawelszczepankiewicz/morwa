extends Control
## Inventory. Left: category tabs shown as pictures, the items in a grid of slots, the quick bar under it.
## Right: Wit with everything he has on, below it a short description of the chosen item.
## Keys: arrows / WASD move in the grid, Tab / Shift+Tab switch the tab, E / Enter use or equip, 1–6 put on the quick bar.
## Pad: stick / D-pad move, LB / RB switch the tab, A use, X quick bar, B close.
## Mouse: click a tab or a slot, double-click uses, right-click puts on the quick bar; click a worn thing to find it.

const TYPE_ORDER := ["weapon", "armor", "ring", "amulet", "potion", "food", "document", "openable", "tool", "misc", "currency"]
const COLS := 7
const ROWS := 5
const GRID_AT := Vector2(8, 48)
const SIDE := Rect2(234, 20, 214, 120)                 # Wit and what he wears
const SLOT_TAB := {"weapon": 1, "armor": 2, "ring": 3, "amulet": 3}

var ui: Node
var _cat := 0
var _ids: Array = []
var _sel: int:
	get:
		return _grid.sel

var _grid: ItemGrid
var _bar: QuickBar
var _tabs: Array = []
var _cat_label: Label
var _wit: AnimatedSprite2D
var _worn := {}                                        # equipment slot -> [frame, picture, name, details]
var _totals: Label
var _name: Label
var _stats: Label
var _desc: Label
var _amber: Label
var _status: Label

var _st_tab: StyleBoxFlat
var _st_tab_on: StyleBoxFlat
var _st_worn: StyleBoxFlat
var _st_bare: StyleBoxFlat


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	_st_tab = ItemGrid.box(Color(0, 0, 0, 0.2), Color(1, 1, 1, 0.06))
	_st_tab_on = ItemGrid.box(Color(0.35, 0.28, 0.18, 0.9), Color("c9a95c"))
	_st_worn = ItemGrid.box(Color(0.14, 0.26, 0.1, 0.75), Color(0.62, 0.83, 0.42, 0.95))
	_st_bare = ItemGrid.box(Color(0, 0, 0, 0.3), Color(1, 1, 1, 0.12))

	var p := UIKit.panel(self, Rect2(12, 8, 456, 254))
	UIKit.title(UIKit.label(p, "Ekwipunek", Rect2(10, 2, 90, 16), UIKit.C_GOLD), 14)
	_cat_label = UIKit.label(p, "", Rect2(100, 3, 130, 14), UIKit.C_DIM)
	_amber = UIKit.label(p, "", Rect2(246, 3, 200, 14), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in Data.CATEGORIES.size():                   # tabs: one picture per category
		var tab := Panel.new()
		tab.position = Vector2(8 + i * 29, 20)
		tab.size = Vector2(27, 24)
		tab.tooltip_text = Data.CATEGORIES[i][0]
		p.add_child(tab)
		_picture(tab, tab.size).texture = Data.icon(Data.CATEGORIES[i][2])
		tab.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_set_cat(i))
		_tabs.append(tab)
	_grid = ItemGrid.new().setup(COLS, ROWS)
	_grid.position = GRID_AT
	p.add_child(_grid)
	_grid.picked.connect(_select)
	_grid.used.connect(_use)
	_grid.marked.connect(func(_i: int) -> void: _say(State.toggle_quick(_grid.current())))
	_bar = QuickBar.new().setup(true)
	_bar.position = Vector2(8, GRID_AT.y + ROWS * ItemGrid.CELL + 4)
	p.add_child(_bar)
	_bar.clicked.connect(func(i: int) -> void:
		if _grid.current() != "":
			_say(State.set_quick(i, _grid.current())))
	var tip := UIKit.hint(p, "1–6: połóż\nna pasku", "X: połóż\nna pasku", Rect2(_bar.position.x + _bar.size.x + 6, _bar.position.y - 1, 56, 26))
	tip.add_theme_font_size_override("font_size", 10)
	tip.add_theme_constant_override("line_spacing", -2)
	_build_worn(p)
	_name = _line(p, Rect2(SIDE.position.x, 142, SIDE.size.x, 14), UIKit.C_GOLD, 13)
	_stats = _line(p, Rect2(SIDE.position.x, 157, SIDE.size.x, 13), UIKit.C_TEXT, 11)
	_desc = UIKit.label(p, "", Rect2(SIDE.position.x, 171, SIDE.size.x, 50), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	_desc.add_theme_font_size_override("font_size", 11)
	_status = _line(p, Rect2(SIDE.position.x, 223, SIDE.size.x, 14), UIKit.C_GOOD, 12)
	UIKit.hint(p, "E: użyj / załóż   1–6: na pasek   Tab: kategoria   Esc: zamknij", "A: użyj / załóż   X: na pasek   LB / RB: kategoria   B: zamknij",
			Rect2(10, 236, 436, 14))
	State.changed.connect(func() -> void:
		if visible:
			refresh())


## Wit as he looks now, and beside him one row for each thing he can have on.
func _build_worn(p: Control) -> void:
	var frame := Panel.new()
	frame.position = SIDE.position
	frame.size = SIDE.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", ItemGrid.box(Color(0, 0, 0, 0.28), Color(1, 1, 1, 0.08)))
	p.add_child(frame)
	_wit = AnimatedSprite2D.new()
	_wit.scale = Vector2(2, 2)
	_wit.position = Vector2(34, 94)
	frame.add_child(_wit)
	var y := 4.0
	for slot: String in State.SLOTS:
		var row := Control.new()
		row.position = Vector2(68, y)
		row.size = Vector2(SIDE.size.x - 72, 24)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_show_slot(slot)
				if ev.double_click and State.equipped.get(slot, "") != "":
					_use_id(State.equipped[slot]))
		frame.add_child(row)
		var box := Panel.new()
		box.size = Vector2(24, 24)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(box)
		var pic := _picture(box, box.size)
		var title := _line(row, Rect2(29, -2, row.size.x - 29, 14), UIKit.C_TEXT, 12)
		var sub := _line(row, Rect2(29, 11, row.size.x - 29, 13), UIKit.C_DIM, 10)
		_worn[slot] = [box, pic, title, sub]
		y += 25.0
	_totals = _line(frame, Rect2(6, 104, SIDE.size.x - 12, 14), UIKit.C_TEXT, 11)
	_totals.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _picture(parent: Control, dims: Vector2) -> TextureRect:
	var pic := TextureRect.new()
	pic.size = dims
	pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pic)
	return pic


## One line of text that is cut with "…" rather than running out of its place.
func _line(parent: Control, rect: Rect2, color: Color, px: int) -> Label:
	var l := UIKit.label(parent, "", rect, color)
	l.add_theme_font_size_override("font_size", px)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size = rect.size
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func open(_arg: Variant) -> void:
	_status.text = ""
	refresh()


func _order(id: String) -> String:
	var it := Data.item(id)
	return "%02d%s" % [TYPE_ORDER.find(it.type), it.name]


func refresh() -> void:
	var types: Array = Data.CATEGORIES[_cat][1]
	_ids = []
	var keys := State.inventory.keys()
	keys.sort_custom(func(a, b) -> bool: return _order(a) < _order(b))
	for id in keys:
		var it := Data.item(id)
		if it.type == "currency":
			continue
		if types.size() > 0 and not types.has(it.type):
			continue
		_ids.append(id)
	for i in _tabs.size():
		_tabs[i].add_theme_stylebox_override("panel", _st_tab_on if i == _cat else _st_tab)
		_tabs[i].get_child(0).modulate = Color.WHITE if i == _cat else Color(1, 1, 1, 0.55)
	_cat_label.text = Data.CATEGORIES[_cat][0]
	_amber.text = UIKit.amber_text()
	var counts := {}
	var marks := {}
	var tags := {}
	for id in _ids:
		counts[id] = State.count(id)
		if State.is_equipped(id):
			marks[id] = "worn"
		if State.quick.has(id):
			tags[id] = str(State.quick.find(id) + 1)
	_grid.set_items(_ids, counts, marks, tags)
	_refresh_worn()
	_show_details(_grid.sel if _ids.size() > 0 else -1)


func _refresh_worn() -> void:
	var look := State.look()
	if _wit.sprite_frames != Data.frames(look):
		_wit.sprite_frames = Data.frames(look)
		_wit.offset = Data.frame_offset(look)
		_wit.play("idle_down")
	for slot: String in _worn:
		var id: String = State.equipped.get(slot, "")
		var w: Array = _worn[slot]
		w[0].add_theme_stylebox_override("panel", _st_worn if id != "" else _st_bare)
		w[1].texture = Data.icon(id) if id != "" else null
		w[2].text = Data.item(id).name if id != "" else "—"
		w[2].add_theme_color_override("font_color", UIKit.C_TEXT if id != "" else UIKit.C_DIM)
		var effect: String = Data.item_stats(id).split(" · wymaga")[0] if id != "" else ""
		w[3].text = State.SLOTS[slot] + (" · " + effect if effect != "" else "")
	_totals.text = "Cios %d   ·   Ochrona %d   ·   Życie %d / %d" % [State.melee_damage(), State.protection(), State.h("hp"), State.h("hp_max")]


## A click on one of the worn things (or an empty place): its tab, with the thing chosen.
func _show_slot(slot: String) -> void:
	_set_cat(SLOT_TAB[slot])
	var at := _ids.find(State.equipped.get(slot, ""))
	if at >= 0:
		_select(at)


## Select a slot by its place in the whole list; the grid scrolls to keep it in view.
func _select(idx: int, sound: bool = true) -> void:
	_grid.select(idx)
	if sound and _ids.size() > 0:
		Audio.sfx("ui_move", 0.02, -16.0)
	_show_details(_grid.sel if _ids.size() > 0 else -1)


func _set_cat(c: int) -> void:
	if c == _cat:
		return
	_cat = wrapi(c, 0, Data.CATEGORIES.size())
	_grid.ids = []
	_grid.sel = 0
	_grid.scroll = 0
	Audio.sfx("ui_move", 0.02, -14.0)
	refresh()


## How much better (or worse) a weapon or armour is than the one worn now.
func _against_worn(id: String) -> int:
	var it := Data.item(id)
	var key: String = {"weapon": "damage", "armor": "protection"}.get(it.type, "")
	var now: String = State.equipped.get(it.type, "") if key != "" else ""
	if key == "" or now == id:
		return 0
	return int(it.get(key, 0)) - (int(Data.item(now).get(key, 0)) if now != "" else 0)


func _show_details(idx: int) -> void:
	if idx < 0 or idx >= _ids.size():
		_name.text = "Pusto"
		_stats.text = ""
		_desc.text = ""
		return
	var id: String = _ids[idx]
	var it := Data.item(id)
	var n := State.count(id)
	_name.text = it.name + (" ×%d" % n if n > 1 else "")
	var text := Data.item_stats(id)
	var diff := _against_worn(id)
	if diff != 0:
		var base := "Obrażenia %d" % it.damage if it.has("damage") else "Ochrona %d" % it.protection
		text = text.replace(base, "%s (%+d)" % [base, diff])
	var color := UIKit.C_TEXT
	if State.is_equipped(id):
		text = "Założone · " + text
		color = UIKit.C_GOOD
	elif State.SLOT_OF_TYPE.has(it.type):
		color = UIKit.C_BAD if State.can_equip(id) != "" else (UIKit.C_GOOD if diff > 0 else UIKit.C_TEXT)
	if int(it.value) > 0:
		text += (" · " if text != "" else "") + "warte %d b" % int(it.value)
	_stats.text = text
	_stats.add_theme_color_override("font_color", color)
	_desc.text = it.get("desc", "")


func _use(idx: int) -> void:
	if idx >= 0 and idx < _ids.size():
		_use_id(_ids[idx])


func _use_id(id: String) -> void:
	var msg := State.use_item(id)
	if msg == "read":
		ui.open_window("document", id)
		return
	if msg.begins_with("talk:"):
		var parts := msg.split(":")
		ui.close_window()
		ui.start_dialogue(parts[1], parts[2])
		return
	_say(msg)


func _say(msg: String) -> void:
	_status.text = msg
	var bad: bool = ["Za mało", "Tego", "Nie", "Pasek jest"].any(func(b: String) -> bool: return msg.begins_with(b))
	_status.add_theme_color_override("font_color", UIKit.C_BAD if bad else UIKit.C_GOOD)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			get_viewport().set_input_as_handled()
			_set_cat(_cat + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1))
		elif event.button_index == JOY_BUTTON_X and _grid.current() != "":
			get_viewport().set_input_as_handled()
			_say(State.toggle_quick(_grid.current()))
		return
	if not (event is InputEventKey) or not event.pressed:
		return
	var k: int = event.physical_keycode
	var step: Vector2i = {KEY_LEFT: Vector2i.LEFT, KEY_A: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_D: Vector2i.RIGHT,
		KEY_UP: Vector2i.UP, KEY_W: Vector2i.UP, KEY_DOWN: Vector2i.DOWN, KEY_S: Vector2i.DOWN}.get(k, Vector2i.ZERO)
	if step != Vector2i.ZERO:
		get_viewport().set_input_as_handled()
		if _grid.move(step.x, step.y):
			_select(_grid.sel)
	elif event.echo:
		return
	elif k == KEY_TAB:
		get_viewport().set_input_as_handled()        # Tab cycles the tabs here (it would close the window)
		_set_cat(_cat + (-1 if event.shift_pressed else 1))
	elif k >= KEY_1 and k < KEY_1 + State.QUICK_SLOTS:
		get_viewport().set_input_as_handled()
		if _grid.current() != "":
			_say(State.set_quick(k - KEY_1, _grid.current()))
	elif k in [KEY_E, KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_use(_sel)
