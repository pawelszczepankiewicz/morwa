extends Control
## Training with a teacher: spend learning points (PN) and amber on attributes and talents.

var ui: Node
var _npc := ""
var _opts: Array = []

var _title: Label
var _info: Label
var _current: Label
var _list: ItemList
var _gain: Label                     # what the chosen lesson gives
var _status: Label


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	var p := UIKit.panel(self, Rect2(40, 28, 400, 212))
	_title = UIKit.label(p, "", Rect2(10, 4, 360, 14), UIKit.C_GOLD)
	_info = UIKit.label(p, "", Rect2(10, 20, 360, 14), UIKit.C_TEXT)
	_current = UIKit.label(p, "", Rect2(10, 34, 360, 14), UIKit.C_DIM)
	_list = UIKit.item_list(p, Rect2(8, 52, 384, 86))
	_list.item_activated.connect(_learn)
	_list.item_selected.connect(func(_i: int) -> void: _explain())
	_gain = UIKit.label(p, "", Rect2(10, 140, 380, 32), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_status = UIKit.label(p, "", Rect2(10, 174, 380, 14), UIKit.C_GOOD)
	UIKit.hint(p, "E: ucz się   Esc: wyjdź", "A: ucz się   B: wyjdź", Rect2(10, 192, 380, 14))


func open(npc: Variant) -> void:
	_npc = npc
	_title.text = "Nauka: " + Data.npcs[_npc].name
	_status.text = ""
	refresh()
	_list.grab_focus()


func refresh() -> void:
	_info.text = "Punkty nauki: %d      %s" % [State.h("lp"), UIKit.amber_text()]
	_current.text = "Siła %d  ·  Zręczność %d  ·  Broń jednoręczna: %s  ·  Obrażenia %d" % [
		State.h("str"), State.h("dex"), State.TALENT_NAMES[State.talent()], State.melee_damage()]
	var sel := _list.get_selected_items()
	var prev := sel[0] if sel.size() > 0 else 0
	_list.clear()
	_opts = Data.npcs[_npc].get("teach", [])
	for id in _opts:
		var o: Dictionary = Data.teach[id]
		var st := State.teach_status(id)
		var txt := "%s  –  %d PN, %d b" % [o.label, int(o.lp), int(o.amber)]
		if not st.ok:
			txt += "   (%s)" % st.reason
		var idx := _list.add_item(txt)
		if not st.ok:
			_list.set_item_custom_fg_color(idx, UIKit.C_DIM)
	if _opts.size() > 0:
		_list.select(clampi(prev, 0, _opts.size() - 1))
	_explain()


func _explain() -> void:
	var sel := _list.get_selected_items()
	_gain.text = State.teach_preview(_opts[sel[0]]) if sel.size() > 0 else ""


func _learn(i: int) -> void:
	if i < 0 or i >= _opts.size():
		return
	var msg := State.learn(_opts[i])
	_status.text = msg
	_status.add_theme_color_override("font_color", UIKit.C_GOOD if msg.begins_with("Nauczono") else UIKit.C_BAD)
	refresh()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		get_viewport().set_input_as_handled()
		var s := _list.get_selected_items()
		if s.size() > 0:
			_learn(s[0])
