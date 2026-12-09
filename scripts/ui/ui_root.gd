extends CanvasLayer
## UI manager: HUD (life bar, enemy bar, notifications, prompts, banners), dialogues and windows.
## Opening a window or a dialogue pauses the game world.

const VIEW := Vector2(480, 270)
const WINDOWS := ["inventory", "character", "journal", "trade", "teach", "document", "lockpick", "map", "ending", "menu", "report", "intro"]
const PAD_WINDOWS := ["inventory", "character", "journal", "trade", "teach", "document", "lockpick", "map"]
const TOGGLES := {"inventory": "inventory", "character": "character", "journal": "journal", "map": "map"}

var root: Control
var hud: Control                    # everything drawn over the game itself (life, clock, notes, prompts)
var stage: Control                  # the 480×270 box in the middle of the screen that every window is laid out in
var _dstage: Control                # the same box at the bottom edge of the screen: the dialogue
var dialogue: Control
var windows := {}
var current := ""
var _closed_at := -10000
var _died_at := -1                  # when "Poległeś" appeared (-1: the hero is alive, or still falling)

var _clock: Label
var _day: Label
var _tide: Label
var _clock_panel: PanelContainer
var _fps: Label
var _hp_bg: ColorRect
var _hp_fill: ColorRect
var _hp_text: Label
var _bar: QuickBar
var _notes: VBoxContainer
var _journal: VBoxContainer         # quest / faction news: right corner, under the clock
var _prompt: Label
var _banner: Label
var _region: Label
var _banner_sub: Label
var _hint: Label
var _target_box: Control
var _target_name: Label
var _target_fill: ColorRect
var _target: Node = null
var _target_timer := 0.0


func _ready() -> void:
	add_to_group("ui")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	root = Control.new()
	root.size = VIEW
	root.theme = UIKit.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	_build_hud()
	_dstage = _box()
	stage = _box()
	dialogue = load("res://scripts/ui/dialogue_view.gd").new()
	dialogue.ui = self
	_dstage.add_child(dialogue)
	for w in WINDOWS:
		var v: Control = load("res://scripts/ui/%s_view.gd" % w).new()
		v.ui = self
		v.visible = false
		stage.add_child(v)
		windows[w] = v
	_layout()
	get_viewport().size_changed.connect(_layout)
	State.notify.connect(notify)
	State.journal.connect(journal_note)
	State.item_changed.connect(item_note)
	State.xp_gained.connect(_xp_note)
	State.changed.connect(_refresh_hud)
	if Game.show_title:
		open_window.call_deferred("menu", "title")
	State.level_up.connect(func(lvl: int) -> void:
		banner("Nowy poziom: %d" % lvl, "+8 punktów nauki · +10 życia", UIKit.C_GOLD, 3.0))
	_refresh_hud()


# ------------------------------------------------------------------ HUD
func _build_hud() -> void:
	_hp_bg = ColorRect.new()
	_hp_bg.color = Color(0.06, 0.04, 0.08, 0.85)
	_hp_bg.position = Vector2(6, 254)
	_hp_bg.size = Vector2(104, 10)
	hud.add_child(_hp_bg)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color("c23a3a")
	_hp_fill.position = Vector2(1, 1)
	_hp_fill.size = Vector2(102, 8)
	_hp_bg.add_child(_hp_fill)
	_hp_text = UIKit.label(hud, "", Rect2(114, 251, 120, 14))

	# day, hour and the tide: a small card in the top-right corner
	_clock_panel = PanelContainer.new()
	_clock_panel.add_theme_stylebox_override("panel", UIKit.card(Color("c9a95c"), true))
	_clock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_panel.anchor_left = 1.0
	_clock_panel.anchor_right = 1.0
	_clock_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_clock_panel.offset_right = -6
	_clock_panel.offset_top = 5
	hud.add_child(_clock_panel)
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", -3)
	_clock_panel.add_child(cbox)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	cbox.add_child(row)
	_day = UIKit.title(UIKit.label(row, "", Rect2(), UIKit.C_GOLD), 12)
	_day.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock = UIKit.label(row, "", Rect2(), UIKit.C_TEXT)
	_clock.add_theme_font_size_override("font_size", 16)
	_tide = UIKit.label(cbox, "", Rect2(), Color("8fb8c9"), HORIZONTAL_ALIGNMENT_RIGHT)
	_tide.add_theme_font_size_override("font_size", 11)
	_fps = UIKit.label(hud, "", Rect2(300, 16, 174, 14), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_journal = VBoxContainer.new()
	_journal.anchor_left = 1.0
	_journal.anchor_right = 1.0
	_journal.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_journal.offset_right = -6
	_journal.offset_top = 48
	_journal.add_theme_constant_override("separation", 3)
	_journal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_journal)

	_notes = VBoxContainer.new()
	_notes.position = Vector2(6, 5)
	_notes.size = Vector2(240, 100)
	_notes.add_theme_constant_override("separation", 3)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_notes)

	_target_box = Control.new()
	_target_box.position = Vector2(160, 4)
	_target_box.size = Vector2(160, 24)
	_target_box.visible = false
	hud.add_child(_target_box)
	_target_name = UIKit.label(_target_box, "", Rect2(0, 0, 160, 14), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var tbg := ColorRect.new()
	tbg.color = Color(0.06, 0.04, 0.08, 0.85)
	tbg.position = Vector2(30, 15)
	tbg.size = Vector2(100, 6)
	_target_box.add_child(tbg)
	_target_fill = ColorRect.new()
	_target_fill.color = Color("d0b050")
	_target_fill.position = Vector2(1, 1)
	_target_fill.size = Vector2(98, 4)
	tbg.add_child(_target_fill)

	_bar = QuickBar.new().setup(false)
	hud.add_child(_bar)
	_prompt = UIKit.label(hud, "", Rect2(0, 234, VIEW.x, 14), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_banner = UIKit.label(hud, "", Rect2(0, 96, VIEW.x, 34), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.title(_banner, 26)
	_banner_sub = UIKit.label(hud, "", Rect2(0, 130, VIEW.x, 16), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_region = UIKit.label(hud, "", Rect2(0, 40, VIEW.x, 24), Color("e8dcc0"), HORIZONTAL_ALIGNMENT_CENTER)
	UIKit.title(_region, 20)
	_region.modulate.a = 0.0
	_hint = UIKit.hint(hud, "Spacja: atak (w rytm) · X: broń · Shift: blok · Q: unik · E: akcja · 1–6: pasek · I: ekwipunek · C: postać · L: dziennik · M: mapa · F5/F9: zapis",
			"X: atak (w rytm) · RB: broń · LB: blok · B: unik · A: akcja · krzyżak: pasek · Y: ekwipunek · lewa gałka: postać · prawa gałka: dziennik · Select: mapa · Start: menu",
			Rect2(20, 206, VIEW.x - 40, 28), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_CENTER, true)
	_hint.add_theme_font_size_override("font_size", 13)
	var t := create_tween()
	t.tween_interval(14.0)
	t.tween_property(_hint, "modulate:a", 0.0, 1.5)


func _box() -> Control:
	var c := Control.new()
	c.size = VIEW
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	return c


## Fit the HUD to the screen's edges and put the windows in the middle. The game picture can be any size
## (the view setting, the screen's shape), so this runs again whenever it changes. Whole pixels only: the font stays sharp.
func _layout() -> void:
	var v := get_viewport().get_visible_rect().size.floor()
	root.size = v
	hud.size = v
	stage.position = ((v - VIEW) / 2.0).floor()
	_dstage.position = Vector2(stage.position.x, v.y - VIEW.y)
	_hp_bg.position = Vector2(6, v.y - 16)
	_hp_text.position = Vector2(114, v.y - 19)
	_fps.position = Vector2(v.x - 180, v.y - 18)
	_target_box.position.x = floorf(v.x / 2.0) - 80
	for l: Label in [_prompt, _banner, _banner_sub, _region]:
		l.size.x = v.x
	_bar.position = Vector2(maxf(floorf((v.x - _bar.size.x) / 2.0), 176.0), v.y - 30)      # clear of the life bar
	_prompt.position.y = v.y - 50
	_banner.position.y = floorf(v.y * 0.36)
	_banner_sub.position.y = _banner.position.y + 34
	_region.position.y = floorf(v.y * 0.15)
	_hint.position = Vector2(20, v.y - 84)
	_hint.size.x = v.x - 40
	for c: Control in get_tree().get_nodes_in_group("ui_cover"):    # full-screen backdrops of the windows
		c.position = -stage.position
		c.size = v


func _refresh_hud() -> void:
	var hp := State.h("hp")
	var mx := maxi(1, State.h("hp_max"))
	_hp_fill.size.x = 102.0 * hp / mx
	_hp_text.text = "%d / %d" % [hp, mx]


## The tide in words for the corner card: is the Łachy shoal open, and for how long.
static func tide_text() -> String:
	if State.flag("great_ebb"):
		return "Wielki Odpływ"
	var m := int(State.tide_turns_in() * 60.0)
	return ("Odpływ · jeszcze %d:%02d" if State.low_tide() else "Przypływ · odpływ za %d:%02d") % [m / 60, m % 60]


## A message card in the top-left corner ("Klucz pasuje.", "Woda wraca na Łachy!"). "Kind: text" shows the kind
## small above the text. The colour marks it (green: gains, red: trouble).
func notify(text: String, color: Color = UIKit.C_TEXT) -> void:
	_show_card(_notes, _text_card(text, color, false), 5)


## Journal news – new quest, entry, quest done, joined a camp, promotion – in the right corner, under the clock.
func journal_note(text: String, color: Color = UIKit.C_GOLD) -> void:
	_show_card(_journal, _text_card(text, color, true), 4)


## Items gained (or handed over) appear as their pictures; things that arrive together share one card.
func item_note(id: String, delta: int) -> void:
	var now := Time.get_ticks_msec()
	var card: PanelContainer = null
	if _notes.get_child_count() > 0:
		var last := _notes.get_child(_notes.get_child_count() - 1)
		if last.has_meta("items_at") and now - int(last.get_meta("items_at")) < 600 and last.get_meta("gain") == (delta > 0) \
				and last.get_child(0).get_child_count() < 6:
			card = last
	if card == null:
		card = PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIKit.card(UIKit.C_GOOD if delta > 0 else Color("9a8a68")))
		card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.set_meta("gain", delta > 0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)
		_show_card(_notes, card, 5)
	card.set_meta("items_at", now)
	var row: HBoxContainer = card.get_child(0)
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", 1)
	row.add_child(cell)
	var pic := TextureRect.new()
	pic.texture = Data.icon(id)
	pic.custom_minimum_size = Vector2(24, 24)
	pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if delta < 0:
		pic.modulate = Color(1, 1, 1, 0.6)
	cell.add_child(pic)
	if absi(delta) > 1 or delta < 0:
		var n := UIKit.label(cell, ("×%d" % delta) if delta > 0 else ("−%d" % -delta), Rect2(),
				UIKit.C_TEXT if delta > 0 else UIKit.C_BAD)
		n.size_flags_vertical = Control.SIZE_SHRINK_END


## Experience floats up over the beaten enemy (or over Wit, for a finished quest).
func _xp_note(amount: int, at: Variant) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var pos: Vector2 = at if at is Vector2 else player.global_position
	Fx.text(player.get_parent(), pos + Vector2(0, -62), "+%d PD" % amount, UIKit.C_GOLD, true, true)


func _text_card(text: String, color: Color, right: bool) -> PanelContainer:
	var caption := ""
	var body := text
	var cut := text.find(": ")
	if cut > 0 and cut <= 24 and not text.substr(0, cut).contains("."):
		caption = text.substr(0, cut)
		body = text.substr(cut + 2)
	var accent := color if color != UIKit.C_TEXT and color != State.C_INFO else Color("9a8a68")
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.card(accent, right))
	card.size_flags_horizontal = Control.SIZE_SHRINK_END if right else Control.SIZE_SHRINK_BEGIN
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -3)
	card.add_child(box)
	var align := HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	if caption != "":
		UIKit.title(UIKit.label(box, caption, Rect2(), accent, align), 11)
	var l := UIKit.label(box, body, Rect2(), UIKit.C_TEXT, align)
	var w := UIKit.FONT.get_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	if w > 220.0:                                           # long news wraps instead of running across the screen
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 220.0
	card.set_meta("read", body.length())
	return card


func _show_card(stack: VBoxContainer, card: PanelContainer, keep: int) -> void:
	stack.add_child(card)
	while stack.get_child_count() > keep:
		stack.get_child(0).free()
	card.modulate.a = 0.0
	var t := card.create_tween()
	t.tween_property(card, "modulate:a", 1.0, 0.2)
	t.tween_interval(4.0 + int(card.get_meta("read", 0)) * 0.03)
	t.tween_property(card, "modulate:a", 0.0, 0.7)
	t.tween_callback(card.queue_free)


func banner(text: String, sub: String = "", color: Color = UIKit.C_GOLD, seconds: float = 0.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_sub.text = sub
	for l in [_banner, _banner_sub]:
		l.modulate.a = 1.0
		if seconds > 0.0:
			var t: Tween = l.create_tween()
			t.tween_interval(seconds)
			t.tween_property(l, "modulate:a", 0.0, 1.0)


func region_title(name: String) -> void:
	_region.text = name
	_region.modulate.a = 0.0
	var t := _region.create_tween()
	t.tween_property(_region, "modulate:a", 1.0, 0.6)
	t.tween_interval(2.2)
	t.tween_property(_region, "modulate:a", 0.0, 1.0)


func set_target(enemy: Node) -> void:
	_target = enemy
	_target_timer = 4.0


func _process(delta: float) -> void:
	var m := int(fmod(State.time, 1440.0))
	_clock.text = "%02d:%02d" % [m / 60, m % 60]
	_day.text = "Dzień %d" % State.day()
	_tide.text = tide_text()
	var under_dialogue: bool = dialogue.active and _dstage.position.x < 118    # narrow screens: the box covers the life bar
	_hp_bg.visible = not under_dialogue
	_hp_text.visible = not under_dialogue
	_bar.visible = current == "" and not dialogue.active
	_fps.visible = bool(Game.settings.show_fps)
	if _fps.visible:
		_fps.text = "%d kl./s" % Engine.get_frames_per_second()
	# enemy life bar
	_target_timer -= delta
	if is_instance_valid(_target) and _target_timer > 0.0 and _target.hp > 0:
		_target_box.visible = true
		_target_name.text = _target.display_name()
		_target_fill.size.x = 98.0 * maxf(0.0, float(_target.hp)) / float(_target.max_hp())
	else:
		_target_box.visible = false
	# interaction prompt
	_prompt.text = ""
	if not is_blocking():
		var player := get_tree().get_first_node_in_group("player")
		if player and player.state in ["move", "block"]:
			var n: Node = player.nearest_interactable()
			if n:
				_prompt.text = UIKit.k("[E] ", "[A] ") + n.prompt()


## Keys 1–6: eat, drink or put on what lies on that place of the quick bar, without stopping the game.
func use_quick(i: int) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var id: String = State.quick[i]
	if id == "" or player == null or get_tree().paused or player.state in ["dead", "knocked", "busy"]:
		return
	var over_wit: Vector2 = player.global_position + Vector2(0, -50)
	if State.count(id) <= 0:
		Fx.text(player.get_parent(), over_wit, "brak", Color(0.7, 0.7, 0.75))
		return
	if State.is_equipped(id):                    # a key that arms you must not disarm you when pressed twice
		return
	var hp := State.h("hp")
	var msg := State.use_item(id)
	var healed := State.h("hp") - hp
	if healed > 0:
		Fx.text(player.get_parent(), over_wit, "+%d" % healed, UIKit.C_GOOD, true)
		Audio.sfx("pickup", 0.1, -4.0)
	elif State.is_equipped(id):
		Fx.text(player.get_parent(), over_wit, Data.item(id).name, UIKit.C_GOLD)
		Audio.sfx("ui_open", 0.1, -6.0)
	else:
		notify(msg, UIKit.C_BAD)
		return
	_bar.flash(i)


# ------------------------------------------------------------------ windows
func is_blocking() -> bool:
	return current != "" or dialogue.active or Time.get_ticks_msec() - _closed_at < 250


func open_window(name: String, arg: Variant = null) -> void:
	if current != "":
		windows[current].visible = false
	if current == "":
		Audio.sfx("ui_open", 0.05)
	current = name
	_hide_overlays()
	hud.visible = not (name == "menu" and String(arg) == "title")      # the title screen: just the island
	_notes.visible = false              # news cards would peek out from under the window
	_journal.visible = false
	windows[name].visible = true
	windows[name].open(arg)
	get_tree().paused = true


func close_window() -> void:
	if current == "":
		return
	windows[current].visible = false
	current = ""
	hud.visible = true
	_notes.visible = true
	_journal.visible = true
	Audio.sfx("ui_close", 0.05)
	_closed_at = Time.get_ticks_msec()
	get_tree().paused = dialogue.active


func _hide_overlays() -> void:
	_hint.visible = false
	_banner.modulate.a = 0.0
	_banner_sub.modulate.a = 0.0


func start_dialogue(npc_id: String, entry: String = "", dialogue_file: String = "") -> void:
	_hide_overlays()
	get_tree().paused = true
	dialogue.start(npc_id, entry, dialogue_file)


func on_dialogue_closed(requests: Array, npc_id: String) -> void:
	_closed_at = Time.get_ticks_msec()
	get_tree().paused = false
	if requests.has("trade"):
		open_window("trade", npc_id)
	elif requests.has("teach"):
		open_window("teach", npc_id)
	for r in requests:
		if String(r).begins_with("craft:"):
			var rid := String(r).trim_prefix("craft:")
			var player := get_tree().get_first_node_in_group("player")
			player.do_work(float(Data.recipes[rid].get("time", 2.0)), func() -> void: State.finish_craft(rid))
		elif String(r).begins_with("ending:"):
			open_window("ending", String(r).trim_prefix("ending:"))
		elif String(r).begins_with("travel:"):
			var tr := String(r).split(":")
			Game.go_to(tr[1], tr[2])
		elif String(r).begins_with("work:"):         # e.g. copying a map: work for a while, then the dialogue goes on
			var w := String(r).split(":")
			var player := get_tree().get_first_node_in_group("player")
			player.do_work(float(w[1]), func() -> void: start_dialogue(w[2], w[3]))


func on_player_died() -> void:
	_died_at = Time.get_ticks_msec()
	banner("Poległeś", UIKit.k("[E] wczytaj ostatni zapis   ·   [R] nowa gra", "[A] wczytaj ostatni zapis   ·   [Start] menu"), UIKit.C_BAD)


## Milliseconds since "Poległeś" came up (so a last desperate E does not load a save at once).
func died_for() -> int:
	return Time.get_ticks_msec() - _died_at if _died_at >= 0 else 0


## F8 / menu: a bug report with the screen as it was a moment ago.
func open_report() -> void:
	windows.report.shot = get_viewport().get_texture().get_image()
	if dialogue.active:
		dialogue._finish()
	open_window("report")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("bug_report") and current not in ["report", "ending", "intro"]:
		get_viewport().set_input_as_handled()
		open_report()
	elif current in PAD_WINDOWS:            # the windows speak keyboard: a pad press becomes the matching key
		var k := UIKit.pad_key(event)
		if k != 0:
			get_viewport().set_input_as_handled()
			UIKit.press_key(k)


## The window loses focus (alt-tab): the game pauses under the menu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and dialogue and current == "" and not dialogue.active and not Game.testing:
		windows.menu.thumb = Game.thumbnail()
		open_window("menu", "pause")


func _unhandled_input(event: InputEvent) -> void:
	if dialogue.active:
		return
	if current == "" and event.is_action_pressed("ui_cancel"):        # Esc: the pause menu (save, load, settings)
		get_viewport().set_input_as_handled()
		windows.menu.thumb = Game.thumbnail()                         # the picture for a save, before the menu covers it
		open_window("menu", "pause")
		return
	var player := get_tree().get_first_node_in_group("player")
	if player and player.state == "dead":
		return
	if current == "":
		for i in State.QUICK_SLOTS:
			if event.is_action_pressed("quick%d" % (i + 1)):
				get_viewport().set_input_as_handled()
				use_quick(i)
				return
	for action in TOGGLES:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			if current == TOGGLES[action]:
				close_window()
			elif action == "map" and not State.flag("can_map"):
				notify("Nie masz czym rysować. Kostek handluje papierem.", UIKit.C_DIM)
			elif current == "" or TOGGLES.values().has(current):
				open_window(TOGGLES[action])
			return
	if current != "" and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_window()
