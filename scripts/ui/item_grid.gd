class_name ItemGrid
extends Control
## A grid of item slots shared by the inventory and the trade window: picture, count in the corner,
## a coloured frame (selected / worn) and dimmed pictures for things you cannot sell or afford.
## Scrolls by rows. The window that owns it handles the keys and the pad (move, select); the grid reports clicks.

signal picked(idx: int)              # clicked: select it
signal used(idx: int)                # double-clicked: use / buy / sell
signal marked(idx: int)              # right-clicked

const CELL := 31                     # slot pitch; the slot itself is CELL - 2

var cols := 7
var rows := 5
var ids: Array = []
var counts := {}                     # id -> number shown in the corner (when more than one)
var marks := {}                      # id -> "worn" (green frame), "dim" (faded), "bad" (reddish: too dear)
var tags := {}                       # id -> a small note in the top right corner (its place on the quick bar)
var sel := 0
var scroll := 0                      # first visible row
var active := true                   # the grid the keys work in: its selection is gold, otherwise grey

var _cells: Array = []
var _up: Label
var _down: Label
var _st := {}


func setup(c: int, r: int) -> ItemGrid:
	cols = c
	rows = r
	size = Vector2(c * CELL, r * CELL)
	_st = {"cell": box(Color(0, 0, 0, 0.28), Color(1, 1, 1, 0.07)),
		"sel": box(Color(0.35, 0.28, 0.18, 0.9), Color("c9a95c")),
		"idle": box(Color(0.22, 0.2, 0.17, 0.7), Color(0.6, 0.55, 0.45, 0.5)),
		"worn": box(Color(0.14, 0.26, 0.1, 0.75), Color(0.62, 0.83, 0.42, 0.95))}
	for i in c * r:
		var cell := Panel.new()
		cell.position = Vector2(i % c, i / c) * CELL
		cell.size = Vector2(CELL - 2, CELL - 2)
		add_child(cell)
		var pic := TextureRect.new()
		pic.size = cell.size
		pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(pic)
		var n := UIKit.label(cell, "", Rect2(0, cell.size.y - 13, cell.size.x - 2, 12), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		n.add_theme_font_size_override("font_size", 10)
		n.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08))
		n.add_theme_constant_override("outline_size", 3)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge := Polygon2D.new()                       # worn: a green corner, seen even under the gold selection
		badge.polygon = PackedVector2Array([Vector2(1, 1), Vector2(11, 1), Vector2(1, 11)])
		badge.color = Color(0.62, 0.86, 0.4)
		cell.add_child(badge)
		var tag := UIKit.label(cell, "", Rect2(cell.size.x - 14, -3, 12, 12), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		tag.add_theme_font_size_override("font_size", 10)
		tag.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08))
		tag.add_theme_constant_override("outline_size", 3)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.gui_input.connect(func(ev: InputEvent) -> void:
			var idx: int = scroll * cols + i
			if not (ev is InputEventMouseButton) or not ev.pressed or idx >= ids.size():
				return
			if ev.button_index == MOUSE_BUTTON_LEFT:
				picked.emit(idx)
				if ev.double_click:
					used.emit(idx)
			elif ev.button_index == MOUSE_BUTTON_RIGHT:
				picked.emit(idx)
				marked.emit(idx))
		_cells.append([cell, pic, n, badge, tag])
	_up = UIKit.label(self, "↑", Rect2(size.x - 10, -13, 12, 12), UIKit.C_DIM)
	_down = UIKit.label(self, "↓", Rect2(size.x - 10, size.y - 1, 12, 12), UIKit.C_DIM)
	return self


static func box(bg: Color, edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	return sb


## New contents; the same item stays selected if it is still there.
func set_items(new_ids: Array, new_counts: Dictionary = {}, new_marks: Dictionary = {}, new_tags: Dictionary = {}) -> void:
	var prev: String = ids[sel] if sel < ids.size() else ""
	var prev_sel := sel
	ids = new_ids
	counts = new_counts
	marks = new_marks
	tags = new_tags
	var at := ids.find(prev)
	select(at if at >= 0 else mini(prev_sel, ids.size() - 1))


func current() -> String:
	return ids[sel] if sel < ids.size() else ""


func select(idx: int) -> void:
	sel = clampi(idx, 0, maxi(0, ids.size() - 1))
	var row := sel / cols
	if row < scroll:
		scroll = row
	elif row >= scroll + rows:
		scroll = row - rows + 1
	scroll = clampi(scroll, 0, maxi(0, ceili(ids.size() / float(cols)) - rows))
	redraw()


## One step in the grid. False when it would leave the grid sideways or past the ends (the window decides).
func move(dx: int, dy: int) -> bool:
	if ids.is_empty():
		return false
	var col := sel % cols + dx
	if col < 0 or col >= cols:
		return false
	var to := sel + dx + dy * cols
	if to < 0:
		return false
	if to >= ids.size():
		if dy > 0 and sel / cols < (ids.size() - 1) / cols:
			to = ids.size() - 1                   # the last row is shorter: land on its last item
		else:
			return false
	select(to)
	return true


func redraw() -> void:
	for i in _cells.size():
		var idx: int = scroll * cols + i
		var has := idx < ids.size()
		var id: String = ids[idx] if has else ""
		var n := int(counts.get(id, 0)) if has else 0
		_cells[i][1].texture = Data.icon(id) if has else null
		_cells[i][2].text = str(n) if n > 1 else ""
		var mark: String = marks.get(id, "") if has else ""
		_cells[i][3].visible = mark == "worn"
		_cells[i][4].text = String(tags.get(id, "")) if has else ""
		_cells[i][1].modulate = {"dim": Color(1, 1, 1, 0.4), "bad": Color(1, 0.55, 0.5, 0.75)}.get(mark, Color.WHITE)
		var st: StyleBoxFlat = _st.worn if mark == "worn" else _st.cell
		if has and idx == sel:
			st = _st.sel if active else _st.idle
		_cells[i][0].add_theme_stylebox_override("panel", st)
	_up.visible = scroll > 0
	_down.visible = (scroll + rows) * cols < ids.size()
