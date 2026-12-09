extends Control
## Journal, two tabs like in the inventory. "W trakcie": "Co dalej?" (the next step of the main story) and the quests
## still running. "Zakończone": quests done, then the failed ones and the trials of other factions.
## Keys: up / down – the list, left / right or Tab – the tab, E – the rest of a long entry. Pad: LB / RB, A.
## Mouse: click a tab, the wheel scrolls.

const TABS := ["W trakcie", "Zakończone"]
const RANK := {"running": 0, "done": 1, "failed": 2, "closed": 3}

var ui: Node
var _tab := 0
var _ids: Array = []                  # what the rows of the list are: quest ids, "" = "Co dalej?"
var _tabs: Array = []                 # [panel, label]
var _list: ItemList
var _entries: Label
var _scroll: ScrollContainer
var _header: Label
var _st_tab: StyleBoxFlat
var _st_tab_on: StyleBoxFlat


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	_st_tab = ItemGrid.box(Color(0, 0, 0, 0.2), Color(1, 1, 1, 0.06))
	_st_tab_on = ItemGrid.box(Color(0.35, 0.28, 0.18, 0.9), Color("c9a95c"))
	var p := UIKit.panel(self, Rect2(12, 8, 456, 254))
	_header = UIKit.label(p, "", Rect2(10, 4, 436, 14), UIKit.C_GOLD)
	for i in TABS.size():
		var tab := Panel.new()
		tab.position = Vector2(8 + i * 89, 23)
		tab.size = Vector2(87, 20)
		p.add_child(tab)
		var l := UIKit.label(tab, "", Rect2(0, 2, tab.size.x, 16), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_font_size_override("font_size", 12)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_set_tab(i))
		_tabs.append([tab, l])
	_list = UIKit.item_list(p, Rect2(8, 47, 176, 185))
	_list.item_selected.connect(_show)
	_scroll = ScrollContainer.new()               # some quests have more to say than fits
	_scroll.position = Vector2(194, 24)
	_scroll.size = Vector2(252, 208)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(_scroll)
	_entries = UIKit.label(_scroll, "", Rect2(0, 0, 244, 0), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_entries.custom_minimum_size.x = 244
	UIKit.hint(p, "Tab: zakładka   E: przewiń tekst   L / Esc: zamknij", "LB / RB: zakładka   A: przewiń tekst   B: zamknij",
			Rect2(10, 236, 436, 14))


func open(_arg: Variant) -> void:
	_header.text = "Dziennik  ·  Rozdział %s  ·  %s  ·  %d dni do Odpływu" % [
		["I", "II", "III", "IV", "V", "VI"][clampi(int(State.flags.get("chapter", 1)) - 1, 0, 5)],
		State.clock_text().split("  ·  ")[0], State.days_to_ebb()]
	_tab = 0
	refresh()


func refresh() -> void:
	var running := State.quests.keys().filter(func(id) -> bool: return State.quests[id].state == "running")
	var over := State.quests.keys().filter(func(id) -> bool: return State.quests[id].state != "running")
	over.sort_custom(func(a, b) -> bool: return RANK[State.quests[a].state] < RANK[State.quests[b].state])
	for i in TABS.size():
		_tabs[i][0].add_theme_stylebox_override("panel", _st_tab_on if i == _tab else _st_tab)
		_tabs[i][1].text = "%s (%d)" % [TABS[i], [running, over][i].size()]
		_tabs[i][1].add_theme_color_override("font_color", UIKit.C_GOLD if i == _tab else UIKit.C_DIM)
	_ids = [""] + running if _tab == 0 else over
	_list.clear()
	for id in _ids:
		var idx := _list.add_item("Co dalej?" if id == "" else Data.quests.get(id, {}).get("title", id))
		if id == "":
			_list.set_item_custom_fg_color(idx, UIKit.C_GOLD)
		elif State.quests[id].state == "failed":
			_list.set_item_custom_fg_color(idx, UIKit.C_BAD)
		elif State.quests[id].state == "closed":
			_list.set_item_custom_fg_color(idx, UIKit.C_DIM)
	if _ids.is_empty():
		_entries.text = "Na razie nic tu nie ma."
	else:
		_list.select(0)
		_list.ensure_current_is_visible()
		_show(0)
	_list.grab_focus()


func _set_tab(i: int) -> void:
	if i == _tab or i < 0 or i >= TABS.size():
		return
	_tab = i
	Audio.sfx("ui_move", 0.02, -14.0)
	refresh()


func _show(i: int) -> void:
	var id: String = _ids[i]
	_scroll.scroll_vertical = 0
	if id == "":
		_entries.text = Story.next_step()
		return
	var q: Dictionary = State.quests[id]
	var st: String = {"running": "W toku", "done": "Ukończone", "failed": "Nieudane", "closed": "Nieaktualne"}[q.state]
	var giver: String = Data.quests.get(id, {}).get("giver", "")
	_entries.text = "%s%s\n\n%s" % [st, "  ·  od: " + giver if giver != "" else "", "\n\n".join(PackedStringArray(q.entries))]


## The next part of a long entry; from the end back to the beginning.
func _page() -> void:
	var last := int(_entries.size.y - _scroll.size.y)
	_scroll.scroll_vertical = 0 if _scroll.scroll_vertical >= last else mini(last, _scroll.scroll_vertical + int(_scroll.size.y) - 32)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var to := _tab
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			to = 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else 0
		else:
			return
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB: to = 1 - _tab                    # (it would open the inventory)
			KEY_LEFT, KEY_A: to = 0
			KEY_RIGHT, KEY_D: to = 1
			KEY_E: _page()
			_: return
	else:
		return
	get_viewport().set_input_as_handled()
	_set_tab(to)
