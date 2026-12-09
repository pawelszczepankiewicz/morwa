extends Control
## Barter with a trader, laid out like the inventory: two grids of slots – your things (sell for half their
## value) and the trader's goods (buy at value) – and the selected item's details with its price on the right.
## Keys: arrows / WASD move (past the edge into the other grid), Tab or LB / RB switch side, E / Enter buy or sell.
## Mouse: click selects, double-click buys or sells.

const COLS := 4
const ROWS := 5

var ui: Node
var _trader := ""
var _side := 1                       # 0 = your things, 1 = the trader's goods

var _title: Label
var _grids: Array = []               # [yours, theirs]
var _heads: Array = []
var _icon: TextureRect
var _name: Label
var _stats: Label
var _desc: Label
var _price: Label
var _amber: Label
var _status: Label


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	var p := UIKit.panel(self, Rect2(12, 8, 456, 254))
	_title = UIKit.title(UIKit.label(p, "", Rect2(10, 2, 260, 16), UIKit.C_GOLD), 14)
	for side in 2:
		var x := 8 + side * (COLS * ItemGrid.CELL + 10)
		_heads.append(UIKit.label(p, ["Twoje rzeczy", "Towar"][side], Rect2(x, 21, COLS * ItemGrid.CELL, 14), UIKit.C_DIM))
		var g := ItemGrid.new().setup(COLS, ROWS)
		g.position = Vector2(x, 38)
		p.add_child(g)
		g.picked.connect(func(i: int) -> void:
			_focus(side)
			_pick(i))
		g.used.connect(func(i: int) -> void:
			_focus(side)
			_act(i))
		_grids.append(g)
	var dx := 8 + 2 * (COLS * ItemGrid.CELL + 10)
	var dw := 446 - dx
	_icon = UIKit.icon_rect(p, Rect2(dx, 22, 40, 40))
	_name = UIKit.label(p, "", Rect2(dx + 44, 26, dw - 44, 30), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	_price = UIKit.label(p, "", Rect2(dx, 64, dw, 14), UIKit.C_GOLD)
	_stats = UIKit.label(p, "", Rect2(dx, 80, dw, 28), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_desc = UIKit.label(p, "", Rect2(dx, 108, dw, 84), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	_amber = UIKit.label(p, "", Rect2(10, 200, 436, 14), UIKit.C_GOLD)
	_status = UIKit.label(p, "", Rect2(10, 218, 436, 14), UIKit.C_GOOD)
	UIKit.hint(p, "E: kup / sprzedaj   Tab: strona   Esc: wyjdź", "A: kup / sprzedaj   LB / RB: strona   B: wyjdź",
			Rect2(10, 236, 436, 14))


func open(trader: Variant) -> void:
	_trader = trader
	_title.text = "Handel: " + Data.npcs[_trader].name
	_status.text = ""
	for g in _grids:
		g.ids = []
		g.sel = 0
		g.scroll = 0
	refresh()
	_focus(1)


func refresh() -> void:
	var amber := State.count("bursztyn")
	for side in 2:
		var source: Dictionary = State.inventory if side == 0 else State.traders[_trader].stock
		var ids := []
		var counts := {}
		var marks := {}
		var keys := source.keys()
		keys.sort_custom(func(a, b) -> bool: return Data.item(a).name < Data.item(b).name)
		for id in keys:
			if Data.item(id).type == "currency" or int(source[id]) <= 0:
				continue
			ids.append(id)
			counts[id] = int(source[id])
			if side == 0 and State.is_equipped(id):
				marks[id] = "dim"                   # worn: take it off before selling
			elif side == 1 and State.buy_price(id) > amber:
				marks[id] = "bad"                   # too dear
		_grids[side].set_items(ids, counts, marks)
	_amber.text = "Twój bursztyn: %d        Bursztyn handlarza: %d" % [amber, int(State.traders[_trader].amber)]
	_describe()


func _focus(side: int) -> void:
	_side = side
	for s in 2:
		_grids[s].active = s == side
		_grids[s].redraw()
		_heads[s].add_theme_color_override("font_color", UIKit.C_TEXT if s == side else UIKit.C_DIM)
	_describe()


func _pick(i: int) -> void:
	_grids[_side].select(i)
	Audio.sfx("ui_move", 0.02, -16.0)
	_describe()


func _describe() -> void:
	var g: ItemGrid = _grids[_side]
	var id := g.current()
	if id == "":
		_icon.texture = null
		_name.text = "Pusto" if _side == 1 else "Nie masz nic na sprzedaż"
		for l in [_price, _stats, _desc]:
			l.text = ""
		return
	var it := Data.item(id)
	_icon.texture = Data.icon(id)
	var n := int(g.counts.get(id, 1))
	_name.text = it.name + (" ×%d" % n if n > 1 else "")
	_stats.text = Data.item_stats(id)
	_desc.text = it.get("desc", "")
	if _side == 0:
		_price.text = "Założone – zdejmij, by sprzedać" if State.is_equipped(id) else "Sprzedasz za: %d b" % State.sell_price(id)
		_price.add_theme_color_override("font_color", UIKit.C_DIM if State.is_equipped(id) else UIKit.C_GOLD)
	else:
		var price := State.buy_price(id)
		_price.text = "Cena: %d b" % price
		_price.add_theme_color_override("font_color", UIKit.C_BAD if price > State.count("bursztyn") else UIKit.C_GOLD)


func _act(i: int = -1) -> void:
	var g: ItemGrid = _grids[_side]
	if i >= 0:
		g.select(i)
	var id := g.current()
	if id == "":
		return
	var msg: String = State.sell(_trader, id) if _side == 0 else State.buy(_trader, id)
	_status.text = msg
	_status.add_theme_color_override("font_color", UIKit.C_GOOD if msg.begins_with("Kupiono") or msg.begins_with("Sprzedano") else UIKit.C_BAD)
	refresh()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		_focus(0 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
		return
	if not (event is InputEventKey) or not event.pressed:
		return
	var k: int = event.physical_keycode
	var step: Vector2i = {KEY_LEFT: Vector2i.LEFT, KEY_A: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_D: Vector2i.RIGHT,
		KEY_UP: Vector2i.UP, KEY_W: Vector2i.UP, KEY_DOWN: Vector2i.DOWN, KEY_S: Vector2i.DOWN}.get(k, Vector2i.ZERO)
	if step != Vector2i.ZERO:
		get_viewport().set_input_as_handled()
		var g: ItemGrid = _grids[_side]
		if g.move(step.x, step.y):
			Audio.sfx("ui_move", 0.02, -16.0)
			_describe()
		elif step.x != 0 and not event.echo:
			var other := 1 - _side                  # walked off the edge: into the other grid, same row
			if (step.x > 0) == (other == 1):
				var o: ItemGrid = _grids[other]
				if not o.ids.is_empty():
					var row: int = (g.sel / COLS) - g.scroll + o.scroll
					var col := 0 if step.x > 0 else COLS - 1
					o.select(mini(row * COLS + col, o.ids.size() - 1))
				_focus(other)
	elif event.echo:
		return
	elif k == KEY_TAB:
		get_viewport().set_input_as_handled()
		_focus(1 - _side)
	elif k in [KEY_E, KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_act()
