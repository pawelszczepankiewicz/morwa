extends Control
## Conversation box: NPC lines (typewriter), the hero's lines and a list of choices.
## Dialogue format: see data/dialogues/*.json and docs/GDD.md.

const TEXT_SPEED := 55.0
const C_HERO := Color("a9c8e8")

var ui: Node
var active := false

var _npc_id := ""
var _npc_name := ""
var _dlg := {}
var _queue: Array = []
var _after: Callable
var _choices: Array = []
var _requests: Array = []
var _typed := 0.0

var _name: Label
var _text: Label
var _more: Label
var _list: ItemList


func _init() -> void:
	size = Vector2(480, 270)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	var p := UIKit.panel(self, Rect2(8, 164, 464, 100))
	_name = UIKit.label(p, "", Rect2(10, 4, 300, 14), UIKit.C_GOLD)
	_text = UIKit.label(p, "", Rect2(10, 19, 444, 76), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_more = UIKit.label(p, "»", Rect2(446, 80, 12, 14), UIKit.C_GOLD)
	_list = UIKit.item_list(p, Rect2(8, 19, 448, 76))
	_list.visible = false
	_list.item_activated.connect(_choose)


func start(npc_id: String, entry: String = "", dialogue_file: String = "") -> void:
	_npc_id = npc_id
	_dlg = Data.dialogue(dialogue_file if dialogue_file != "" else Data.npcs[npc_id].get("dialogue", npc_id))
	_npc_name = Data.npcs[npc_id].name
	_requests = []
	active = true
	visible = true
	var intro: String = _dlg.get("intro", "")
	if dialogue_file != "":
		_enter(entry if entry != "" else "start")
	elif entry != "":
		_enter(entry)
	elif intro != "" and not State.flag("met_" + npc_id):
		State.set_flag("met_" + npc_id)
		_enter(intro)
	else:
		# greeting depends on the situation (night, finished quests...): first matching one is said
		var greet: Array = []
		for g in _dlg.get("greet", []):
			if State.check(g.get("if", [])):
				greet = g.say
				break
		if greet.is_empty() and State.flag("okradziony_" + npc_id):
			greet = [["npc", "Ty… Najpierw mnie pobiłeś, potem okradłeś. I jeszcze chcesz gadać?"]]
		elif greet.is_empty() and State.flag("pobity_" + npc_id):
			greet = [["npc", "Ty… jeszcze mnie łeb boli od twojej pięści. Czego?"]]
		_enter("start", greet)


func _enter(node_id: String, prefix: Array = []) -> void:
	if node_id == "end" or not _dlg.nodes.has(node_id):
		_finish()
		return
	var node: Dictionary = _dlg.nodes[node_id]
	for b in node.get("branch", []):        # jump on by the situation: {"if": [...], "goto": "..."}, first match wins
		if State.check(b.get("if", [])):
			_enter(b.goto, prefix)
			return
	_requests.append_array(State.run(node.get("do", [])))
	if not active:
		return
	_queue = prefix + node.get("say", []).duplicate()
	_after = func() -> void:
		if node.has("choices"):
			_show_choices(node.choices)
		elif node.has("goto"):
			_enter(node.goto)
		else:
			_finish()
	_next_line()


func _next_line() -> void:
	if _queue.is_empty():
		var cb := _after
		_after = Callable()
		if cb.is_valid():
			cb.call()
		return
	var line: Array = _queue.pop_front()
	while line.size() > 2 and not State.check(line[2]):     # line shown only if its conditions hold
		if _queue.is_empty():
			_next_line_after_empty()
			return
		line = _queue.pop_front()
	var hero: bool = line[0] == "hero"
	var narr: bool = line[0] == "narr"
	_name.text = "" if narr else ("Wit" if hero else _npc_name)
	_name.add_theme_color_override("font_color", C_HERO if hero else UIKit.C_GOLD)
	_text.add_theme_color_override("font_color", UIKit.C_DIM if narr else UIKit.C_TEXT)
	_list.visible = false
	_text.visible = true
	_text.text = line[1]
	_typed = 0.0
	_text.visible_characters = 0
	Audio.voice("" if narr else ("hero" if hero else Data.npcs[_npc_id].get("voice", "")), line[1])


func _next_line_after_empty() -> void:
	var cb := _after
	_after = Callable()
	if cb.is_valid():
		cb.call()


func _show_choices(choices: Array) -> void:
	_choices = []
	_list.clear()
	for c in choices:
		if c.has("if") and not State.check(c["if"]):
			continue
		if c.get("once", false) and State.said.has(_npc_id + ":" + c.goto):
			continue
		_choices.append(c)
		_list.add_item(c.text)
	if _choices.is_empty():
		_finish()
		return
	_name.text = "Wit"
	_name.add_theme_color_override("font_color", C_HERO)
	Audio.stop_voice()
	_text.visible = false
	_more.visible = false
	_list.visible = true
	_list.select(0)
	_list.grab_focus()


func _choose(idx: int) -> void:
	if idx < 0 or idx >= _choices.size():
		return
	var c: Dictionary = _choices[idx]
	if c.get("once", false):
		State.said[_npc_id + ":" + c.goto] = true
	_requests.append_array(State.run(c.get("do", [])))
	_enter(c.goto)                      # straight to the answer: the player has just read what Wit says


func _finish() -> void:
	Audio.stop_voice()
	active = false
	visible = false
	_list.visible = false
	ui.on_dialogue_closed(_requests, _npc_id)


func _process(delta: float) -> void:
	if not active or not _text.visible:
		return
	var full := _text.get_total_character_count()
	_typed = minf(_typed + TEXT_SPEED * delta, full)
	_text.visible_characters = int(_typed)
	_more.visible = _typed >= full and int(Time.get_ticks_msec() / 350) % 2 == 0


func _unhandled_input(event: InputEvent) -> void:
	if not active or not (event is InputEventKey or event is InputEventJoypadButton) or not event.pressed:
		return
	if event is InputEventKey and event.echo:
		return
	if _list.visible:
		if (event is InputEventKey and event.physical_keycode == KEY_E) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A):
			get_viewport().set_input_as_handled()
			var sel := _list.get_selected_items()
			_choose(sel[0] if sel.size() > 0 else 0)
		elif event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_finish()
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if _typed < _text.get_total_character_count():
			_typed = _text.get_total_character_count()
		else:
			_next_line()
