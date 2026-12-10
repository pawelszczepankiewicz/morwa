extends Node
## Global: input actions, saving and loading, the title menu, settings, new game.
## (Also a dev helper for automated screenshots and logic tests.)

const ACTIONS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"attack": [KEY_SPACE],
	"block": [KEY_SHIFT],
	"dodge": [KEY_Q],
	"draw": [KEY_X],
	"interact": [KEY_E, KEY_ENTER],
	"inventory": [KEY_I, KEY_TAB],
	"character": [KEY_C],
	"journal": [KEY_L],
	"map": [KEY_M],
	"quick1": [KEY_1], "quick2": [KEY_2], "quick3": [KEY_3], "quick4": [KEY_4], "quick5": [KEY_5], "quick6": [KEY_6],
	"quicksave": [KEY_F5],
	"quickload": [KEY_F9],
	"new_game": [KEY_R],
	"voices": [KEY_F2],
	"bug_report": [KEY_F8],
}


signal input_device_changed
var using_pad := false            # the player's last input came from a gamepad: key hints say A / B / X / Y
var testing := false              # automated scenario running: no title menu, no autosave
var test_autosave := false        # …except in the scenario that tests the autosave itself
var autosave_due := false         # set by a door: the level we arrive in saves itself (loading a game must not)
var load_note := ""               # what the loaded level tells the player ("Wczytano: …")
var show_title := true             # the world starts paused under the title menu
var settings := {"music": 0.8, "sfx": 0.9, "voices": true, "fullscreen": false, "window_scale": 3,
	"pixel_perfect": true, "vsync": true, "show_fps": false, "view": "normal", "difficulty": "normal"}
## Difficulty: [name, how hard enemies hit, how much they can take].
const DIFFICULTY := {"easy": ["łatwa", 0.65, 0.85], "normal": ["normalna", 1.0, 1.0], "hard": ["trudna", 1.35, 1.2]}
const DIFFICULTY_ORDER := ["easy", "normal", "hard"]
## How much of the world the screen shows: the game picture's size before it is scaled up to the window.
## The UI is laid out for 480×270 and sits in the middle; a wider screen simply shows more world.
const VIEWS := {"close": [Vector2i(480, 270), "blisko"], "normal": [Vector2i(640, 360), "normalnie"],
	"far": [Vector2i(800, 450), "daleko"]}
const VIEW_ORDER := ["close", "normal", "far"]
const SETTINGS_PATH := "user://settings.json"


## Gamepad (Xbox layout names; other pads map the same positions).
const PAD_BUTTONS := {"interact": [JOY_BUTTON_A], "attack": [JOY_BUTTON_X], "dodge": [JOY_BUTTON_B],
	"block": [JOY_BUTTON_LEFT_SHOULDER], "draw": [JOY_BUTTON_RIGHT_SHOULDER], "inventory": [JOY_BUTTON_Y],
	"map": [JOY_BUTTON_BACK], "character": [JOY_BUTTON_LEFT_STICK], "journal": [JOY_BUTTON_RIGHT_STICK],
	"quick1": [JOY_BUTTON_DPAD_UP], "quick2": [JOY_BUTTON_DPAD_RIGHT], "quick3": [JOY_BUTTON_DPAD_DOWN],
	"quick4": [JOY_BUTTON_DPAD_LEFT], "ui_cancel": [JOY_BUTTON_START]}         # (the stick walks; in windows the D-pad is ui_*)
const PAD_AXES := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_up": [JOY_AXIS_LEFT_Y, -1.0], "move_down": [JOY_AXIS_LEFT_Y, 1.0]}


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	for action in PAD_BUTTONS:
		for b in PAD_BUTTONS[action]:
			var jb := InputEventJoypadButton.new()
			jb.button_index = b
			InputMap.action_add_event(action, jb)
	for action in PAD_AXES:
		var jm := InputEventJoypadMotion.new()
		jm.axis = PAD_AXES[action][0]
		jm.axis_value = PAD_AXES[action][1]
		InputMap.action_add_event(action, jm)
		InputMap.action_set_deadzone(action, 0.3)


## Keyboard or pad? Every input passes here first (before any window takes it), so hints follow the hands.
func _note_device(event: InputEvent) -> void:
	if event.has_meta("pad"):                  # a pad press the UI turned into a key
		return
	var pad := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)
	if not pad and not (event is InputEventKey or event is InputEventMouseButton):
		return
	if pad != using_pad:
		using_pad = pad
		for l in get_tree().get_nodes_in_group("key_hint"):
			l.text = l.get_meta("pad" if pad else "kb")
		input_device_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quicksave"):
		quick_save()
	elif event.is_action_pressed("quickload"):
		quick_load()
	elif event.is_action_pressed("voices") and Audio.has_voices():
		Audio.voices_on = not Audio.voices_on
		settings.voices = Audio.voices_on
		save_settings()
		Audio.stop_voice()
		State.notify.emit("Głosy postaci: " + ("włączone" if Audio.voices_on else "wyłączone"), State.C_INFO)
	elif event.is_action_pressed("new_game"):
		var player := get_tree().get_first_node_in_group("player")
		if player and player.state == "dead":
			new_game()
	elif event.is_action_pressed("interact"):              # fallen: E / A takes up the newest save of this game
		var player := get_tree().get_first_node_in_group("player")
		var ui := get_tree().get_first_node_in_group("ui")
		if player and player.state == "dead" and ui and ui.current == "" and ui.died_for() > 500:
			load_slot(newest_save())


## F5. thumb: the picture to keep with it (the pause menu passes the screen from before it opened).
func quick_save(thumb: Image = null) -> bool:
	if not can_save():
		State.notify.emit("Teraz nie można zapisać.", State.C_BAD)
		return false
	if not save_to("quick", thumb if thumb != null else thumbnail()):
		State.notify.emit("Nie udało się zapisać gry.", State.C_BAD)
		return false
	State.notify.emit("Szybki zapis: gra zapisana", State.C_GOOD)
	return true


## Not while dead, talking, under the title menu, or while the story is being told.
func can_save() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	var ui := get_tree().get_first_node_in_group("ui")
	return player != null and ui != null and player.state != "dead" and not show_title and not ui.dialogue.active \
			and ui.current not in ["ending", "intro"] and not State.flags.has("ending")


## Saves the current game into a slot, with the place name and a small picture of the screen.
func save_to(slot: String, thumb: Image = null) -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var world := get_tree().get_first_node_in_group("world")
	if player == null or world == null:
		return false
	var place: String = world.level_name if world.interior else world._region
	return State.save_slot(slot, player.global_position, place, thumb)


## The current frame, shrunk for the slot list (taken before a menu covers the screen).
func thumbnail() -> Image:
	var img := get_viewport().get_texture().get_image()
	img.resize(96, 54, Image.INTERPOLATE_BILINEAR)
	return img


## The "auto" slot always holds the last door or chapter (and the start of a new game).
func autosave() -> void:
	if (testing and not test_autosave) or show_title:
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null or player.state == "dead":
		return
	save_to("auto", thumbnail())


## F9: this game's quick save; without one, its newest save of any kind; else whatever save there is.
func quick_load() -> void:
	var quick := State.slot_info("quick")
	if not quick.is_empty() and String(quick.get("run", "")) == State.run_id:
		load_slot("quick")
	elif State.latest_slot(true) != "":
		load_slot(State.latest_slot(true))
	else:
		load_slot("quick" if not quick.is_empty() else State.latest_slot())


func newest_save() -> String:
	var mine := State.latest_slot(true)
	return mine if mine != "" else State.latest_slot()


func load_slot(slot: String) -> void:
	if slot == "" or not State.load_slot(slot):
		State.notify.emit("Brak zapisu.", State.C_BAD)
		return
	var m := State.slot_info(slot)
	load_note = "Wczytano: " + String(m.get("clock", "")).replace("  ·  ", ", ") if String(m.get("clock", "")) != "" else "Wczytano zapis"
	autosave_due = false
	show_title = false
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path(State.scene))


func new_game() -> void:
	autosave_due = false
	State.new_game()
	show_title = false
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path("world"))


## Back to the title menu: a fresh island waits, paused, under the menu.
func to_title() -> void:
	autosave_due = false
	State.new_game()
	show_title = true
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path("world"))


static func version() -> String:
	return "wersja " + String(ProjectSettings.get_setting("application/config/version", "dev"))


func load_settings() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH)) \
			if FileAccess.file_exists(SETTINGS_PATH) and not testing else null      # tests: always the defaults
	if typeof(data) == TYPE_DICTIONARY:
		for k in data:
			settings[k] = data[k]
	apply_settings()


func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE) if not testing else null
	if f:
		f.store_string(JSON.stringify(settings))
	apply_settings()


func apply_settings() -> void:
	Audio.set_volumes(float(settings.music), float(settings.sfx))
	Audio.voices_on = bool(settings.voices)
	var win := get_tree().root
	win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if settings.pixel_perfect \
			else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND      # other screen shapes: more world, no black bars
	win.content_scale_size = view_size()
	if testing:
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
	if settings.fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var k := clampi(int(settings.window_scale), 1, max_window_scale())
		var sz := view_size() * k
		DisplayServer.window_set_size(sz)
		var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		DisplayServer.window_set_position(screen.position + (screen.size - sz) / 2)


func difficulty() -> Array:
	return DIFFICULTY.get(String(settings.get("difficulty", "normal")), DIFFICULTY.normal)


## The game picture before scaling, from the "view" setting (blisko / normalnie / daleko).
func view_size() -> Vector2i:
	return VIEWS.get(String(settings.get("view", "normal")), VIEWS.normal)[0]


## The biggest whole multiple of the game picture that fits on this screen (window mode).
func max_window_scale() -> int:
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	var v := view_size()
	return maxi(1, mini(screen.x / v.x, (screen.y - 40) / v.y))


static func scene_path(id: String) -> String:
	return "res://scenes/world.tscn" if id == "world" else "res://scenes/interiors/%s.tscn" % id


## Walk through a door into another level and appear at a named spot there.
func go_to(scene_id: String, spawn: String) -> void:
	State.scene = scene_id
	State.pending_spawn = spawn
	autosave_due = true
	Audio.sfx("ui_open", 0.05)
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(scene_path(scene_id))


# --- dev helper: automated screenshots -------------------------------------
# godot --path . -- --capture=/tmp/shot.png [--scenario=NAME]
func _ready() -> void:
	get_tree().root.window_input.connect(_note_device)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			testing = true
			show_title = false
			State.save_dir = "user://test_saves"
	load_settings()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--view="):                 # screenshots of the other view sizes
			settings.view = arg.trim_prefix("--view=")
			apply_settings()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture(arg.trim_prefix("--capture="))


func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)


func _key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await get_tree().process_frame


func _capture(path: String) -> void:
	var scenario := "start"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			scenario = arg.trim_prefix("--scenario=")
	var t := get_tree()
	await t.create_timer(0.8).timeout
	var player := t.get_first_node_in_group("player") as Node2D
	match scenario:
		"dialogue":
			for n in t.get_nodes_in_group("npcs"):
				if n.npc_id == "ilma":
					player.global_position = n.global_position + Vector2(0, 22)
			await t.create_timer(0.4).timeout
			await _key(KEY_E)
			await t.create_timer(0.6).timeout
		"choices":
			State.set_flag("met_kostek")
			State.start_quest("kosci", "Kostek chce pięciu kości topielca.")
			State.add_item("kosc_topielca", 5, true)
			var ui := t.get_first_node_in_group("ui")
			ui.start_dialogue("kostek")
			await t.create_timer(0.5).timeout
		"trade":
			State.add_item("kosc_topielca", 3, true)
			t.get_first_node_in_group("ui").open_window("trade", "kostek")
			await t.create_timer(0.3).timeout
			await _key(KEY_ENTER)                 # buy first item
			await t.create_timer(0.3).timeout
		"teach":
			State.give_xp(1300)
			State.add_item("bursztyn", 100, true)
			State.learn("1h_1")
			t.get_first_node_in_group("ui").open_window("teach", "brog")
			await t.create_timer(0.4).timeout
		"inventory", "character", "journal":
			State.add_item("napar_z_mchu", 2, true)
			State.add_item("topor_wrakarza", 1, true)
			State.add_item("kurtka_wrakarza", 1, true)
			State.add_item("list_seweryna", 1, true)
			State.start_quest("topielce", "Wiedząca Ilma prosi, żebym pozbył się sześciu topielców krążących wokół Przystani.")
			State.equip("kurtka_wrakarza")
			await t.create_timer(0.4).timeout
			await _key({"inventory": KEY_I, "character": KEY_C, "journal": KEY_L}[scenario])
			await t.create_timer(0.5).timeout
		"selftest":
			var ok := func(name: String, cond: bool) -> void: print("SELFTEST %s: %s" % ["OK  " if cond else "FAIL", name])
			var dlg_ilma: Dictionary = Data.dialogue("ilma")
			State.run(dlg_ilma.nodes.quest_accept.do)
			ok.call("quest topielce started", State.quest_state("topielce") == "running")
			var enemies := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "przystan")
			ok.call("6 topielcow", enemies.size() == 6)
			for e in enemies:
				e.take_hit(999, Vector2.RIGHT)
			await t.create_timer(0.3).timeout
			ok.call("flag topielce_cleared", State.flag("topielce_cleared"))
			ok.call("xp 360 after 6 kills", State.h("xp") == 360)
			for c in t.get_nodes_in_group("interactables"):
				if c.get("stats") != null and c.get("tag") == "przystan" and c.can_interact():
					player.global_position = c.global_position
					player.state = "move"
					c.interact(player)
			ok.call("6 bones looted", State.count("kosc_topielca") == 6)
			ok.call("letter looted", State.count("list_seweryna") == 1)
			var ui := t.get_first_node_in_group("ui")
			ok.call("use letter -> read", State.use_item("list_seweryna") == "read")
			ui.open_window("document", "list_seweryna")
			ok.call("letter quest started", State.quest_state("kto_mnie_wrobil") == "running")
			ui.close_window()
			ok.call("level 2 after letter", State.h("level") == 2 and State.h("lp") == 8)
			ok.call("ilma quest_done choice visible", State.check([["quest", "topielce", "running"], ["flag", "topielce_cleared"]]))
			State.run(dlg_ilma.nodes.quest_done.do)
			ok.call("topielce done + 60 amber", State.quest_state("topielce") == "done" and State.count("bursztyn") >= 80)
			var dlg_k: Dictionary = Data.dialogue("kostek")
			State.run(dlg_k.nodes.job_accept.do)
			ok.call("kostek done condition", State.check([["quest", "kosci", "running"], ["has", "kosc_topielca", 5]]))
			State.run(dlg_k.nodes.job_done.do)
			ok.call("kosci done, 1 bone left", State.quest_state("kosci") == "done" and State.count("kosc_topielca") == 1)
			ok.call("level 3 (xp >= 1200)", State.h("level") == 3 and State.h("xp") >= 1200)
			ok.call("learn 1h_1", State.learn("1h_1").begins_with("Nauczono") and State.talent() == 1)
			ok.call("sell bone", State.sell("kostek", "kosc_topielca").begins_with("Sprzedano"))
			ok.call("buy napar", State.buy("kostek", "napar_z_mchu").begins_with("Kupiono"))
			ok.call("axe needs str 13", State.can_equip("topor_wrakarza") != "")
			State.add_item("kurtka_wrakarza", 1, true)
			State.equip("kurtka_wrakarza")
			ok.call("armour look", State.look() == "wit_wrecker" and player.sprite.sprite_frames == Data.frames("wit_wrecker"))
			State.damage_hero(20)
			var hp_before := State.h("hp")
			ok.call("save", State.save_game(Vector2(100, 200)))
			State.heal(999)
			State.remove_item("napar_z_mchu")
			ok.call("load", State.load_game() and State.h("hp") == hp_before and State.count("napar_z_mchu") == 1 and State.talent() == 1)
			print("SELFTEST summary xp=%d lvl=%d lp=%d amber=%d" % [State.h("xp"), State.h("level"), State.h("lp"), State.count("bursztyn")])
		"explore":
			var ok := func(name: String, cond: bool) -> void: print("EXPLORE %s: %s" % ["OK  " if cond else "FAIL", name])
			var boxes := {}
			for n in t.get_nodes_in_group("interactables"):
				if n.get("container_id") != null:
					boxes[n.container_id] = n
			var map_boxes: int = JSON.parse_string(FileAccess.get_file_as_string("res://data/map.json")).containers.size()
			ok.call("all %d containers from the map" % map_boxes, boxes.size() == map_boxes)
			var stash: Node2D = boxes["c_skrytka_sosny"]
			player.global_position = stash.global_position + Vector2(0, 16)
			await t.create_timer(0.3).timeout
			stash.interact(player)
			ok.call("stash locked without key", not stash.opened())
			var body: Node2D = boxes["c_cialo_poszukiwacza"]
			player.state = "move"
			body.interact(player)
			ok.call("key + page from body", State.count("klucz_poszukiwacza") == 1 and State.count("kartka_z_dziennika") == 1)
			t.get_first_node_in_group("ui").open_window("document", "kartka_z_dziennika")
			ok.call("page read -> flag", State.flag("knows_stash"))
			await t.create_timer(0.6).timeout
			get_viewport().get_texture().get_image().save_png(path.replace(".png", "_page.png"))
			t.get_first_node_in_group("ui").close_window()
			await t.create_timer(0.3).timeout
			player.state = "move"
			stash.interact(player)
			ok.call("stash opened with key", stash.opened() and State.count("pierscien_mgly") == 1)
			await t.create_timer(0.5).timeout
		"savetest":
			var ok := func(name: String, cond: bool) -> void: print("SAVETEST %s: %s" % ["OK  " if cond else "FAIL", name])
			var total := t.get_nodes_in_group("enemies").size()
			var e1 := t.get_nodes_in_group("enemies")[0] as Node
			var e2 := t.get_nodes_in_group("enemies")[1] as Node
			e1.take_hit(999, Vector2.RIGHT)
			e2.take_hit(999, Vector2.RIGHT)
			e1.interact(player)                      # loot only the first body
			for pk in t.get_nodes_in_group("interactables"):
				if pk.get("pickup_id") == "p_ryby_beczki":
					pk.interact(player)
			await t.create_timer(0.3).timeout
			player.state = "move"
			player.global_position = Vector2(400, 300)
			ok.call("save", State.save_game(player.global_position))
			quick_load()
			await t.create_timer(0.6).timeout
			var p2 := t.get_first_node_in_group("player") as Node2D
			ok.call("position restored", p2.global_position.distance_to(Vector2(400, 300)) < 1.0)
			ok.call("2 fewer enemies alive", t.get_nodes_in_group("enemies").size() == total - 2)
			var corpses := 0
			var fish := false
			for n in t.get_nodes_in_group("interactables"):
				if n.get("stats") != null:
					corpses += 1
				if n.get("pickup_id") == "p_ryby_beczki":
					fish = true
			ok.call("1 unlooted corpse", corpses == 1)
			ok.call("picked item gone", not fish)
			ok.call("fish in inventory", State.count("suszona_ryba") == 4)
		"evening", "night", "dawn":
			var hour: float = {"evening": 20.6, "night": 1.5, "dawn": 6.3}[scenario]
			State.time = hour * 60.0
			State.time_skipped.emit()
			var world := t.get_first_node_in_group("world")
			player.global_position = world.spot("campfire") + Vector2(-28, 40)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(1.2).timeout
			for n in t.get_nodes_in_group("npcs"):
				print("NPC %s act=%s at %s" % [n.npc_id, n.act, n.global_position.round()])
		"schedule":
			var world := t.get_first_node_in_group("world")
			for hour in [8.0, 12.5, 20.5, 23.5, 3.0]:
				State.time = hour * 60.0 + 1440.0
				State.time_skipped.emit()
				await t.physics_frame
				var line := "SCHEDULE %05.2f:" % hour
				for n in t.get_nodes_in_group("npcs"):
					line += " %s=%s" % [n.npc_id, n.act]
				print(line)
			# walking: from noon to 13:00 Brog walks from the fire back to work
			State.time = 12.9 * 60.0 + 1440.0
			State.time_skipped.emit()
			await t.physics_frame
			State.time = 13.0 * 60.0 + 1440.0 + 1.0
			State.hour_changed.emit(13)
			var brog: Node2D = null
			for n in t.get_nodes_in_group("npcs"):
				if n.npc_id == "brog":
					brog = n
			var start := brog.global_position
			await t.create_timer(4.0).timeout
			print("SCHEDULE walk: brog act=%s moved=%d px, dist_to_work=%d" % [brog.act, start.distance_to(brog.global_position), brog.global_position.distance_to(world.spot("brog_work"))])
		"livetest":
			var ok := func(name: String, cond: bool) -> void: print("LIVETEST %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui := t.get_first_node_in_group("ui")
			var npc := {}
			for n in t.get_nodes_in_group("npcs"):
				npc[n.npc_id] = n
			var map_npcs: int = JSON.parse_string(FileAccess.get_file_as_string("res://data/map.json")).npcs.size()
			ok.call("all %d people from the map are here" % map_npcs, npc.size() == map_npcs)
			State.time = 1440.0 + 3.0 * 60.0
			State.time_skipped.emit()
			await t.physics_frame
			ok.call("kostek sleeps at 3:00", npc.kostek.act == "sleep" and npc.kostek.prompt().begins_with("Obudź"))
			npc.kostek.interact(player)
			await t.create_timer(0.2).timeout
			ok.call("waking opens grumpy dialogue", ui.dialogue.active and ui.dialogue._text.text.begins_with("Kradną"))
			ui.dialogue._finish()
			ok.call("night condition", State.check([["night"]]))
			var day_before := State.day()
			State.run([["sleep", 9]])
			ok.call("sleep until 9:00", is_equal_approx(State.hour_f(), 9.0) and State.day() == day_before)
			await t.physics_frame
			ok.call("kostek awake after rest (sleeps 2-8)", npc.kostek.act != "sleep")
			State.damage_hero(10)
			State.run([["sleep", 12]])
			ok.call("rest heals", State.h("hp") == State.h("hp_max"))
			var dm: Dictionary = Data.dialogue("marta")
			State.run(dm.nodes.quest_accept.do)
			var carrier: Node = null
			for e in t.get_nodes_in_group("enemies"):
				if e.loot_extra.has("siec_marty"):
					carrier = e
			ok.call("one topielec carries the net", carrier != null)
			carrier.take_hit(999, Vector2.RIGHT)
			player.state = "move"
			carrier.interact(player)
			ok.call("net looted", State.count("siec_marty") == 1)
			ok.call("marta: return option", State.check([["quest", "siec", "running"], ["has", "siec_marty", 1]]))
			State.run(dm.nodes.quest_done.do)
			ok.call("marta quest done", State.quest_state("siec") == "done" and State.count("siec_marty") == 0)
			ok.call("daily fish available", State.check([["daily", "marta_fish"]]))
			State.run(dm.nodes.fish_daily.do)
			ok.call("daily fish used up today", not State.check([["daily", "marta_fish"]]))
			State.run([["sleep", 8]])
			ok.call("daily fish next day", State.check([["daily", "marta_fish"]]))
			ok.call("music mood set", Audio.mood in ["day", "night", "combat"])
		"tidetest":
			var ok := func(name: String, cond: bool) -> void: print("TIDETEST %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			ok.call("starts 05:30 at low tide", is_equal_approx(State.hour_f(), 5.5 + 0.8 / 60.0 * 60.0 / 60.0) or State.tide_level() == 0.0)
			ok.call("prologue quest running", State.quest_state("lad") == "running")
			ok.call("start region = Łachy", world._region == "Łachy")
			ok.call("not wading at low tide", not player.wading)
			ok.call("spawn is dry even at high tide", not world._tide_cells.has(Vector2i(player.global_position / 16.0)))
			for e in t.get_nodes_in_group("enemies"):
				e.queue_free()                                          # only the sea, nobody to bite
			player.global_position = Vector2(30.0 * 32, 45.5 * 32)      # walk out onto the flats
			State.time = 12.0 * 60.0
			await t.create_timer(0.6).timeout
			ok.call("high tide at noon", State.tide_level() == 1.0)
			ok.call("wading on the flats at high tide", player.wading)
			var hp := State.h("hp")
			await t.create_timer(1.6).timeout
			ok.call("the water does not hurt", State.h("hp") == hp)
			# seven hours out of twelve are dry
			var dry := 0
			for m in 1440:
				State.time = 1440.0 + m
				dry += 1 if State.low_tide() else 0
			ok.call("the flats are dry 14 hours a day (%d min)" % dry, absi(dry - 14 * 60) <= 4)
			var ebb := func(dlg: String) -> bool:
				return Data.dialogue(dlg).nodes.start.choices.any(func(c) -> bool: return c.goto == "sleep_ebb" and State.check(c.get("if", [])))
			for hour in [0.0, 2.0, 3.4, 10.6, 12.0, 15.0, 15.45, 22.6, 23.9]:
				State.time = 1440.0 * 2 + hour * 60.0
				ok.call("%05.2f: rest until the ebb is offered" % hour, ebb.call("ognisko") and ebb.call("lozko"))
				var before := State.time
				State.run(Data.dialogue("ognisko").nodes.sleep_ebb.do)
				ok.call("…and one wakes on time (%s, %s)" % [State.clock_text(), t.get_first_node_in_group("ui").tide_text()], State.low_tide() and not State.is_night()
						and State.time - before < 7.0 * 60.0 and State.tide_turns_in() > 5.0)
			for hour in [7, 19]:
				State.run([["sleep", hour]])
				ok.call("sleeping until %d:00: dry sand for over 3 hours" % hour, State.low_tide() and State.tide_turns_in() > 3.0)
				ok.call("no need to wait for the ebb", not ebb.call("ognisko"))
			State.time = 17.5 * 60.0
			await t.create_timer(0.6).timeout
			ok.call("low tide again at 17:30", State.tide_level() == 0.0 and not player.wading)
			State.heal(999)
			player.global_position = world.spot("ilma_post") + Vector2(0, 30)
			await t.create_timer(1.2).timeout
			ok.call("entering Przystań finishes the prologue", State.quest_state("lad") == "done")
		"baytest":
			var ok := func(name: String, cond: bool) -> void: print("BAYTEST %s: %s" % ["OK  " if cond else "FAIL", name])
			var dj: Dictionary = Data.dialogue("jagna")
			var dt: Dictionary = Data.dialogue("teo")
			var dm: Dictionary = Data.dialogue("mila")
			var dk: Dictionary = Data.dialogue("kostek")
			State.run(dj.nodes.join.do)
			ok.call("admission started", State.quest_state("proba_wrakarzy") == "running")
			State.run(dt.nodes.job_accept.do)
			var box: Node = null
			for n in t.get_nodes_in_group("interactables"):
				if n.get("container_id") == "c_szczupak":
					box = n
			ok.call("wreck chest exists", box != null)
			player.state = "move"
			box.interact(player)
			ok.call("kufer from the wreck", State.count("kufer_kapitana") == 1)
			State.run(dt.nodes.job_done.do)
			ok.call("teo supports", State.flag("support_teo") and State.quest_state("kufer") == "done")
			State.run(dm.nodes.job_accept.do)
			ok.call("got the package", State.count("paczka_mili") == 1)
			ok.call("kostek option: deliver", State.check([["has", "paczka_mili", 1]]))
			State.run(dk.nodes.paczka.do)
			ok.call("delivered", State.flag("paczka_delivered") and State.count("paczka_mili") == 0)
			ok.call("mila done option", State.check([["quest", "paczka", "running"], ["flag", "paczka_delivered"], ["!flag", "paczka_opened"]]))
			State.run(dm.nodes.job_done.do)
			State.run(dk.nodes.job_accept.do)
			State.add_item("kosc_topielca", 5, true)
			State.run(dk.nodes.job_done.do)
			ok.call("all three support", State.flag("support_kostek") and State.flag("support_teo") and State.flag("support_mila"))
			ok.call("jagna final step offered", State.check([["quest", "proba_wrakarzy", "running"], ["flag", "support_kostek"], ["flag", "support_teo"], ["flag", "support_mila"]]))
			State.run(dj.nodes.all_support.do)
			ok.call("final task: map from Halbor", State.flag("wrakarze_final_task"))
			# the other path: opening the package
			State.new_game()
			State.run(dm.nodes.job_accept.do)
			ok.call("open package", State.use_item("paczka_mili").begins_with("Łamiesz") and State.count("czarna_sol") == 3)
			ok.call("mila refuses", State.check([["quest", "paczka", "running"], ["flag", "paczka_opened"]]))
			State.run(dm.nodes.job_fail.do)
			ok.call("package quest failed", State.quest_state("paczka") == "failed")
		"bayview", "flood":
			var world := t.get_first_node_in_group("world")
			if scenario == "bayview":
				State.time = 10.5 * 60.0
				State.time_skipped.emit()
				player.global_position = world.spot("bay_fire") + Vector2(-40, 26)
			else:
				State.time = 10.4 * 60.0
				player.global_position = Vector2(34.0 * 32, 44.2 * 32)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(2.6).timeout
		"doortest":
			var ok := func(name: String, cond: bool) -> void: print("DOORTEST %s: %s" % ["OK  " if cond else "FAIL", name])
			State.time = 1440.0 + 12.0 * 60.0
			go_to("karczma", "entrance")
			await t.create_timer(1.0).timeout
			var lvl := t.get_first_node_in_group("world")
			ok.call("in the tavern", lvl.scene_id == "karczma" and State.scene == "karczma")
			ok.call("entering an interior does not clear Przystań", not State.flag("topielce_cleared"))
			var present := {}
			for n in t.get_nodes_in_group("npcs"):
				present[n.npc_id] = n.present
			ok.call("Hela, Tobiasz, Lucek here at noon", present.get("hela", false) and present.get("tobiasz", false) and present.get("lucek", false))
			go_to("world", "door_karczma_out")
			await t.create_timer(1.0).timeout
			lvl = t.get_first_node_in_group("world")
			var pl := t.get_first_node_in_group("player") as Node2D
			ok.call("back outside at the tavern door", lvl.scene_id == "world" and pl.global_position.distance_to(lvl.spot("door_karczma_out")) < 2.0)
			var halbor: Node = null
			for n in t.get_nodes_in_group("npcs"):
				if n.npc_id == "halbor":
					halbor = n
			ok.call("Halbor not outside at noon", not halbor.present)
			State.time = 1440.0 + 20.5 * 60.0
			State.hour_changed.emit(20)
			await t.physics_frame
			ok.call("Halbor at the yard fire at 20:30", halbor.present and halbor.act == "sit")
			player = pl
		"trespasstest":
			var ok := func(name: String, cond: bool) -> void: print("TRESPASS %s: %s" % ["OK  " if cond else "FAIL", name])
			State.time = 1440.0 + 12.0 * 60.0
			go_to("wieza", "entrance")
			await t.create_timer(1.0).timeout
			var lvl := t.get_first_node_in_group("world")
			var pl := t.get_first_node_in_group("player") as Node2D
			var who := {}
			for n in t.get_nodes_in_group("npcs"):
				who[n.npc_id] = n
			pl.global_position = lvl.spot("halbor_desk") + Vector2(0, 26)
			await t.create_timer(1.2).timeout
			ok.call("talking to Halbor at his desk is fine", not who.halbor.hostile and lvl._trespass == 0.0)
			pl.global_position = Vector2(3.0 * 32, 9.8 * 32)
			await t.create_timer(1.2).timeout
			ok.call("Halbor warns an intruder in his quarters", lvl._trespass > 0.0 and not who.halbor.hostile)
			pl.global_position = lvl.spot("entrance")
			await t.create_timer(1.0).timeout
			ok.call("leaving in time is forgiven", lvl._trespass == 0.0 and not State.flag("intruz_halbor"))
			pl.global_position = Vector2(3.0 * 32, 9.8 * 32)
			await t.create_timer(5.0).timeout
			ok.call("staying gets you thrown out", who.halbor.hostile and State.flag("intruz_halbor"))
			State.run([["join", "straznicy"]])
			for n in who.values():
				n.calm_down()
			pl.global_position = Vector2(11.0 * 32, 9.6 * 32)
			await t.create_timer(1.5).timeout
			ok.call("a guard may enter the store room", lvl._trespass == 0.0 and not who.bodo.hostile)
			State.faction = ""
			State.time = 1440.0 * 2 + 3.0 * 60.0
			State.time_skipped.emit()
			await t.create_timer(0.5).timeout
			pl.global_position = Vector2(3.0 * 32, 9.8 * 32)
			await t.create_timer(1.5).timeout
			ok.call("at night they sleep and see nothing", lvl._trespass == 0.0 and who.halbor.act == "sleep")
			ok.call("Halbor remembers", Data.dialogue("halbor").greet.any(func(g) -> bool:
				return g["if"] == [["flag", "intruz_halbor"]] and State.check(g["if"])))
			player = pl
		"voicetest":
			# no synthetic voices: dialogue is read, not heard; a real recording under the right name would play
			var ok := func(name: String, cond: bool) -> void: print("VOICE %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui := t.get_first_node_in_group("ui")
			var v: AudioStreamPlayer = Audio._voice
			ok.call("no synthetic voices in the game", not Audio.has_voices())
			ui.start_dialogue("ilma")
			await t.create_timer(0.3).timeout
			ok.call("Ilma's dialogue runs in silence", ui.dialogue.active and not v.playing)
			for i in 12:
				if ui.dialogue._list.visible:
					break
				await _key(KEY_E)
				await t.create_timer(0.05).timeout
			ok.call("the dialogue still reaches its choices", ui.dialogue._list.visible)
			ui.dialogue._finish()
			ui.open_window("menu", "pause")
			ui.windows.menu._go("settings")
			var acts: Array = ui.windows.menu._items.map(func(i) -> String: return i.act)
			ok.call("settings: no voices switch, effects only", not acts.has("voices") and ui.windows.menu._setting_text("sfx").begins_with("Efekty:"))
			ui.close_window()
			await _key(KEY_F2)
			ok.call("F2 does nothing without recordings", Audio.voices_on)
		"pigeontest", "dovecote":
			var ok := func(name: String, cond: bool) -> void: print("PIGEON %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			var avail := func(dlg: String, node: String, goto: String) -> bool:
				var n: Dictionary = Data.dialogue(dlg).nodes[node]
				for c in n.choices:
					if c.goto == goto and State.check(c.get("if", [])):
						return true
				return false
			var lucek: Node = null
			for n in t.get_nodes_in_group("npcs"):
				if n.npc_id == "lucek":
					lucek = n
			State.time = 1440.0 + 5.3 * 60.0
			State.time_skipped.emit()
			await t.process_frame
			ok.call("no dovecote visits in chapter I", not lucek.present)
			State.set_flag("chapter", 3)
			State.time_skipped.emit()
			await t.process_frame
			ok.call("chapter III: Lucek at the dovecote at dawn", lucek.present and lucek.act == "work")
			if scenario == "dovecote":
				player.global_position = world.spot("golebnik") + Vector2(-60, 70)
				player.get_node("Camera2D").reset_smoothing()
				await t.create_timer(2.0).timeout
			else:
				ok.call("Hela asks about the pigeons", avail.call("hela", "start", "pigeons"))
				State.run(Data.dialogue("hela").nodes.pigeons.do)
				player.global_position = world.spot("golebnik") + Vector2(0, 60)
				await t.create_timer(0.8).timeout
				ok.call("Wit sees him", State.flag("golebie_seen"))
				var barrel: Node = null
				for n in t.get_nodes_in_group("flag_prop"):
					if n.get("container_id") == "c_beczka_studnia":
						barrel = n
				ok.call("the letter drop is hidden before Lucek talks", barrel != null and not barrel.can_interact())
				ok.call("Lucek can be asked", avail.call("lucek", "start", "pigeons"))
				State.run(Data.dialogue("lucek").nodes.pigeons.do)
				await t.process_frame
				ok.call("…then the barrel can be searched", barrel.can_interact())
				player.state = "move"
				barrel.interact(player)
				ok.call("letter to S. found", State.count("list_do_s") == 1)
				ok.call("Hela gets the letter", avail.call("hela", "start", "pigeons_letter"))
				ok.call("no forging without the cartographer's tools", not avail.call("hela", "pigeons_letter", "pigeons_forge"))
				State.add_item("przybory_kartografa", 1, true)
				ok.call("forging with them", avail.call("hela", "pigeons_letter", "pigeons_forge"))
				State.run(Data.dialogue("hela").nodes.pigeons_forge.do)
				ok.call("on the mainland Wit is dead now", State.flag("seweryn_thinks_dead") and State.quest_state("golebie") == "done")
		"heisttest":
			var ok := func(name: String, cond: bool) -> void: print("HEIST %s: %s" % ["OK  " if cond else "FAIL", name])
			State.time = 1440.0 + 12.0 * 60.0
			go_to("wieza", "entrance")
			await t.create_timer(1.0).timeout
			var ui := t.get_first_node_in_group("ui")
			var pl := t.get_first_node_in_group("player") as Node2D
			var chest: Node = null
			for n in t.get_nodes_in_group("interactables"):
				if n.get("container_id") == "c_skrzynia_halbora":
					chest = n
			ok.call("Halbor's chest found", chest != null)
			pl.global_position = chest.global_position + Vector2(0, 20)
			chest.interact(pl)
			ok.call("cannot pick without the skill", not ui.is_blocking() and not chest.opened())
			State.hero.talent_zamki = 1
			State.add_item("wytrych", 3, true)
			State.add_item("bursztyn", 200, true)
			chest.interact(pl)
			await t.create_timer(0.2).timeout
			ok.call("caught at noon (Halbor/Bodo watching)", ui.dialogue.active and ui.dialogue._text.text.begins_with("Ej!"))
			ui.dialogue._finish()
			await t.create_timer(0.3).timeout
			State.time = 1440.0 + 20.5 * 60.0
			State.hour_changed.emit(20)
			await t.physics_frame
			var anyone := false
			for n in t.get_nodes_in_group("npcs"):
				anyone = anyone or n.present
			ok.call("tower empty at 20:30", not anyone)
			var klin: Node = null
			for n in t.get_nodes_in_group("flag_prop"):
				if n.get("container_id") == "c_klin":
					klin = n
			State.set_flag("fleet_here")
			State.start_quest("klucz_plywow", "-")
			var by_desk := func(hour: float) -> void:
				State.time = 1440.0 + hour * 60.0
				State.time_skipped.emit()
				State.hour_changed.emit(int(hour))
				pl.global_position = klin.global_position + Vector2(0, 16)
				await t.physics_frame
				await t.physics_frame
			await by_desk.call(12.0)
			ok.call("at noon the wedge is watched: %s" % klin.prompt(), klin.can_interact() and klin.prompt().ends_with("(ktoś patrzy)"))
			klin.interact(pl)
			ok.call("caught: Wit has nothing, the owner takes no bribe", State.count("klin_grobli") == 0 and ui.dialogue.active and State.flag("theft_owner"))
			ui.dialogue._finish()
			State.last_theft_faction = "straznicy"
			State.run([["look_away"]])
			ok.call("bribed people are no help while Halbor looks", not klin._witnesses().is_empty())
			for n in t.get_nodes_in_group("npcs"):
				if n.npc_id == "halbor":
					n._set_present(false)
			ok.call("…but they are when he is away", klin._witnesses().is_empty())
			State.time += 61.0
			ok.call("for an hour", not klin._witnesses().is_empty() or t.get_nodes_in_group("npcs").all(func(n) -> bool: return not n.present or n.global_position.distance_to(pl.global_position) > 170.0))
			await by_desk.call(20.5)
			ok.call("at 20:30 nobody looks", not klin.prompt().contains("patrzy"))
			klin.interact(pl)
			await t.create_timer(0.6).timeout
			ok.call("the wedge is Wit's", State.count("klin_grobli") == 1)
			pl.state = "move"
			pl.global_position = chest.global_position + Vector2(0, 20)
			await t.physics_frame
			chest.interact(pl)
			await t.create_timer(0.2).timeout
			ok.call("lockpick window opens", ui.current == "lockpick")
			var lp: Node = ui.windows.lockpick
			lp._try("R")          # wrong first move
			ok.call("wrong move resets", lp._pos == 0)
			for c in "LRRLR":
				if ui.current == "lockpick":
					lp._try(c)
			await t.create_timer(0.2).timeout
			ok.call("map stolen", State.count("mapa_plywow") == 1 and State.flag("mapa_stolen"))
			State.run(Data.dialogue("jagna").nodes.join.do)
			State.set_flag("wrakarze_final_task")
			ok.call("jagna accepts the map", State.check([["flag", "wrakarze_final_task"], ["has", "mapa_plywow", 1], ["no_faction"]]))
			State.run(Data.dialogue("jagna").nodes.joined.do)
			ok.call("joined Wrakarze", State.faction == "wrakarze" and State.count("kurtka_wrakarza") >= 1)
			ok.call("Halbor admission closed for Wrakarz", not State.check([["no_faction"]]))
		"guardtest":
			var ok := func(name: String, cond: bool) -> void: print("GUARD %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			State.time = 1440.0 + 23.0 * 60.0
			State.time_skipped.emit()
			await t.physics_frame
			var door: Node = null
			for n in t.get_nodes_in_group("interactables"):
				if n.get("target") == "wieza":
					door = n
			player.global_position = door.global_position + Vector2(0, 12)
			await t.physics_frame
			var ui := t.get_first_node_in_group("ui")
			door.interact(player)
			await t.create_timer(0.2).timeout
			ok.call("Kamień stops you at night", ui.dialogue.active and State.scene == "world")
			ui.dialogue._finish()
			State.add_item("bursztyn", 100, true)
			State.run(Data.dialogue("kamien").nodes.bribe.do)
			ok.call("bribe accepted", not door._night_closed())
		"defensetest":
			var ok := func(name: String, cond: bool) -> void: print("DEFENSE %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			State.run(Data.dialogue("halbor").nodes.join.do)
			for f in ["support_brog", "support_waclaw", "support_kamien"]:
				State.set_flag(f)
			State.run(Data.dialogue("halbor").nodes.night.do)
			State.time = 1440.0 + 21.5 * 60.0
			player.global_position = world.spot("fort_fire_f") + Vector2(0, 10)
			await t.create_timer(1.2).timeout
			var raiders := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "obrona")
			ok.call("5 drowned attack the tower", raiders.size() == 5)
			for e in raiders:
				e.take_hit(999, Vector2.UP)
			await t.create_timer(1.2).timeout
			ok.call("defence done", State.flag("defense_done"))
			State.run(Data.dialogue("halbor").nodes.joined.do)
			ok.call("joined Strażnicy", State.faction == "straznicy" and State.flag("joined_guards"))
			ok.call("Brog can teach Mistrz now", State.check([["flag", "joined_guards"]]))
		"tavern", "tower":
			State.time = 1440.0 + (19.5 if scenario == "tavern" else 13.0) * 60.0
			go_to("karczma" if scenario == "tavern" else "wieza", "entrance")
			await t.create_timer(1.6).timeout
		"fort":
			State.time = 1440.0 + 20.6 * 60.0
			State.time_skipped.emit()
			var world := t.get_first_node_in_group("world")
			player.global_position = world.spot("fort_fire_f") + Vector2(10, 30)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(2.0).timeout
		"reacttest":
			var ok := func(name: String, cond: bool) -> void: print("REACT %s: %s" % ["OK  " if cond else "FAIL", name])
			State.time = 1440.0 + 10.0 * 60.0
			State.time_skipped.emit()
			await t.physics_frame
			var npc := {}
			for n in t.get_nodes_in_group("npcs"):
				npc[n.npc_id] = n
			State.add_item("bursztyn", 80, true)
			var amber := State.count("bursztyn")
			player.weapon_out = true
			player.global_position = npc.brog.global_position + Vector2(0, 30)
			await t.create_timer(2.0).timeout
			ok.call("Brog gets nervous at a drawn sword", npc.brog.nervous >= 1.0 and not npc.brog.hostile)
			await t.create_timer(4.5).timeout
			ok.call("…and attacks after a few seconds", npc.brog.hostile or player.state == "knocked")
			var waited := 0.0
			while player.state != "knocked" and waited < 20.0:
				await t.create_timer(0.25).timeout
				waited += 0.25
			ok.call("guard knocks the hero out (not dead)", player.state == "knocked" and State.h("hp") >= 1)
			await t.create_timer(0.3).timeout
			ok.call("robbed while unconscious", State.count("bursztyn") < amber)
			ok.call("guard calmed down", not npc.brog.hostile)
			await t.create_timer(2.6).timeout
			ok.call("hero gets up", player.state == "move")
			player.weapon_out = false
			player.global_position = npc.kostek.global_position + Vector2(-20, 0)
			player.facing = "right"
			State.heal(999)
			for i in 6:
				if npc.kostek.act != "knocked":
					npc.kostek.take_hit(State.melee_damage(), Vector2.RIGHT)
					await t.create_timer(0.3).timeout
			ok.call("Kostek knocked out, not killed", npc.kostek.act == "knocked")
			ok.call("nearby Ilma (other camp) not hostile", not npc.ilma.hostile)
			var before := State.count("bursztyn")
			npc.kostek.interact(player)
			ok.call("search the unconscious", State.count("bursztyn") > before and not npc.kostek.can_interact())
			State.time += 61.0
			await t.create_timer(0.2).timeout
			ok.call("Kostek gets up after an hour", npc.kostek.act != "knocked" and npc.kostek.hp == npc.kostek.max_hp())
			var ui := t.get_first_node_in_group("ui")
			State.set_flag("met_kostek")
			ui.start_dialogue("kostek")
			await t.create_timer(0.1).timeout
			ok.call("…and remembers", ui.dialogue._text.text.begins_with("Ty… Najpierw mnie pobiłeś"))
			ui.dialogue._finish()
		"fightview":
			State.time = 1440.0 + 10.0 * 60.0
			State.time_skipped.emit()
			await t.physics_frame
			for n in t.get_nodes_in_group("npcs"):
				if n.npc_id == "kostek":
					n.take_hit(999, Vector2.RIGHT)
					player.global_position = n.global_position + Vector2(30, 8)
				if n.npc_id == "ilma":
					n.become_hostile()
			player.weapon_out = false
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(1.1).timeout
		"ecotest":
			var ok := func(name: String, cond: bool) -> void: print("ECO %s: %s" % ["OK  " if cond else "FAIL", name])
			var crabs := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.enemy_type == "krab")
			var night := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.enemy_type == "topielec_noc")
			var bare := Data.items.keys().filter(func(id) -> bool: return Data.icon(id) == null)
			ok.call("every item has a picture %s" % [bare], bare.is_empty())
			ok.call("15 crabs, 6 night drowned", crabs.size() == 15 and night.size() == 6)
			await t.physics_frame
			ok.call("crabs out at dawn low tide", crabs.all(func(c) -> bool: return c._out))
			ok.call("night drowned hidden at dawn", night.all(func(c) -> bool: return not c._out))
			State.time = 12.0 * 60.0
			await t.create_timer(0.2).timeout
			ok.call("crabs hide at high tide", crabs.all(func(c) -> bool: return not c._out))
			State.time = 23.0 * 60.0
			await t.create_timer(0.2).timeout
			ok.call("drowned walk out at night", night.all(func(c) -> bool: return c._out))
			State.time = 1440.0 + 17.5 * 60.0
			await t.create_timer(0.2).timeout
			var c0: Node2D = crabs[0]
			player.global_position = c0.global_position + Vector2(0, 50)
			await t.create_timer(0.6).timeout
			ok.call("crab warns instead of attacking", c0._warn > 0.0 and not c0.angry and c0.state != "chase")
			player.global_position = c0.global_position + Vector2(0, 38)
			await t.create_timer(1.8).timeout
			ok.call("ignored warning -> crab attacks", c0.angry)
			var mates := crabs.filter(func(c) -> bool: return c != c0 and c.global_position.distance_to(c0.home) < 130.0)
			ok.call("its group joins in", mates.size() > 0 and mates.all(func(c) -> bool: return c.angry))
			var gull: Node = t.current_scene.get_node("Entities/Mewa_1")
			player.global_position = gull.global_position + Vector2(30, 0)
			await t.create_timer(0.3).timeout
			ok.call("seagull flies away", gull._state == "fly")
		"beach":
			State.time = 1440.0 + 17.0 * 60.0
			State.time_skipped.emit()
			player.global_position = Vector2(40.0 * 32, 43.4 * 32)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(1.5).timeout
		"crafttest":
			var ok := func(name: String, cond: bool) -> void: print("CRAFT %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui := t.get_first_node_in_group("ui")
			var og: Dictionary = Data.dialogue("ognisko")
			ok.call("campfire offers cooking", og.nodes.has("craft_pieczony_krab"))
			State.add_item("mieso_kraba", 2, true)
			ui.start_dialogue("ognisko")
			await t.create_timer(0.3).timeout
			ui.dialogue._next_line()
			await t.create_timer(0.1).timeout
			var opts: Array = ui.dialogue._choices.map(func(c) -> String: return c.goto)
			ok.call("cook option visible with meat", opts.has("craft_pieczony_krab"))
			ui.dialogue._choose(opts.find("craft_pieczony_krab"))
			await t.create_timer(0.2).timeout
			ok.call("hero works at the fire", player.state == "busy")
			await t.create_timer(2.3).timeout
			ok.call("cooked crab", State.count("pieczony_krab") == 1 and State.count("mieso_kraba") == 1)
			var al: Dictionary = Data.dialogue("alchemia")
			State.add_item("ziele_mgly", 3, true)
			State.add_item("skorupa_kraba", 1, true)
			ok.call("napar needs 2 herbs", State.check(al.nodes.start.choices[0]["if"]) or State.check(al.nodes.start.choices[1]["if"]))
			var esencja: Dictionary = al.nodes.start.choices.filter(func(c) -> bool: return c.goto == "craft_esencja_plywow")[0]
			ok.call("essence locked without alchemy", not State.check(esencja["if"]))
			State.run([["craft", "napar_z_mchu"]])
			State.finish_craft("napar_z_mchu")
			State.hero.talent_alchemia = 1
			ok.call("essence available after training", State.check(esencja["if"]))
			State.run([["craft", "esencja_plywow"]])
			State.finish_craft("esencja_plywow")
			ok.call("essence brewed", State.count("esencja_plywow") >= 1 and State.count("skorupa_kraba") == 0)
		"plaza":
			State.time = 1440.0 + 11.0 * 60.0
			State.time_skipped.emit()
			var world := t.get_first_node_in_group("world")
			player.global_position = world.spot("ilma_post") + Vector2(-20, 34)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(5.5).timeout
		"misttest":
			var ok := func(name: String, cond: bool) -> void: print("MIST %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			var d: Dictionary = Data.dialogue("oskolm")
			State.run(d.nodes.join.do)
			ok.call("trial started", State.quest_state("proba_mgly") == "running")
			ok.call("Ilma refuses before the drowned are gone", State.check([["quest", "proba_mgly", "running"], ["!quest", "topielce", "done"]]))
			for f in ["support_ilma", "support_tarn", "support_ivi"]:
				State.set_flag(f)
			State.run(d.nodes.path.do)
			State.time = 1440.0 + 22.0 * 60.0
			ok.call("weapon blocks the start", not State.check([["no_weapon"]]))
			State.unequip("weapon")
			player.weapon_out = false
			ok.call("unarmed at night: can start", State.check(d.nodes.start.choices.filter(func(c) -> bool: return c.goto == "go")[0]["if"]))
			State.run(d.nodes.go.do)
			for k in [1, 2, 3, 4]:
				player.global_position = world.spot("mist_%d" % k)
				await t.create_timer(0.6).timeout
			ok.call("four stones lit", int(State.flags.get("mist_step", 0)) == 4)
			player.global_position = world.spot("mist_end")
			await t.create_timer(0.6).timeout
			ok.call("Old Stone reached", State.flag("mist_trial_done") and not State.flag("mist_trial_active"))
			State.run(d.nodes.joined.do)
			ok.call("joined Lud Mgieł", State.faction == "mgla" and State.count("plaszcz_mgiel") == 1)
			State.equip("plaszcz_mgiel")
			await t.physics_frame
			ok.call("mist cloak look", State.look() == "wit_mist")
			State.new_game()
			State.run(d.nodes.join.do)
			State.set_flag("mist_explained")
			State.unequip("weapon")
			State.time = 1440.0 + 22.0 * 60.0
			State.run(d.nodes.go.do)
			State.equip("zardzewialy_kord")
			State.add_item("zardzewialy_kord", 1, true)
			State.equip("zardzewialy_kord")
			await t.create_timer(0.7).timeout
			ok.call("drawing iron on the path fails the trial", not State.flag("mist_trial_active"))
			ok.call("mist exists over the forest", world.get_node_or_null("Mist") != null)
		"circle", "mistnight":
			var world := t.get_first_node_in_group("world")
			if scenario == "circle":
				State.time = 1440.0 + 9.5 * 60.0
				State.time_skipped.emit()
				player.global_position = world.spot("mgla_fire_f") + Vector2(0, 40)
			else:
				State.time = 1440.0 + 23.0 * 60.0
				State.time_skipped.emit()
				State.set_flag("mist_trial_active")
				State.set_flag("mist_step", 2)
				world._relight_mist_path()
				State.unequip("weapon")
				player.weapon_out = false
				player.global_position = world.spot("mist_2") + Vector2(-30, 30)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(5.0).timeout
		"maptest":
			var ok := func(name: String, cond: bool) -> void: print("MAP %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			var ui := t.get_first_node_in_group("ui")
			await _key(KEY_M)
			ok.call("no map without paper", ui.current == "")
			State.add_item("przybory_kartografa", 1, true)
			ok.call("start drawing", State.use_item("przybory_kartografa").begins_with("Zaczynasz") and State.quest_state("pierwsza_mapa") == "running")
			for sp in ["ilma_post", "jagna_post", "fort_fire", "oskolm_post", "pond_n"]:
				player.global_position = world.spot(sp)
				await t.create_timer(0.7).timeout
			player.global_position = Vector2(30 * 32, 45 * 32)
			await t.create_timer(0.7).timeout
			ok.call("areas explored", State.world.explored.size() > 60)
			ok.call("5+ regions on the map", State.world.mapped_regions.size() >= 5)
			ok.call("quest Pierwsza mapa done", State.quest_state("pierwsza_mapa") == "done")
			await _key(KEY_M)
			await t.create_timer(0.4).timeout
			ok.call("map window opens", ui.current == "map")
		"chaptertest":
			var ok := func(name: String, cond: bool) -> void: print("CHAPTER %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			var box: Node = null
			for n in t.get_nodes_in_group("chapter_2"):
				if n.get("container_id") == "c_krolewski_wrak":
					box = n
			var cap := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.enemy_type == "topielec_kapitan")
			ok.call("royal wreck hidden in chapter I", box != null and not box.visible and not box.can_interact())
			ok.call("captain not out in chapter I", cap.size() == 1 and not cap[0]._out)
			State.run([["join", "wrakarze"]])
			State.time += 6.0 * 60.0 + 5.0
			await t.create_timer(0.7).timeout
			ok.call("chapter II starts after joining", int(State.flags.get("chapter", 1)) == 2 and State.quest_state("krolewski_wrak") == "running")
			ok.call("wreck appears", box.visible)
			State.time = 1440.0 * 2 + 17.5 * 60.0
			await t.create_timer(0.4).timeout
			ok.call("captain guards it", cap[0]._out)
			cap[0].take_hit(999, Vector2.RIGHT)
			player.state = "move"
			box.interact(player)
			ok.call("letter found", State.count("pieczec_seweryna") == 1 and State.flag("opened_c_krolewski_wrak"))
			ok.call("reading starts the Seweryn thread", State.use_item("pieczec_seweryna") == "read")
			t.get_first_node_in_group("ui").open_window("document", "pieczec_seweryna")
			ok.call("quest Pieczęć Seweryna", State.quest_state("pieczec") == "running")
			t.get_first_node_in_group("ui").close_window()
			State.run(Data.dialogue("jagna").nodes.wrak.do)
			ok.call("reported to Jagna", State.quest_state("krolewski_wrak") == "done")
			State.add_item("skorupa_kraba", 6, true)
			State.add_item("bursztyn", 100, true)
			State.run(Data.dialogue("kleszcz").nodes.offer.do)
			State.run(Data.dialogue("kleszcz").nodes.craft.do)
			ok.call("crab armour forged", State.count("pancerz_krabi") == 1)
			State.equip("pancerz_krabi")
			ok.call("crab armour look", State.look() == "wit_crab")
		"factiontest":
			var ok := func(name: String, cond: bool) -> void: print("FACTION %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			var ui := t.get_first_node_in_group("ui")
			var avail := func(dlg: String, goto: String) -> bool:
				for c in Data.dialogue(dlg).nodes.start.choices:
					if c.goto == goto and State.check(c.get("if", [])):
						return true
				return false
			var run := func(dlg: String, node: String) -> void: State.run(Data.dialogue(dlg).nodes[node].get("do", []))
			var box_of := func(id: String) -> Node:
				for n in t.get_nodes_in_group("interactables") + t.get_nodes_in_group("chapter_2"):
					if n.get("container_id") == id:
						return n
				return null
			# --- Strażnicy: Patrol na grobli
			State.run([["join", "straznicy"]])
			ok.call("no patrol in chapter I", not avail.call("kamien", "patrol_offer"))
			State.set_flag("chapter", 2)
			world._apply_chapter()
			ok.call("Kamień offers the patrol", avail.call("kamien", "patrol_offer"))
			run.call("kamien", "patrol_offer")
			State.time = 1440.0 + 12.0 * 60.0
			player.global_position = world.spot("patrol_1")
			await t.create_timer(0.7).timeout
			ok.call("patrol needs the night", int(State.flags.get("patrol_step", 0)) == 0)
			State.time = 1440.0 + 23.0 * 60.0
			State.time_skipped.emit()
			for k in [1, 2, 3]:
				player.global_position = world.spot("patrol_%d" % k)
				await t.create_timer(0.7).timeout
			var pat := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "patrol")
			ok.call("armoured drowned rise at the Grobla", pat.size() == 2 and pat[0]._out)
			for e in pat:
				e.take_hit(999, Vector2.RIGHT)
			await t.create_timer(0.7).timeout
			ok.call("patrol fought", State.flag("patrol_fought"))
			ok.call("they carry crested breastplates", State.world.loot[pat[0].name].has("napiersnik_z_herbem"))
			run.call("kamien", "patrol_done")
			ok.call("report goes to Halbor", avail.call("halbor", "patrol"))
			run.call("halbor", "patrol")
			ok.call("promoted: strażnik Grobli + sword", State.rank_name() == "strażnik Grobli" and State.count("miecz_grobli") == 1 and State.quest_state("patrol") == "done")
			# --- Wrakarze: Statek z kości
			State.new_game()
			State.run([["join", "wrakarze"]])
			State.set_flag("chapter", 2)
			world._apply_chapter()
			player.state = "move"
			ok.call("Jagna offers the bone boat", avail.call("jagna", "boat_offer"))
			run.call("jagna", "boat_offer")
			var whale: Node = box_of.call("c_wieloryb")
			whale.interact(player)
			await t.create_timer(3.0).timeout
			ok.call("ribs broken off the whale", State.count("zebro_wieloryba") == 3)
			ok.call("Bodo wants 120 amber", avail.call("bodo", "tar") and not State.check(Data.dialogue("bodo").nodes.tar.choices[0]["if"]))
			State.add_item("bursztyn", 120, true)
			run.call("bodo", "tar_buy")
			ok.call("tar bought", State.count("smola") == 1)
			var sail: Node = box_of.call("c_czapla_zagiel")
			ok.call("sail on the royal wreck", sail != null and sail.can_interact())
			sail.interact(player)
			await t.create_timer(2.5).timeout
			ok.call("sail cut", State.count("zagiel_czapli") == 1)
			ok.call("parts can be handed in", avail.call("jagna", "boat_parts"))
			run.call("jagna", "boat_parts")
			var boat: Node = t.get_nodes_in_group("flag_prop").filter(func(n) -> bool: return n.get_meta("flag") == "boat_built")[0]
			ok.call("no boat yet", not boat.visible and avail.call("jagna", "boat_wait"))
			State.time += 721.0
			await t.create_timer(0.7).timeout
			ok.call("Teo builds it overnight", State.flag("boat_built") and boat.visible)
			run.call("jagna", "boat_done")
			ok.call("promoted: prawo łupu + kordelas", State.rank_name() == "wrakarz z prawem łupu" and State.count("kordelas") == 1)
			# --- Lud Mgieł: Pieśń przypływu
			State.new_game()
			State.run([["join", "mgla"]])
			State.set_flag("chapter", 2)
			run.call("ivi", "song_offer")
			ok.call("Ivi gives a singing stone", State.count("spiewajacy_kamien") == 1 and State.quest_state("piesn_przyplywu") == "running")
			State.time = 1440.0 * 3 + 6.0 * 60.0
			player.global_position = world.spot("piesn_2")
			await t.create_timer(0.7).timeout
			ok.call("silent under the Grobla by day", not State.flag("piesn_2"))
			var verses := [["piesn_1", 1440.0 * 3 + 6.0 * 60.0], ["piesn_2", 1440.0 * 3 + 23.0 * 60.0], ["piesn_3", 1440.0 * 4 + 12.0 * 60.0]]
			for v in verses:
				State.time = v[1]
				player.global_position = world.spot(v[0])
				await t.create_timer(0.7).timeout
				ok.call("verse heard: " + v[0], State.flag(v[0]) and ui.dialogue.active)
				ui.dialogue._finish()
			ok.call("three verses in the journal", State.quests.piesn_przyplywu.entries.size() >= 5)
			run.call("ivi", "song_done")
			ok.call("Oskolm hears the song", avail.call("oskolm", "song"))
			run.call("oskolm", "song")
			ok.call("promoted: słuchający + amulet", State.rank_name() == "słuchający" and State.count("zab_oddechu") == 1)
			# --- Głębsza woda (any faction)
			ok.call("Ilma asks about the iron drowned", avail.call("ilma", "deep_offer"))
			run.call("ilma", "deep_offer")
			State.time = 1440.0 * 5 + 23.0 * 60.0
			await t.create_timer(0.7).timeout
			var iron := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "zbrojni")
			ok.call("armoured drowned out at night", iron.size() == 4 and iron[0]._out)
			State.time = 1440.0 * 6 + 12.0 * 60.0
			await t.create_timer(0.7).timeout
			ok.call("…and gone by day", not iron[0]._out)
			State.add_item("napiersnik_z_herbem", 1, true)
			run.call("ilma", "deep_plate")
			ok.call("Tobiasz can touch it", avail.call("tobiasz", "deep"))
			run.call("tobiasz", "deep")
			State.time = 1440.0 * 6 + 12.0 * 60.0
			player.global_position = world.spot("schody")
			await t.create_timer(0.7).timeout
			ok.call("stairs under water at high tide", not State.flag("deep_found"))
			State.time = 1440.0 * 6 + 18.0 * 60.0
			await t.create_timer(0.7).timeout
			ok.call("stairs found at low tide", State.flag("deep_found") and ui.dialogue.active)
			ui.dialogue._finish()
			run.call("ilma", "deep_done")
			ok.call("Głębsza woda done", State.quest_state("glebsza_woda") == "done")
			State.time = 1440.0 * 6 + 17.6 * 60.0
			player.global_position = world.spot("schody") + Vector2(-40, -70)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(1.0).timeout
		"whale", "bonebay", "ironnight":
			var world := t.get_first_node_in_group("world")
			State.set_flag("chapter", 2)
			match scenario:
				"whale":
					State.time = 1440.0 + 17.6 * 60.0
					player.global_position = world.spot("piesn_1") + Vector2(-11.5 * 32, -1.0 * 32)
				"bonebay":
					State.set_flag("boat_built")
					State.time = 1440.0 + 10.0 * 60.0
					player.global_position = Vector2(61.0 * 32, 32.6 * 32)
				"ironnight":
					State.time = 1440.0 + 23.5 * 60.0
					player.global_position = Vector2(49.0 * 32, 43.2 * 32)
			State.time_skipped.emit()
			world._apply_chapter()
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(2.0 if scenario != "ironnight" else 1.2).timeout
		"signtest":
			var ok := func(name: String, cond: bool) -> void: print("SIGNS %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			var ui := t.get_first_node_in_group("ui")
			var avail := func(dlg: String, node: String, goto: String) -> bool:
				for c in Data.dialogue(dlg).nodes[node].choices:
					if c.goto == goto and State.check(c.get("if", [])):
						return true
				return false
			var signs := t.get_nodes_in_group("interactables").filter(func(n) -> bool: return str(n.get("station_npc")).begins_with("znak_"))
			ok.call("four old Signs on the island", signs.size() == 4)
			signs[0].interact(player)
			ok.call("a Sign can be looked at in chapter I", ui.dialogue.active and not avail.call("znak", signs[0].entry, signs[0].entry + "_measure"))
			ui.dialogue._finish()
			State.run([["join", "mgla"]])
			State.set_flag("chapter", 2)
			State.start_quest("krolewski_wrak", "-")
			State.finish_quest("krolewski_wrak", "-", "done")
			await t.create_timer(0.7).timeout
			ok.call("no chapter III before the faction task", not State.flags.has("chapter3_at"))
			State.start_quest("piesn_przyplywu", "-")
			State.finish_quest("piesn_przyplywu", "-", "done")
			await t.create_timer(0.7).timeout
			State.time += 181.0
			await t.create_timer(0.7).timeout
			ok.call("chapter III: Mapa pływów", State.chapter() == 3 and State.quest_state("cztery_znaki") == "running")
			ok.call("no tools, no measuring", avail.call("znak", "znak_wieza", "no_tools"))
			State.add_item("przybory_kartografa", 1, true)
			State.time = 1440.0 * 2 + 12.0 * 60.0
			ok.call("water too high at noon", avail.call("znak", "znak_wieza", "too_high"))
			State.time = 1440.0 * 2 + 18.0 * 60.0
			var before := State.days_to_ebb()
			for sid in ["znak_wieza", "znak_zatoka", "znak_las", "znak_lachy"]:
				ok.call("measure at low tide: " + sid, avail.call("znak", sid, sid + "_measure"))
				State.run(Data.dialogue("znak").nodes[sid + "_measure"].do)
			await t.create_timer(0.7).timeout
			ok.call("all four in the journal", State.flag("znaki_all"))
			var tob := func(goto: String) -> bool:
				for c in Data.dialogue("tobiasz").nodes.start.choices:
					if c.goto == goto and State.check(c.get("if", [])):
						return true
				return false
			ok.call("Tobiasz wants his notes read first", tob.call("count_notes") and not tob.call("count"))
			State.start_quest("notatki", "-")
			State.finish_quest("notatki", "-", "done")
			ok.call("…then he counts", tob.call("count"))
			State.run(Data.dialogue("tobiasz").nodes.count.do)
			ok.call("the ebb comes 4 days earlier", State.days_to_ebb() == before - 4 and State.quest_state("cztery_znaki") == "done")
			State.time = 1440.0 * 2 + 10.0 * 60.0
			player.global_position = world.spot("tarn_b") + Vector2(9.6 * 32, 0.9 * 32)
			State.time_skipped.emit()
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(1.5).timeout
		"ch3test", "boatnight", "reefmap":
			var ok := func(name: String, cond: bool) -> void: print("CH3 %s: %s" % ["OK  " if cond else "FAIL", name])
			var world := t.get_first_node_in_group("world")
			var ui := t.get_first_node_in_group("ui")
			var avail := func(dlg: String, goto: String) -> bool:
				for c in Data.dialogue(dlg).nodes.start.choices:
					if c.goto == goto and State.check(c.get("if", [])):
						return true
				return false
			# plays a whole dialogue: lines are skipped, choices picked by their goto ("" npc = the one already open)
			var drive := func(npc: String, entry: String, picks: Array) -> void:
				if npc != "":
					ui.start_dialogue(npc, entry)
				var guard := 0
				while ui.dialogue.active and guard < 300:
					guard += 1
					if ui.dialogue._list.visible:
						var want: String = picks.pop_front() if not picks.is_empty() else ""
						var opts: Array = ui.dialogue._choices.map(func(c) -> String: return c.goto)
						if want == "" or not opts.has(want):
							ui.dialogue._finish()
						else:
							ui.dialogue._choose(opts.find(want))
					else:
						ui.dialogue._next_line()
			var at := func(day: int, hour: float, where: Vector2) -> void:
				State.time = 1440.0 * day + hour * 60.0
				State.time_skipped.emit()
				player.global_position = where
				player.state = "move"
				player.get_node("Camera2D").reset_smoothing()
			var fresh := func(camp: String) -> void:
				State.new_game()
				if camp != "":
					State.run([["join", camp]])
				State.set_flag("chapter", 3)
				world._apply_chapter()
				player.state = "move"
			if scenario == "boatnight":
				fresh.call("straznicy")
				State.start_quest("rozkaz_z_ladu", "-")
				at.call(2, 23.6, world.spot("patrol_2") + Vector2(0, -90))
				await t.create_timer(0.6).timeout
				player.global_position = world.spot("patrol_2") + Vector2(-10, 0)
				await t.create_timer(0.8).timeout
				ui.dialogue._finish()
				await t.create_timer(0.5).timeout
			elif scenario == "reefmap":
				fresh.call("wrakarze")
				State.start_quest("kradziez_map", "-")
				var rack0: Node = null
				for n in t.get_nodes_in_group("interactables"):
					if n.get("station_npc") == "mapa_raf":
						rack0 = n
				at.call(2, 7.0, rack0.global_position + Vector2(10, 40))
				player.facing = "up"
				await t.create_timer(1.5).timeout
			else:
				# --- "Komu powiedzieć?": the earlier ebb is worth something to everyone
				fresh.call("")
				State.start_quest("cztery_znaki", "-")
				State.start_quest("notatki", "-")
				State.finish_quest("notatki", "-", "done")
				for f in ["znak_wieza", "znak_zatoka", "znak_las", "znak_lachy"]:
					State.set_flag(f)
				drive.call("tobiasz", "count", [])
				ok.call("Tobiasz's count starts 'Komu powiedzieć?'", State.quest_state("wiesc") == "running" and State.quest_state("cztery_znaki") == "done")
				ok.call("all three leaders and Kostek can be told", avail.call("halbor", "ebb_tell") and avail.call("jagna", "ebb_tell") and avail.call("ilma", "ebb_tell") and avail.call("kostek", "ebb_tell"))
				drive.call("halbor", "ebb_tell", ["ebb_tobiasz"])
				ok.call("Halbor pays and now knows about Tobiasz", State.flag("halbor_knows_tobiasz") and State.count("bursztyn") >= 150)
				ok.call("first telling closes the quest", State.quest_state("wiesc") == "done")
				var amber := State.count("bursztyn")
				drive.call("kostek", "ebb_tell", [])
				ok.call("Kostek sells it to the whole island", State.flag("ebb_public") and State.count("bursztyn") == amber + 100 and not avail.call("kostek", "ebb_tell"))
				ok.call("Tobiasz hears it in the tavern", State.check(Data.dialogue("tobiasz").greet[0]["if"]))
				drive.call("ilma", "ebb_tell", [])
				ok.call("Ilma speaks of the heart under the island", State.flag("ebb_told_ilma") and State.quests.wiesc.entries.size() >= 4)

				# --- Strażnicy: Rozkaz z lądu (open, copy, reseal)
				fresh.call("straznicy")
				ok.call("no orders before the patrol", not avail.call("halbor", "order_offer"))
				State.start_quest("patrol", "-")
				State.finish_quest("patrol", "-", "done")
				State.run([["promote"]])
				ok.call("Halbor has orders", avail.call("halbor", "order_offer"))
				drive.call("halbor", "order_offer", [])
				ok.call("order quest running", State.quest_state("rozkaz_z_ladu") == "running")
				at.call(2, 12.0, world.spot("patrol_2"))
				await t.create_timer(0.7).timeout
				ok.call("no boat by day", not State.flag("rozkaz_boat") and not ui.dialogue.active)
				at.call(2, 23.5, world.spot("patrol_2"))
				await t.create_timer(0.7).timeout
				ok.call("boat at night, high water", State.flag("rozkaz_boat") and ui.dialogue.active)
				drive.call("", "", ["who"])
				ok.call("sealed box handed over", State.count("skrzynka_z_pieczecia") == 1)
				State.add_item("przybory_kartografa", 1, true)
				ok.call("the box asks what to do", State.use_item("skrzynka_z_pieczecia") == "talk:skrzynka:start")
				drive.call("skrzynka", "start", ["open", "copy"])
				ok.call("Wit reads the order", State.flag("rozkaz_read"))
				await t.create_timer(0.3).timeout
				ok.call("copying takes work", player.state == "busy")
				await t.create_timer(5.5).timeout
				ok.call("…then the dialogue goes on", ui.dialogue.active)
				drive.call("", "", [])
				ok.call("copy kept, box resealed", State.count("odpis_rozkazu") == 1 and State.count("skrzynka_z_pieczecia") == 1 and State.flag("rozkaz_resealed"))
				ok.call("Kamień can read it", avail.call("kamien", "order_show"))
				drive.call("kamien", "order_show", [])
				ok.call("Kamień remembers", State.flag("kamien_knows"))
				ok.call("Halbor takes the sealed box", avail.call("halbor", "order_box") and not avail.call("halbor", "order_broken"))
				drive.call("halbor", "order_box", ["order_truth"])
				ok.call("promoted: dziesiętnik Wieży + signet", State.rank_name() == "dziesiętnik Wieży" and State.count("sygnet_dziesietnika") == 1 and State.quest_state("rozkaz_z_ladu") == "done" and State.count("skrzynka_z_pieczecia") == 0)
				# broken seal: no promotion
				fresh.call("straznicy")
				State.run([["promote"]])
				State.start_quest("rozkaz_z_ladu", "-")
				State.add_item("skrzynka_z_pieczecia", 1, true)
				drive.call("skrzynka", "start", ["open", "back"])
				ok.call("no tools: the seal stays broken", State.count("skrzynka_zlamana") == 1 and State.count("skrzynka_z_pieczecia") == 0)
				drive.call("halbor", "order_broken", ["order_broken_truth"])
				ok.call("Halbor sees it: no promotion", State.quest_state("rozkaz_z_ladu") == "failed" and State.flag("halbor_distrust") and State.rank_name() == "strażnik Grobli")
				# the forged pigeon letter reached the mainland
				fresh.call("straznicy")
				State.set_flag("seweryn_thinks_dead")
				State.start_quest("rozkaz_z_ladu", "-")
				drive.call("lodz", "arrive", ["leave"])
				ok.call("the rower thanks for the drowned cartographer", State.quests.rozkaz_z_ladu.entries.back().contains("utonął"))
				drive.call("skrzynka", "start", ["open", "keep"])
				ok.call("kept the original: other text", State.count("rozkaz_seweryna_b") == 1 and State.flag("rozkaz_kept"))
				ok.call("Halbor gets told there was no boat", avail.call("halbor", "order_lost"))

				# --- Wrakarze: Kradzież map
				fresh.call("wrakarze")
				State.start_quest("statek_z_kosci", "-")
				State.finish_quest("statek_z_kosci", "-", "done")
				State.run([["promote"]])
				ok.call("Jagna wants the reef map", avail.call("jagna", "maps_offer"))
				drive.call("jagna", "maps_offer", [])
				drive.call("mila", "start", ["maps"])
				ok.call("Mila knows when the Circles sleep", State.quests.kradziez_map.entries.size() == 2)
				var rack: Node = null
				for n in t.get_nodes_in_group("interactables"):
					if n.get("station_npc") == "mapa_raf":
						rack = n
				ok.call("reef map on its rack", rack != null and rack.can_interact())
				at.call(2, 12.0, rack.global_position + Vector2(0, 24))
				await t.create_timer(0.5).timeout
				ok.call("by day the Circles watch", State.check([["watched", "mgla"]]))
				State.add_item("przybory_kartografa", 1, true)
				drive.call("mapa_raf", "start", ["copy"])
				ok.call("…so nothing happens", State.count("kopia_mapy_raf") == 0 and player.state != "busy")
				at.call(3, 3.0, rack.global_position + Vector2(0, 24))
				await t.create_timer(0.5).timeout
				ok.call("at three in the night nobody watches", not State.check([["watched", "mgla"]]))
				drive.call("mapa_raf", "start", ["copy"])
				await t.create_timer(8.6).timeout
				drive.call("", "", [])
				ok.call("map copied, skin still there", State.count("kopia_mapy_raf") == 1 and rack.visible and not State.flag("mapa_raf_gone"))
				drive.call("jagna", "maps_copy", [])
				ok.call("promoted: sternik Jagny + ring", State.rank_name() == "sternik Jagny" and State.count("pierscien_sternika") == 1 and State.flag("jagna_sells_map"))
				# taking the original
				fresh.call("wrakarze")
				State.start_quest("kradziez_map", "-")
				at.call(3, 3.0, rack.global_position + Vector2(0, 24))
				await t.create_timer(0.5).timeout
				drive.call("mapa_raf", "start", ["take"])
				ok.call("skin taken, rack empty", State.count("mapa_raf_skora") == 1 and not rack.visible and not rack.can_interact())
				ok.call("Oskolm knows someone was there", State.check(Data.dialogue("oskolm").greet[0]["if"]))
				# warning Oskolm instead
				fresh.call("wrakarze")
				State.start_quest("kradziez_map", "-")
				await t.process_frame
				ok.call("rack back for a new game", rack.visible)
				drive.call("oskolm", "maps_warn", [])
				ok.call("Oskolm hides the skin", not rack.visible and avail.call("jagna", "maps_gone"))
				drive.call("jagna", "maps_gone", [])
				ok.call("Jagna's task fails", State.quest_state("kradziez_map") == "failed")

				# --- Lud Mgieł: Głos Głębi
				fresh.call("mgla")
				State.start_quest("piesn_przyplywu", "-")
				State.finish_quest("piesn_przyplywu", "-", "done")
				State.run([["promote"]])
				ok.call("Oskolm asks to go down to the Deep", avail.call("oskolm", "voice_offer"))
				drive.call("oskolm", "voice_offer", [])
				at.call(2, 12.0, world.spot("schody"))
				await t.create_timer(0.7).timeout
				ok.call("silent at high water", not State.flag("glos_heard"))
				at.call(3, 6.0, world.spot("schody") + Vector2(0, -300))
				await t.create_timer(0.3).timeout
				player.global_position = world.spot("schody")
				await t.create_timer(0.7).timeout
				ok.call("no voice without the verse", not State.flag("glos_heard"))
				drive.call("ivi", "verse", [])
				ok.call("Ivi teaches the verse and gives a stone", State.flag("glos_verse") and State.count("spiewajacy_kamien") == 1)
				await t.create_timer(0.7).timeout
				ok.call("at dawn, lowest water: the Deep answers", State.flag("glos_heard") and ui.dialogue.active)
				drive.call("", "", ["who_wit"])
				ok.call("the voice knew Wit's master", State.flag("glos_master"))
				drive.call("oskolm", "voice_report", ["voice_all"])
				ok.call("promoted: niosący pieśń + scale ring", State.rank_name() == "niosący pieśń" and State.count("luska_glebi") == 1 and State.quest_state("glos_glebi") == "done")
				ok.call("Ilma can hear about the doors", avail.call("ilma", "glos"))
				drive.call("ilma", "glos", [])
				ok.call("Ilma and Oskolm want different things", State.flag("ilma_glos"))
				ok.call("no rank above three", (func() -> bool:
					State.run([["promote"]])
					return State.rank_name() == "niosący pieśń").call())
		"ch4test", "deep", "deepheart":
			var ok := func(name: String, cond: bool) -> void: print("CH4 %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui := t.get_first_node_in_group("ui")
			var avail := func(dlg: String, goto: String) -> bool:
				for c in Data.dialogue(dlg).nodes.start.choices:
					if c.goto == goto and State.check(c.get("if", [])):
						return true
				return false
			var drive := func(npc: String, entry: String, picks: Array) -> void:
				ui = t.get_first_node_in_group("ui")
				if npc != "":
					ui.start_dialogue(npc, entry)
				var guard := 0
				while ui.dialogue.active and guard < 400:
					guard += 1
					if ui.dialogue._list.visible:
						var want: String = picks.pop_front() if not picks.is_empty() else ""
						var opts: Array = ui.dialogue._choices.map(func(c) -> String: return c.goto)
						if want == "" or not opts.has(want):
							ui.dialogue._finish()
						else:
							ui.dialogue._choose(opts.find(want))
					else:
						ui.dialogue._next_line()
			var node_named := func(n: String) -> Node:
				for d in t.get_nodes_in_group("interactables"):
					if d.name == n:
						return d
				return null
			var enter := func(scene: String, spawn: String) -> void:
				go_to(scene, spawn)
				await t.create_timer(1.0).timeout
				player = t.get_first_node_in_group("player")
				player.state = "move"
			State.new_game()
			State.run([["join", "straznicy"]])
			State.set_flag("chapter", 4)
			State.start_quest("zejscie", "-")
			if scenario != "ch4test":
				State.add_item("miecz_grobli", 1, true)
				State.hero.str = 30
				State.equip("miecz_grobli")
				State.time = 1440.0 * 3 + 6.0 * 60.0
				await enter.call("glebia", "entrance")
				player = t.get_first_node_in_group("player")
				var lv: Node = t.get_first_node_in_group("world")
				if scenario == "deepheart":
					player.global_position = lv.spot("guardian") + Vector2(-60, 70)
					player.facing = "up"
					await t.create_timer(1.6).timeout
				else:
					player.global_position = lv.spot("budowniczy_post") + Vector2(50, 60)
					player.facing = "left"
					player.get_node("Camera2D").reset_smoothing()
					await t.create_timer(5.0).timeout
			else:
				# --- chapter IV begins after the chapter III faction task
				State.new_game()
				State.run([["join", "straznicy"]])
				State.set_flag("chapter", 3)
				var w: Node = t.get_first_node_in_group("world")
				for q in ["cztery_znaki", "rozkaz_z_ladu"]:
					State.start_quest(q, "-")
				State.finish_quest("cztery_znaki", "-", "done")
				await t.create_timer(0.7).timeout
				ok.call("not before the faction task", not State.flags.has("chapter4_at"))
				State.finish_quest("rozkaz_z_ladu", "-", "failed")
				await t.create_timer(0.7).timeout
				ok.call("a failed task counts too", State.flags.has("chapter4_at"))
				State.time += 181.0
				await t.create_timer(0.7).timeout
				ok.call("chapter IV", State.chapter() == 4)
				# --- Zejście
				var door: Node = node_named.call("door_glebia")
				ok.call("no door under the stairs before Ilma speaks", door != null and not door.can_interact())
				ok.call("Ilma sends Wit down", avail.call("ilma", "deep_go"))
				drive.call("ilma", "deep_go", [])
				ok.call("door shows once the quest runs", door.can_interact())
				State.time = 1440.0 * 3 + 12.0 * 60.0
				door.interact(player)
				await t.create_timer(0.5).timeout
				ok.call("high water: closed", State.scene == "world")
				State.time = 1440.0 * 3 + 6.0 * 60.0
				door.interact(player)
				await t.create_timer(1.0).timeout
				var lv: Node = t.get_first_node_in_group("world")
				player = t.get_first_node_in_group("player")
				player.state = "move"
				ok.call("down in the Deep", lv.scene_id == "glebia" and State.quest_state("zejscie") == "done")
				ok.call("dark blue light down here", lv.sky.color.b > lv.sky.color.r)
				var ghost: Node = null
				for n in t.get_nodes_in_group("npcs"):
					if n.npc_id == "budowniczy":
						ghost = n
				ok.call("the Builder's ghost stands in his hall", ghost != null and ghost.present and ghost.sprite.modulate.a < 0.9 and ghost.global_position.distance_to(lv.spot("budowniczy_post")) < 4.0)
				ghost.take_hit(50, Vector2.RIGHT)
				ok.call("iron goes through a ghost", ghost.hp == ghost.max_hp() and not ghost.hostile)
				drive.call("budowniczy", "", ["who", "grobla", "heart", "land", "master", "key"])
				ok.call("the truth about the Grobla and the Key", State.quest_state("ostatni_budowniczy") == "done" and State.flag("key_told") and State.flag("master_truth"))
				# --- Strażnik Serca: iron wakes him
				var g: Node = lv._guardian()
				ok.call("the guardian is a statue", g != null and g.visible and not g._out)
				State.add_item("miecz_grobli", 1, true)
				State.hero.str = 30
				ok.call("sword in hand", State.equip("miecz_grobli") == "")
				player.global_position = lv.spot("guardian") + Vector2(0, 150)
				await t.create_timer(0.6).timeout
				ok.call("quest starts on seeing him", State.quest_state("straznik_serca") == "running")
				player.global_position = lv.spot("guardian") + Vector2(-70, 20)
				await t.create_timer(0.7).timeout
				ok.call("iron near the Heart wakes him", State.flag("guardian_awake") and g._out)
				g.take_hit(9999, Vector2.UP)
				await t.create_timer(0.7).timeout
				ok.call("guardian broken, quest done", State.quest_state("straznik_serca") == "done" and State.world.loot[g.name].has("oko_straznika"))
				player.global_position = lv.spot("heart") + Vector2(0, 50)
				await t.create_timer(0.7).timeout
				ok.call("the Heart of Tides", State.flag("serce_seen") and t.get_first_node_in_group("ui").dialogue.active)
				drive.call("", "", [])
				# --- the way out: stairs need low tide, the passage leads to the Stone Circles
				State.time = 1440.0 * 3 + 12.0 * 60.0
				node_named.call("glebia_out").interact(player)
				await t.create_timer(0.5).timeout
				ok.call("stairs under water from below too", State.scene == "glebia")
				node_named.call("glebia_passage").interact(player)
				await t.create_timer(1.0).timeout
				lv = t.get_first_node_in_group("world")
				player = t.get_first_node_in_group("player")
				ok.call("out at the Stone Circles", lv.scene_id == "world" and player.global_position.distance_to(lv.spot("kregi_out")) < 2.0)
				ok.call("…and the passage stays open", node_named.call("door_kregi_glebia").can_interact())
				drive.call("ilma", "deep_back", [])
				ok.call("Ilma hears it all", State.flag("ilma_glebia_told"))
				# --- without iron the guardian lets Wit pass
				State.new_game()
				State.set_flag("chapter", 4)
				State.unequip("weapon")
				await enter.call("glebia", "passage")
				player = t.get_first_node_in_group("player")
				lv = t.get_first_node_in_group("world")
				g = lv._guardian()
				ok.call("fresh statue", g != null and not g._out and g.state != "dead")
				player.global_position = lv.spot("guardian") + Vector2(-70, 20)
				await t.create_timer(0.7).timeout
				ok.call("no iron: he speaks", State.flag("guardian_passed") and t.get_first_node_in_group("ui").dialogue.active and not State.flag("guardian_awake"))
				drive.call("", "", [])
				ok.call("…and lets Wit pass", State.quest_state("straznik_serca") == "done" and not g._out)
				player.global_position = lv.spot("heart") + Vector2(0, 50)
				await t.create_timer(0.7).timeout
				ok.call("the Heart is reachable", State.flag("serce_seen"))
				drive.call("", "", [])
				# --- Prawdziwe barwy: each leader has a deal with the crown
				var begin := func(camp: String) -> void:
					State.new_game()
					State.run([["join", camp]])
					State.set_flag("chapter", 4)
					State.said["budowniczy:land"] = true
					State.start_quest("ostatni_budowniczy", "-")
				var gone := func(id: String) -> bool: return State.check(Data.npcs[id].gone_if)
				begin.call("straznicy")
				drive.call("budowniczy", "key", [])
				ok.call("the Key's story starts 'Prawdziwe barwy'", State.quest_state("prawdziwe_barwy") == "running" and State.quests.prawdziwe_barwy.entries[0].contains("Halbor"))
				drive.call("halbor", "colors", ["colors_refuse"])
				ok.call("Kamień wants it in writing", avail.call("kamien", "mutiny_no") and not avail.call("kamien", "mutiny_letter"))
				State.add_item("pieczec_seweryna", 1, true)
				drive.call("kamien", "mutiny_letter", [])
				ok.call("Halbor deposed, Kamień commands", State.quest_state("prawdziwe_barwy") == "done" and gone.call("halbor") and State.flag("kamien_commander"))
				begin.call("straznicy")
				drive.call("budowniczy", "key", [])
				drive.call("halbor", "colors", ["colors_side"])
				ok.call("…or Wit sides with Halbor", State.count("list_zelazny") == 1 and State.flag("sided_leader") and not gone.call("halbor") and not avail.call("kamien", "mutiny"))
				begin.call("wrakarze")
				State.set_flag("boat_built")
				drive.call("budowniczy", "key", [])
				drive.call("jagna", "colors", ["colors_refuse"])
				ok.call("Teo needs a witness", avail.call("teo", "council_no") and not avail.call("teo", "council"))
				drive.call("mila", "fleet", [])
				drive.call("teo", "council", [])
				ok.call("Jagna gone with the bone boat, Teo leads", gone.call("jagna") and not State.flag("boat_built") and State.flag("teo_leader") and State.quest_state("prawdziwe_barwy") == "done")
				begin.call("mgla")
				drive.call("budowniczy", "key", [])
				drive.call("oskolm", "colors", ["colors_refuse"])
				ok.call("Ilma needs one of their own", avail.call("ilma", "circle_no"))
				drive.call("tarn", "strangers", [])
				drive.call("ilma", "circle", [])
				ok.call("Oskolm walks into the mist, Ilma leads", gone.call("oskolm") and State.flag("ilma_leader") and State.quest_state("prawdziwe_barwy") == "done")
				begin.call("mgla")
				drive.call("budowniczy", "key", [])
				drive.call("oskolm", "colors", ["colors_side"])
				ok.call("…or Wit sings for Oskolm", State.flag("sided_leader") and State.count("esencja_plywow") >= 3 and not gone.call("oskolm"))
		"ch5test", "fleet":
			var ok := func(name: String, cond: bool) -> void: print("CH5 %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui := t.get_first_node_in_group("ui")
			var avail := func(dlg: String, goto: String) -> bool:
				for c in Data.dialogue(dlg).nodes.start.choices:
					if c.goto == goto and State.check(c.get("if", [])):
						return true
				return false
			var drive := func(npc: String, entry: String, picks: Array) -> void:
				ui = t.get_first_node_in_group("ui")
				if npc != "":
					ui.start_dialogue(npc, entry)
				var guard := 0
				while ui.dialogue.active and guard < 400:
					guard += 1
					if ui.dialogue._list.visible:
						var want: String = picks.pop_front() if not picks.is_empty() else ""
						var opts: Array = ui.dialogue._choices.map(func(c) -> String: return c.goto)
						if want == "" or not opts.has(want):
							ui.dialogue._finish()
						else:
							ui.dialogue._choose(opts.find(want))
					else:
						ui.dialogue._next_line()
			var box := func(id: String) -> Node:
				for n in t.get_nodes_in_group("flag_prop"):
					if n.get("container_id") == id:
						return n
				return null
			var w: Node = t.get_first_node_in_group("world")
			State.new_game()
			State.run([["join", "straznicy"]])
			State.set_flag("chapter", 4)
			for q in ["ostatni_budowniczy", "prawdziwe_barwy"]:
				State.start_quest(q, "-")
				State.finish_quest(q, "-", "done")
			State.set_flag("kamien_commander")
			State.set_flag("halbor_gone")
			await t.create_timer(0.7).timeout
			State.time += 181.0
			await t.create_timer(0.7).timeout
			if scenario == "fleet":
				State.time = 1440.0 * 3 + 6.0 * 60.0
				player.global_position = Vector2(46.0 * 32, 49.6 * 32)
				player.facing = "down"
				player.get_node("Camera2D").reset_smoothing()
				await t.create_timer(4.5).timeout
			else:
				ok.call("chapter V: the fleet anchors", State.chapter() == 5 and State.flag("fleet_here") and State.quest_state("klucz_plywow") == "running" and State.quest_state("sojusz") == "running")
				var ships := t.get_nodes_in_group("flag_prop").filter(func(n) -> bool: return String(n.name).begins_with("royal_") and String(n.get_meta("flag")).begins_with("fleet_here"))
				ok.call("four ships beyond the reefs", ships.size() == 4 and ships.all(func(n) -> bool: return n.visible))
				# --- the three parts of the Key
				drive.call("kamien", "klin", [])
				ok.call("Kamień gives Halbor's paperweight", State.count("klin_grobli") == 1)
				State.add_item("bursztyn", 400, true)
				drive.call("jagna", "rose", ["rose_paid"])
				ok.call("Jagna sells the bone rose", State.count("roza_raf") == 1 and State.count("bursztyn") < 400)
				drive.call("oskolm", "stone", [])
				ok.call("Oskolm refuses the song stone", State.flag("stone_refused") and State.count("kamien_piesni") == 0)
				var hut: Node = box.call("c_ziemianka_oskolma")
				ok.call("his hut can be searched", hut != null and hut.can_interact())
				State.time = 1440.0 * 4 + 12.0 * 60.0
				State.time_skipped.emit()
				player.global_position = hut.global_position + Vector2(0, 20)
				player.state = "move"
				await t.create_timer(0.4).timeout
				hut.interact(player)
				ok.call("by day: caught", t.get_first_node_in_group("ui").dialogue.active and State.count("kamien_piesni") == 0)
				t.get_first_node_in_group("ui").dialogue._finish()
				State.time = 1440.0 * 5 + 3.0 * 60.0
				State.time_skipped.emit()
				player.state = "move"
				await t.create_timer(0.4).timeout
				hut.interact(player)
				await t.create_timer(0.3).timeout
				ok.call("at three in the night: the song stone", State.count("kamien_piesni") == 1)
				ok.call("the Builder can join them", avail.call("budowniczy", "assemble"))
				drive.call("budowniczy", "assemble", [])
				ok.call("Klucz Pływów", State.count("klucz_plywow") == 1 and State.count("klin_grobli") == 0 and State.quest_state("klucz_plywow") == "done")
				# --- Sojusz albo samotność
				drive.call("kamien", "ally", [])
				drive.call("jagna", "ally", [])
				ok.call("Jagna won't stand on the Grobla", State.flag("sojusz_jagna_no") and avail.call("teo", "council_no_s"))
				drive.call("mila", "fleet_s", [])
				drive.call("teo", "council_s", [])
				ok.call("the captains' council takes the Bay", State.flag("jagna_gone") and State.flag("teo_leader") and avail.call("teo", "ally"))
				drive.call("teo", "ally", [])
				drive.call("oskolm", "ally", [])
				drive.call("tarn", "strangers_s", [])
				drive.call("ilma", "circle_s", [])
				ok.call("the Circle follows Ilma", State.flag("oskolm_gone") and avail.call("ilma", "ally"))
				ok.call("Old Stone holds a song stone once Oskolm is gone", box.call("c_stary_kamien").visible)
				ok.call("not yet allied", State.quest_state("sojusz") == "running")
				drive.call("ilma", "ally", [])
				await t.create_timer(0.7).timeout
				ok.call("the whole island on the Grobla", State.flag("alliance") and State.quest_state("sojusz") == "done")
				# --- Halbor keeps the wedge: steal it from his desk at night
				State.new_game()
				State.run([["join", "wrakarze"]])
				State.set_flag("chapter", 5)
				State.set_flag("fleet_here")
				State.start_quest("klucz_plywow", "-")
				drive.call("halbor", "klin", [])
				ok.call("Halbor won't give it", State.flag("klin_refused") and State.count("klin_grobli") == 0)
				State.time = 1440.0 * 2 + 23.5 * 60.0
				go_to("wieza", "entrance")
				await t.create_timer(1.0).timeout
				player = t.get_first_node_in_group("player")
				var desk: Node = box.call("c_klin")
				ok.call("the wedge lies on his desk", desk != null and desk.can_interact())
				player.global_position = desk.global_position + Vector2(10, 18)
				player.state = "move"
				ok.call("Halbor asleep", t.get_nodes_in_group("npcs").filter(func(n) -> bool: return n.npc_id == "halbor")[0].act == "sleep")
				desk.interact(player)
				await t.create_timer(0.3).timeout
				ok.call("taken while Halbor sleeps", State.count("klin_grobli") == 1)
				# --- Ogień na flagowcu
				State.new_game()
				State.run([["join", "wrakarze"]])
				State.set_flag("chapter", 5)
				State.set_flag("fleet_here")
				State.set_flag("jagna_gone")
				State.set_flag("teo_leader")
				State.time = 1440.0 * 2 + 14.0 * 60.0
				go_to("world", "lodka_brzeg")
				await t.create_timer(1.0).timeout
				player = t.get_first_node_in_group("player")
				ok.call("Teo plans the fire", avail.call("teo", "fire_offer"))
				drive.call("teo", "fire_offer", [])
				var boat: Node = t.get_nodes_in_group("interactables").filter(func(n) -> bool: return n.get("station_npc") == "lodka")[0]
				await t.process_frame
				ok.call("a muffled boat at the Grobla", State.quest_state("ogien_na_flagowcu") == "running" and boat.visible and boat.can_interact())
				drive.call("lodka", "start", ["day"])
				await t.create_timer(0.5).timeout
				ok.call("not by day", State.scene == "world")
				State.time = 1440.0 * 2 + 23.0 * 60.0
				drive.call("lodka", "start", ["go"])
				await t.create_timer(1.2).timeout
				var deck: Node = t.get_first_node_in_group("world")
				player = t.get_first_node_in_group("player")
				ok.call("aboard the flagship", deck.scene_id == "flagowiec")
				ok.call("four marines and a crossbowman on watch", t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "flagowiec").size() == 5)
				var chest: Node = null
				for n in t.get_nodes_in_group("flag_prop"):
					if n.get("container_id") == "c_kajuta_jagna":
						chest = n
				ok.call("the chancellor's chest (with Jagna's rose)", chest != null and chest.can_interact())
				player.state = "move"
				chest.interact(player)
				await t.create_timer(0.3).timeout
				ok.call("the order and the rose", State.count("rozkaz_mistrz") == 1 and State.count("roza_raf") == 1)
				State.run(Data.item("rozkaz_mistrz").read.do)
				ok.call("proof: Wit was framed", State.quest_state("kto_mnie_wrobil") == "done" and State.flag("proof_master"))
				drive.call("prochownia", "start", ["light"])
				ok.call("the fuse burns", State.flags.has("fuse_at"))
				player.state = "move"
				t.get_nodes_in_group("interactables").filter(func(n) -> bool: return n.name == "flagowiec_out")[0].interact(player)
				await t.create_timer(1.0).timeout
				player = t.get_first_node_in_group("player")
				ok.call("back in the boat, on the shore", State.scene == "world" and not State.flag("flagship_burned"))
				State.time += 41.0
				await t.create_timer(0.7).timeout
				var burnt: Array = t.get_nodes_in_group("flag_prop").filter(func(n) -> bool: return String(n.name).begins_with("royal_flagship"))
				ok.call("the flagship burns", State.flag("flagship_burned") and burnt.size() == 2 and burnt.filter(func(n) -> bool: return n.visible).size() == 1 \
						and String(burnt.filter(func(n) -> bool: return n.visible)[0].name).begins_with("royal_flagship_burnt"))
				drive.call("teo", "fire_done", [])
				ok.call("Ogień na flagowcu done", State.quest_state("ogien_na_flagowcu") == "done")
				# still on deck when the powder goes up
				State.new_game()
				State.run([["join", "mgla"]])
				State.set_flag("chapter", 5)
				State.set_flag("fleet_here")
				State.start_quest("ogien_na_flagowcu", "-")
				go_to("flagowiec", "entrance")
				await t.create_timer(1.0).timeout
				drive.call("prochownia", "start", ["light"])
				State.time += 41.0
				await t.create_timer(1.5).timeout
				ok.call("blown overboard, washed ashore", State.scene == "world" and State.flag("boom_aboard") and State.flag("flagship_burned") and State.h("hp") < State.h("hp_max"))
		"deck":
			State.set_flag("chapter", 5)
			State.set_flag("jagna_gone")
			State.time = 1440.0 * 2 + 23.0 * 60.0
			go_to("flagowiec", "entrance")
			await t.create_timer(1.0).timeout
			player = t.get_first_node_in_group("player")
			player.global_position = Vector2(19.0 * 32, 10.6 * 32)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(1.0).timeout
		"ch6test", "waves", "endscreen":
			var ok := func(name: String, cond: bool) -> void: print("CH6 %s: %s" % ["OK  " if cond else "FAIL", name])
			var w: Node = t.get_first_node_in_group("world")
			var fala := func() -> Array: return t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "fala")
			State.new_game()
			State.run([["join", "straznicy"]])
			State.hero.str = 40
			State.set_flag("chapter", 5)
			State.set_flag("fleet_here")
			State.start_quest("klucz_plywow", "-")
			State.finish_quest("klucz_plywow", "-", "done")
			State.add_item("klucz_plywow", 1, true)
			State.set_flag("kamien_commander")
			State.set_flag("halbor_gone")
			State.set_flag("proof_master")
			player.global_position = w.spot("lodka_brzeg") + Vector2(0, -400)
			await t.create_timer(0.7).timeout
			State.time += 121.0
			await t.create_timer(0.7).timeout
			if scenario == "ch6test":
				ok.call("chapter VI: the Great Ebb", State.chapter() == 6 and State.flag("great_ebb") and State.tide_level() == 0.0 and State.days_to_ebb() == 0)
				ok.call("'Trzy dni' begins", State.quest_state("trzy_dni") == "running")
				ok.call("no wave while Wit is away", fala.call().is_empty())
				player.global_position = w.spot("patrol_2") + Vector2(0, 20)
				await t.create_timer(0.7).timeout
				ok.call("first wave: 4 drowned + 2 marines", fala.call().size() == 6)
				for e in fala.call():
					e.take_hit(9999, Vector2.UP)
				await t.create_timer(1.2).timeout
				ok.call("day two at dawn", int(State.flags.get("ebb_wave", 0)) == 1 and absf(State.hour_f() - 6.0) < 0.2)
				# allied and with the flagship burnt the next wave is thinner and the allies shoot
				for e in fala.call():
					e.queue_free()
				await t.process_frame
				w._wave_on = false
				State.set_flag("alliance")
				State.set_flag("flagship_burned")
				await t.create_timer(0.7).timeout
				ok.call("second wave thinner (alliance, burnt flagship)", fala.call().size() == 6)
				var hurt := func() -> bool: return fala.call().any(func(e) -> bool: return e.hp < e.max_hp())
				var waited := 0.0
				while not hurt.call() and waited < 6.0:
					await t.create_timer(0.5).timeout
					waited += 0.5
				ok.call("allies strike (bolts, harpoons, mist)", hurt.call())
				for e in fala.call():
					e.take_hit(9999, Vector2.UP)
				await t.create_timer(1.2).timeout
				ok.call("third wave has a commander", fala.call().any(func(e) -> bool: return e.enemy_type == "dowodca_korony"))
				for e in fala.call():
					e.take_hit(9999, Vector2.UP)
				await t.create_timer(1.2).timeout
				ok.call("the Grobla held", State.flag("grobla_held") and State.quest_state("trzy_dni") == "done" and State.quest_state("serce_w_rekach") == "running")
				# the Heart
				State.set_flag("guardian_passed")
				State.set_flag("serce_seen")
				go_to("glebia", "entrance")
				await t.create_timer(1.0).timeout
				var lv: Node = t.get_first_node_in_group("world")
				player = t.get_first_node_in_group("player")
				State.set_flag("tobiasz_done")                # (the man at the Heart: see twisttest)
				player.global_position = lv.spot("heart") + Vector2(0, 50)
				await t.create_timer(0.7).timeout
				var ui: Node = t.get_first_node_in_group("ui")
				ok.call("the Heart asks", ui.dialogue.active)
				var guard := 0
				while ui.dialogue.active and guard < 50:
					guard += 1
					if ui.dialogue._list.visible:
						var opts: Array = ui.dialogue._choices.map(func(c) -> String: return c.goto)
						ui.dialogue._choose(opts.find("close"))
					else:
						ui.dialogue._next_line()
				ok.call("ending: closed Heart", State.flags.get("ending", "") == "zamknac" and ui.current == "ending" and State.quest_state("serce_w_rekach") == "done")
				var ev: Node = ui.windows.ending
				ok.call("five pages of epilogue", ev._pages.size() == 5 and ev._title.text == "Zamknięte Serce")
				var EndingView := load("res://scripts/ui/ending_view.gd")
				var all_ok := true
				for e in ["zamknac", "oddac", "odwrocic"]:
					for alliance in [true, false]:
						State.set_flag("alliance", alliance)
						var pg: Array = EndingView.pages(e)
						all_ok = all_ok and pg.size() == 5 and pg.all(func(x) -> bool: return String(x[1]).length() > 20)
				ok.call("all three endings, with and without the alliance", all_ok)
				ok.call("people remembered (Kamień, the proof)", String(EndingView.pages("oddac")[2][1]).contains("Kamień") and String(EndingView.pages("oddac")[3][1]).contains("odpisem"))
			elif scenario == "waves":
				State.set_flag("alliance")
				State.time = 1440.0 * 3 + 7.0 * 60.0
				player.global_position = w.spot("patrol_2") + Vector2(0, 30)
				player.facing = "down"
				player.get_node("Camera2D").reset_smoothing()
				await t.create_timer(4.0).timeout
			else:
				var ui: Node = t.get_first_node_in_group("ui")
				State.set_flag("alliance")
				State.set_flag("ilma_leader")
				State.set_flag("ending", "odwrocic")
				ui.open_window("ending", "odwrocic")
				await t.create_timer(0.3).timeout
		"introtest", "intro":
			# a new game opens with a few pages of story; E pages on, Esc skips, then chapter I starts
			var ok := func(name: String, cond: bool) -> void: print("INTRO %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui: Node = t.get_first_node_in_group("ui")
			State.flags.erase("intro_shown")
			State.quests.erase("lad")
			ui.open_window("intro")
			await t.create_timer(0.2).timeout
			var v: Control = ui.windows.intro
			if scenario == "intro":
				await t.create_timer(0.8).timeout
			else:
				ok.call("story first, game paused", v.visible and t.paused and v._title.text == "Królewski kartograf")
				await _key(KEY_E)
				await t.create_timer(0.1).timeout
				ok.call("E: next page", v._page == 1)
				for i in 3:
					await _key(KEY_E)
					await t.create_timer(0.1).timeout
				ok.call("after the last page: on the island, chapter I begins", not v.visible and not t.paused
						and State.flag("intro_shown") and State.quest_state("lad") == "running")
				State.flags.erase("intro_shown")
				ui.open_window("intro")
				await t.create_timer(0.1).timeout
				await _key(KEY_ESCAPE)
				await t.create_timer(0.1).timeout
				ok.call("Esc skips the whole story", not v.visible and State.flag("intro_shown"))
		"fullmap":
			# the whole island in one picture: daylight, low tide, region names (saved next to the capture as *_full.png)
			var world: Node = t.get_first_node_in_group("world")
			State.time = State.day() * 1440.0 - 1440.0 + 17.0 * 60.0
			await t.create_timer(1.0).timeout
			world.set_process(false)
			world.sky.visible = false
			var mist: Node = world.get_node_or_null("Mist")
			if mist:
				mist.visible = false
			for l in world.find_children("*", "PointLight2D", true, false):
				l.enabled = false
			var names := Node2D.new()
			names.z_index = 200
			world.add_child(names)
			for r in world._regions:
				var lb := Label.new()
				lb.text = r.name
				lb.add_theme_font_override("font", UIKit.TITLE_FONT)
				lb.add_theme_font_size_override("font_size", 44)
				lb.add_theme_color_override("font_color", Color("f6e7bd"))
				lb.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.08))
				lb.add_theme_constant_override("outline_size", 12)
				names.add_child(lb)
				lb.reset_size()
				var at := Rect2(r.rect[0], r.rect[1], r.rect[2], r.rect[3]).get_center() - lb.size / 2.0
				at.x = clampf(at.x, 16.0, world.map_size.x * 32.0 - lb.size.x - 16.0)
				at = at.clamp(Vector2(16, 16), Vector2(world.map_size) * 32.0 - lb.size - Vector2(16, 16))
				for tries in 8:                       # regions inside regions: slide the name down until it is free
					if names.get_children().any(func(o) -> bool: return o != lb and o.get_rect().grow(6).intersects(Rect2(at, lb.size))):
						at.y += 52.0
				lb.position = at
			var sv := SubViewport.new()
			sv.size = world.map_size * 32
			sv.world_2d = t.root.world_2d
			sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
			var cam := Camera2D.new()
			cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
			sv.add_child(cam)
			t.root.add_child(sv)
			cam.make_current()
			for i in 6:
				await t.process_frame
			var img := sv.get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("res://tools/build/test_fullmap_full.png"))
			print("FULLMAP saved %d x %d" % [img.get_width(), img.get_height()])
		"hudtest":
			# where news shows: items as pictures (left), journal under the clock (right), experience over the enemy
			var ok := func(name: String, cond: bool) -> void: print("HUD %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui: Node = t.get_first_node_in_group("ui")
			player.global_position = Vector2(26.0 * 32, 44.0 * 32)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(0.4).timeout
			for c in ui._notes.get_children() + ui._journal.get_children():
				c.free()
			State.add_item("suszona_ryba", 2)
			State.add_item("napar_z_mchu", 1)
			State.add_item("bursztyn", 15)
			await t.process_frame
			ok.call("three things at once: one card of pictures", ui._notes.get_child_count() == 1 and ui._notes.get_child(0).get_child(0).get_child_count() == 3)
			ok.call("no item names in words", ui._notes.get_child(0).find_children("*", "Label", true, false).all(func(l) -> bool: return l.text.begins_with("×")))
			State.run([["take", "suszona_ryba", 1]])
			await t.process_frame
			ok.call("handing over: its own card, marked minus", ui._notes.get_child_count() == 2 and ui._notes.get_child(1).find_children("*", "Label", true, false)[0].text == "−1")
			State.start_quest("pierwsza_mapa", "Test.")
			await t.process_frame
			ok.call("new quest: right corner, under the clock", ui._journal.get_child_count() == 1 and ui._notes.get_child_count() == 2
					and ui._journal.get_child(0).find_children("*", "Label", true, false)[0].text == "Nowe zadanie")
			var foe := Vector2(30.0 * 32, 44.0 * 32)
			State.give_xp(50, foe)
			await t.process_frame
			var floats := player.get_parent().get_children().filter(func(n) -> bool:
				return n is Node2D and n.get_child_count() > 0 and n.get_child(0) is Label and n.get_child(0).text == "+50 PD")
			ok.call("experience floats over the enemy", floats.size() == 1 and floats[0].position.distance_to(foe + Vector2(0, -62)) < 8.0)
			ok.call("and is not a corner card", ui._notes.get_child_count() == 2 and ui._journal.get_child_count() == 1)
			State.give_xp(100)
			await t.create_timer(0.3).timeout
		"reachtest":
			# every pickup, chest and station: somewhere within arm's reach there is room for Wit to stand
			var ok := func(name: String, cond: bool) -> void: print("REACH %s: %s" % ["OK  " if cond else "FAIL", name])
			await t.create_timer(0.5).timeout
			var space := player.get_world_2d().direct_space_state
			var col: CollisionShape2D = player.get_node("Collision")
			var q := PhysicsShapeQueryParameters2D.new()
			q.shape = col.shape
			q.collision_mask = player.collision_mask
			q.exclude = [player.get_rid()]
			var stuck: Array = []
			var n := 0
			for p in t.get_nodes_in_group("interactables"):
				if p.is_in_group("npcs") or not p.can_interact() or not p.is_visible_in_tree():
					continue
				n += 1
				var free := false
				for r in [6.0, 12.0, 18.0, 24.0]:
					for k in 16:
						var at: Vector2 = p.global_position + Vector2.from_angle(TAU * k / 16.0) * r
						q.transform = Transform2D(col.rotation, at + col.position)
						if space.intersect_shape(q, 1).is_empty():
							free = true
							break
					if free:
						break
				if not free:
					stuck.append("%s at %s" % [p.name, (p.global_position / 32.0).snapped(Vector2(0.1, 0.1))])
			ok.call("everything to pick up or open outdoors is within reach (%d checked) %s" % [n, ", ".join(stuck)], stuck.is_empty() and n > 20)
			# and on foot: from where Wit stands at the start (or from the door) every place of a quest can be walked to
			var late := ["boat_built", "golebie_lucek", "fleet_here", "oskolm_gone", "ogien_boat", "glebia_passage"]
			for level in ["world", "world late", "karczma", "wieza", "glebia", "flagowiec"]:
				State.new_game()
				State.set_flag("intro_shown")
				if level != "world":
					State.set_flag("chapter", 5)
					State.start_quest("zejscie", "-")
					for f in late:
						State.set_flag(f)
				if level.begins_with("world"):
					go_to("world", "")
				else:
					go_to(level, "entrance")
				await t.create_timer(0.8).timeout
				player = t.get_first_node_in_group("player")
				var lv: Node = t.get_first_node_in_group("world")
				if level == "world late":
					lv._apply_chapter()
				await t.physics_frame
				space = player.get_world_2d().direct_space_state
				col = player.get_node("Collision")
				q.shape = col.shape
				q.exclude = [player.get_rid()]
				for who in t.get_nodes_in_group("npcs") + t.get_nodes_in_group("enemies"):
					q.exclude += [who.get_rid()]                          # people and beasts get out of the way
				var step := 8
				var origin := Vector2i(player.global_position)
				var seen := {Vector2i.ZERO: true}
				var todo: Array[Vector2i] = [Vector2i.ZERO]
				while not todo.is_empty():
					var c: Vector2i = todo.pop_back()
					for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						var c2: Vector2i = c + d
						var pos: Vector2i = origin + c2 * step
						if seen.has(c2) or not Rect2i(Vector2i.ZERO, lv.map_size * 32).has_point(pos):
							continue
						q.transform = Transform2D(col.rotation, Vector2(pos) + col.position)
						if space.intersect_shape(q, 1).is_empty():
							seen[c2] = true
							todo.append(c2)
				var near := func(at: Vector2, r: float) -> bool:
					var m := Vector2i(((at - Vector2(origin)) / step).round())
					var k := ceili(r / step)
					for dy in range(-k, k + 1):
						for dx in range(-k, k + 1):
							if seen.has(m + Vector2i(dx, dy)) and (Vector2(origin + (m + Vector2i(dx, dy)) * step)).distance_to(at) <= r:
								return true
					return false
				var lost: PackedStringArray = []
				for s in lv._spots:
					if not String(s).begins_with("defense") and not near.call(lv.spot(s), 24.0):
						lost.append(s)
				for p in t.get_nodes_in_group("interactables"):
					if not p.is_in_group("npcs") and p.can_interact() and p.is_visible_in_tree() and not near.call(p.global_position, player.INTERACT_RANGE - 4.0):
						lost.append(p.name)
				ok.call("%s: all on foot (%d steps, %d places) %s" % [level, seen.size(), lv._spots.size(), ", ".join(lost)], lost.is_empty() and seen.size() > 200)
		"readme":
			# pictures for README.md (tools/build/test_readme_*.png): no banners, hints or news over the game
			var ui: Node = t.get_first_node_in_group("ui")
			var shot := func(name: String) -> void:
				for c in ui._notes.get_children() + ui._journal.get_children():
					c.free()
				for l in [ui._banner, ui._banner_sub, ui._region, ui._hint]:
					l.visible = false
				ui._prompt.text = ""
				if name != "walka":
					ui._target_box.visible = false
				ui.set_process(false)
				await t.process_frame
				await t.process_frame
				await t.process_frame
				get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%s.png" % name))
				ui.set_process(true)
				print("README shot %s" % name)
			var place := func(hour: float, at: Vector2) -> void:
				State.time = 1440.0 + hour * 60.0
				State.time_skipped.emit()
				player = t.get_first_node_in_group("player")
				player.global_position = at
				player.get_node("Camera2D").reset_smoothing()
			var world: Node = t.get_first_node_in_group("world")
			for e in t.get_nodes_in_group("enemies"):
				if e.global_position.y < 40 * 32:
					e.queue_free()                       # nobody comes running into the village pictures
			place.call(20.6, world.spot("campfire") + Vector2(-20, 44))
			await t.create_timer(2.5).timeout
			await shot.call("przystan")
			place.call(10.5, world.spot("bay_fire") + Vector2(-40, 26))
			await t.create_timer(2.0).timeout
			await shot.call("zatoka")
			place.call(9.5, world.spot("mgla_fire_f") + Vector2(0, 40))
			await t.create_timer(2.0).timeout
			await shot.call("kregi")
			# a fight on Łachy: the drowned close in and swing
			place.call(9.0, Vector2(18.2, 46.6) * 32)
			player.weapon_out = true
			var foes := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.global_position.distance_to(player.global_position) < 200.0)
			foes.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
			if foes.size() > 0:
				player.global_position = foes[0].global_position + Vector2(-34, 6)
				player.facing = "right"
				player.get_node("Camera2D").reset_smoothing()
			if foes.size() > 1:
				foes[1].global_position = player.global_position + Vector2(-30, -26)
			await t.create_timer(0.7).timeout
			await _tap("attack")
			await t.create_timer(0.32).timeout
			await _tap("attack")
			await t.create_timer(0.25).timeout
			await shot.call("walka")
			player.weapon_out = false
			for n in t.get_nodes_in_group("npcs"):
				n.calm_down()
			State.hero.hp = State.h("hp_max")
			# windows, in the village by day
			place.call(11.0, world.spot("campfire") + Vector2(-20, 44))
			State.add_item("napar_z_mchu", 2, true)
			State.add_item("topor_wrakarza", 1, true)
			State.add_item("kurtka_wrakarza", 1, true)
			State.add_item("list_seweryna", 1, true)
			State.start_quest("topielce", "Wiedząca Ilma prosi, żebym pozbył się sześciu topielców krążących wokół Przystani.")
			State.equip("kurtka_wrakarza")
			await t.create_timer(1.0).timeout
			State.hero.hp = State.h("hp_max")
			for k in [["ekwipunek", KEY_I], ["postac", KEY_C], ["dziennik", KEY_L]]:
				await _key(k[1])
				await t.create_timer(0.5).timeout
				await shot.call(k[0])
				await _key(KEY_ESCAPE)
				await t.create_timer(0.4).timeout
			State.set_flag("met_kostek")
			State.start_quest("kosci", "Kostek chce pięciu kości topielca.")
			State.add_item("kosc_topielca", 5, true)
			ui.start_dialogue("kostek")
			await t.create_timer(0.6).timeout
			await shot.call("dialog")
			ui.dialogue._finish()
			ui.open_window("trade", "kostek")
			await t.create_timer(0.5).timeout
			await shot.call("handel")
		"sleeptest", "sleep":
			# people sleep in their beds and on their bedrolls, not beside them – and get up again. "sleep": pictures of them all
			var ok := func(name: String, cond: bool) -> void: print("BED %s: %s" % ["OK  " if cond else "FAIL", name])
			var who := func(id: String) -> Node2D:
				for n in t.get_nodes_in_group("npcs"):
					if n.npc_id == id:
						return n
				return null
			State.time = 1440.0 + 12.0 * 60.0
			for id in Data.npcs:
				for e in Data.npcs[id].get("schedule", []):
					if e.get("act", "") != "sleep":
						continue
					var scene: String = e.get("scene", Data.npcs[id].get("home", "world"))
					if State.scene != scene:
						go_to(scene, "entrance")
						await t.create_timer(0.8).timeout
					for n in t.get_nodes_in_group("enemies"):
						n.queue_free()
					player = t.get_first_node_in_group("player")
					State.time = floorf(State.time / 1440.0) * 1440.0 + (fposmod(float(e.from) + 0.6, 24.0)) * 60.0
					State.time_skipped.emit()
					await t.create_timer(0.1).timeout
					var n: Node2D = who.call(id)
					var world: Node = t.get_first_node_in_group("world")
					if id == "lucek":
						ok.call("lucek: on the floor, drunk", n.act == "sleep" and not n.lying and n.sprite.visible)
						continue
					var bed: Variant = world.bed(e.spot)
					ok.call("%s lies in bed" % id, n.act == "sleep" and n.lying and bed != null and n.global_position.distance_to(bed) < 2.0 and not n.sprite.visible)
					player.global_position = n.global_position + Vector2(44, 12)
					if scenario == "sleep":
						player.get_node("Camera2D").reset_smoothing()
						await t.create_timer(0.5).timeout
						get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%s.png" % id))
						continue
					# Wit can come up and wake them
					var near := false
					for side in [Vector2(0, 26), Vector2(26, 0), Vector2(-26, 0), Vector2(0, -28)]:
						player.global_position = n.global_position + side
						await t.physics_frame
						await t.physics_frame
						if not player.test_move(player.global_transform, Vector2(0.1, 0)) and player.nearest_interactable() == n:
							near = true
					ok.call("…Wit can wake %s" % id, near and n.prompt().begins_with("Obudź"))
					player.global_position = world.spot("campfire") if scene == "world" else world.spot("entrance")
					# getting up: walks off from beside the bed, does not get caught in it
					State.time = floorf(State.time / 1440.0) * 1440.0 + (float(e.to) - 0.02 + (24.0 if float(e.to) < fposmod(float(e.from) + 0.6, 24.0) else 0.0)) * 60.0
					State.advance_time(3.0)
					await t.create_timer(0.1).timeout
					ok.call("…%s is up" % id, not n.lying and (not n.present or n.sprite.visible))
					var from: Vector2 = n.global_position
					if n.present and n.act == "walk":
						await t.create_timer(1.5).timeout
						ok.call("…and walks off", n.global_position.distance_to(from) > 12.0 or n.act != "walk")
			if scenario == "sleeptest":
				# going to bed on foot
				State.time = 1440.0 * 5.0 + 0.97 * 60.0
				go_to("karczma", "entrance")
				await t.create_timer(0.8).timeout
				var hela: Node2D = who.call("hela")
				ok.call("Hela still up before 1:00", hela.act != "sleep")
				State.advance_time(5.0)
				for i in 120:
					await t.create_timer(0.1).timeout
					if hela.act == "sleep":
						break
				ok.call("Hela goes to bed on foot", hela.lying and hela.global_position.distance_to(t.get_first_node_in_group("world").bed("hela_bed")) < 2.0)
				hela.take_hit(1, Vector2.RIGHT)
				ok.call("hit in her sleep: out of bed and angry", hela.hostile and not hela.lying and hela.sprite.visible)
				hela.calm_down()
				var tob: Node2D = who.call("tobiasz")
				ok.call("Tobiasz on his mattress", tob.lying)
				tob.take_hit(999, Vector2.RIGHT)
				ok.call("knocked out beside it", tob.act == "knocked" and not tob.lying and tob.sprite.visible)
				State.sleep_until(7)
				await t.create_timer(0.3).timeout
				ok.call("in the morning Hela is up", not who.call("hela").lying)
		"stucktest":
			# nobody can shut Wit in: beside every seat at every fire, with people sitting there, he gets away
			var ok := func(name: String, cond: bool) -> void: print("REACH %s: %s" % ["OK  " if cond else "FAIL", name])
			for n in t.get_nodes_in_group("enemies"):
				n.queue_free()
			for hour in [20.5, 23.5]:
				State.time = 1440.0 + hour * 60.0
				State.time_skipped.emit()
				await t.create_timer(0.4).timeout
				for n in t.get_nodes_in_group("npcs"):
					if not n.present or n.act != "sit":
						continue
					for side in [Vector2(16, 0), Vector2(-16, 0), Vector2(0, 11), Vector2(0, -11)]:
						var best := 0.0
						for dir in ["move_up", "move_down", "move_left", "move_right"]:
							if best > 30.0:
								break
							player.global_position = n.global_position + side
							player.state = "move"
							await t.physics_frame
							var from: Vector2 = player.global_position
							Input.action_press(dir)
							await t.create_timer(1.1).timeout
							Input.action_release(dir)
							best = maxf(best, player.global_position.distance_to(from))
						ok.call("%s, %s: away from %s" % [hour, n.npc_id, side], best > 30.0)
			State.time = 1440.0 + 20.5 * 60.0
			State.time_skipped.emit()
			await t.create_timer(0.4).timeout
			player.global_position = Vector2(278.019, 1366.0)           # between Halbor and the fire: once a trap
			await t.physics_frame
			Input.action_press("move_up")
			await t.create_timer(1.6).timeout
			Input.action_release("move_up")
			ok.call("out of the trap at the Tower's fire", player.global_position.distance_to(Vector2(278.019, 1366.0)) > 30.0)
		"piertest", "pier":
			# the pier in Zatoka Wraków: Wit walks to its end, does not fall off, and hears the third verse there
			var ok := func(name: String, cond: bool) -> void: print("REACH %s: %s" % ["OK  " if cond else "FAIL", name])
			var world: Node = t.get_first_node_in_group("world")
			var walk := func(action: String, secs: float) -> void:
				Input.action_press(action)
				await t.create_timer(secs).timeout
				Input.action_release(action)
				await t.physics_frame
			for n in t.get_nodes_in_group("npcs"):
				n.remove_from_group("interactables")
			State.time = 1440.0 + 12.0 * 60.0
			State.time_skipped.emit()
			player.global_position = Vector2(1960, 1034)
			player.get_node("Camera2D").reset_smoothing()
			await t.physics_frame
			if scenario == "pier":
				await walk.call("move_right", 1.6)
				await t.create_timer(0.6).timeout
			else:
				await walk.call("move_right", 4.0)
				ok.call("to the end of the pier (x = %d)" % player.global_position.x, player.global_position.x > 2190.0)
				ok.call("…and no further", player.global_position.x < 2206.0)
				for x in [2016.0, 2060.0, 2120.0, 2190.0]:
					for dir in ["move_up", "move_down"]:
						player.global_position = Vector2(x, 1034)
						await walk.call(dir, 0.7)
						ok.call("the edge holds: %d, %s (y = %d)" % [x, dir, player.global_position.y], absf(player.global_position.y - 1032.0) < 14.0)
				player.global_position = Vector2(2140, 1032)
				await walk.call("move_left", 4.0)
				ok.call("back on land", player.global_position.x < 1990.0)
				for y in [1014.0, 1024.0, 1036.0, 1050.0]:                 # nobody aims at planks to the pixel
					player.global_position = Vector2(1980, y)
					await walk.call("move_right", 1.2)
					ok.call("onto it from the sand at y = %d (x = %d, y = %d)" % [y, player.global_position.x, player.global_position.y],
							player.global_position.x > 2050.0)
				State.faction = "mgla"
				State.set_flag("chapter", 2)
				State.set_flag("piesn_1")
				State.set_flag("piesn_2")
				State.run(Data.dialogue("ivi").nodes.song_offer.do)
				player.global_position = Vector2(1975, 1034)
				await walk.call("move_right", 2.2)
				await t.create_timer(0.7).timeout
				ok.call("the third verse", State.flag("piesn_3") and world.ui.dialogue.active)
		"padtest":
			# a gamepad drives every window: D-pad / stick = arrows, A = E, B = back; hints follow the device
			var ok := func(name: String, cond: bool) -> void: print("PAD %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui: Node = t.get_first_node_in_group("ui")
			var btn := func(b: int) -> void:
				for down in [true, false]:
					var e := InputEventJoypadButton.new()
					e.button_index = b as JoyButton
					e.pressed = down
					Input.parse_input_event(e)
			var stick := func(x: float) -> void:
				var e := InputEventJoypadMotion.new()
				e.axis = JOY_AXIS_LEFT_X
				e.axis_value = x
				Input.parse_input_event(e)
			var hint_of := func(w: Control) -> String:            # the key line at the bottom: the last hint of the window
				var text := ""
				for l in w.find_children("*", "Label", true, false):
					if l.is_in_group("key_hint"):
						text = l.text
				return text
			await t.create_timer(0.5).timeout
			btn.call(JOY_BUTTON_B)
			await t.create_timer(0.15).timeout
			ok.call("B in the field: a dodge, not the pause menu", ui.current == "" and not t.paused)
			ok.call("the pad is noticed", using_pad)
			State.add_item("suszona_ryba", 2, true)
			ui.open_window("inventory")
			await t.create_timer(0.1).timeout
			var inv: Control = ui.windows.inventory
			ok.call("inventory hint speaks pad", hint_of.call(inv).begins_with("A: użyj"))
			var n_cat: int = Data.CATEGORIES.size()
			var cat0: int = inv._cat
			btn.call(JOY_BUTTON_RIGHT_SHOULDER)
			await t.create_timer(0.1).timeout
			ok.call("RB: next category", inv._cat == (cat0 + 1) % n_cat)
			btn.call(JOY_BUTTON_LEFT_SHOULDER)
			await t.create_timer(0.1).timeout
			ok.call("LB: back", inv._cat == cat0)
			for extra in ["mieso_kraba", "skorupa_kraba", "smola", "wytrych", "ziele_mgly", "kosc_topielca"]:
				State.add_item(extra, 1, true)
			inv._set_cat(1)
			inv._set_cat(0)
			var sel0: int = inv._sel
			stick.call(0.9)
			stick.call(0.95)
			await t.create_timer(0.1).timeout
			ok.call("stick held right: one slot further", inv._sel == sel0 + 1)
			stick.call(0.0)
			stick.call(-0.9)
			await t.create_timer(0.1).timeout
			stick.call(0.0)
			ok.call("stick left: back one", inv._sel == sel0)
			btn.call(JOY_BUTTON_DPAD_DOWN)
			await t.create_timer(0.1).timeout
			ok.call("D-pad down: a row lower in the grid", inv._sel == sel0 + inv.COLS)
			inv._select(inv._ids.find("suszona_ryba"))
			btn.call(JOY_BUTTON_A)
			await t.create_timer(0.1).timeout
			ok.call("A uses the item", inv._status.text != "")
			btn.call(JOY_BUTTON_B)
			await t.create_timer(0.1).timeout
			ok.call("B closes the window", ui.current == "" and not t.paused)
			var key := InputEventKey.new()
			key.physical_keycode = KEY_CTRL
			key.pressed = true
			Input.parse_input_event(key)
			await t.create_timer(0.05).timeout
			key = key.duplicate()
			key.pressed = false
			Input.parse_input_event(key)
			await t.create_timer(0.05).timeout
			ok.call("keyboard again: hints say E", not using_pad and hint_of.call(inv).begins_with("E: użyj"))
			# trade
			ui.open_window("trade", State.traders.keys()[0])
			await t.create_timer(0.1).timeout
			btn.call(JOY_BUTTON_DPAD_LEFT)
			await t.create_timer(0.1).timeout
			ok.call("trade: D-pad left = my side", ui.windows.trade._side == 0)
			btn.call(JOY_BUTTON_B)
			await t.create_timer(0.1).timeout
			ok.call("trade: B leaves", ui.current == "")
			# menu
			ui.open_window("menu", "pause")
			await t.create_timer(0.1).timeout
			var m: Control = ui.windows.menu
			var s0: int = m._sel
			btn.call(JOY_BUTTON_DPAD_DOWN)
			await t.create_timer(0.1).timeout
			ok.call("menu: D-pad down moves", m._sel != s0)
			m._sel = m._items.map(func(i) -> String: return i.act).find("settings")
			btn.call(JOY_BUTTON_A)
			await t.create_timer(0.1).timeout
			ok.call("menu: A opens settings", m._page == "settings" and m._hint.text.contains("B: wróć"))
			btn.call(JOY_BUTTON_B)
			await t.create_timer(0.1).timeout
			ok.call("menu: B goes back", m._page == "main")
			btn.call(JOY_BUTTON_B)
			await t.create_timer(0.1).timeout
			ok.call("menu: B closes the pause menu", not m.visible and not t.paused)
			# ending
			ui.open_window("ending", "zamknac")
			await t.create_timer(0.1).timeout
			var e: Control = ui.windows.ending
			btn.call(JOY_BUTTON_A)
			await t.create_timer(0.1).timeout
			ok.call("ending: A turns the page", e._i == 1 and e._hint.text.begins_with("A:"))
			btn.call(JOY_BUTTON_B)
			await t.create_timer(0.1).timeout
			ok.call("ending: B does not skip it", e.visible and ui.current == "ending")
			ui.close_window()
		"crabtest", "groblaview":
			# crab shells: enough for both quests that want them; crabs come back. The Grobla: stones one can walk on
			var ok := func(name: String, cond: bool) -> void: print("CRAB %s: %s" % ["OK  " if cond else "FAIL", name])
			var world: Node = t.get_first_node_in_group("world")
			var walk := func(from: Vector2, action: String, secs: float) -> void:
				player.global_position = from
				player.state = "move"
				player.get_node("Camera2D").reset_smoothing()
				await t.physics_frame
				Input.action_press(action)
				await t.create_timer(secs).timeout
				Input.action_release(action)
				await t.physics_frame
			State.time = 1440.0 + 11.0 * 60.0
			if scenario == "groblaview":
				await walk.call(Vector2(8.0 * 32, 46.0 * 32), "move_down", 0.9)
				await t.create_timer(0.8).timeout
			else:
				await walk.call(Vector2(8.0 * 32, 45.4 * 32), "move_down", 3.0)
				print("CRAB      the Grobla: Wit got to y = %.1f" % (player.global_position.y / 32.0))
				ok.call("Wit walks along the stones to the water", player.global_position.y > 50.0 * 32 and absf(player.global_position.x - 8.0 * 32) < 8.0)
				ok.call("…and not into the sea", player.global_position.y < 51.2 * 32)
				await t.create_timer(0.8).timeout
				ok.call("a word on where it leads", world._hint_at == "grobla")
				ok.call("the stones lie under his feet", world.get_node("Flat").get_index() < world.get_node("Entities").get_index() and world.get_node("Flat/grobla_1") != null)
				await walk.call(Vector2(6.4 * 32, 47.6 * 32), "move_right", 1.2)
				ok.call("also across them", player.global_position.x > 9.0 * 32)
				# --- shells
				State.time = 1440.0 + 6.0 * 60.0
				State.time_skipped.emit()
				await t.create_timer(0.3).timeout
				var crabs := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.enemy_type == "krab")
				var want := 0
				for q in [["kleszcz", "craft"], ["tarn", "job_done"]]:
					for a in Data.dialogue(q[0]).nodes[q[1]].do:
						if a[0] == "take" and a[1] == "skorupa_kraba":
							want += int(a[2])
				var names: Array = crabs.map(func(c) -> String: return String(c.name))
				var xp0: int = State.h("xp")
				player.global_position = Vector2(20.0 * 32, 20.0 * 32)          # out of everybody's sight
				for c in crabs:
					c.take_hit(999, Vector2.RIGHT)
				ok.call("killed crabs teach something", State.h("xp") > xp0 or State.h("level") > 1)
				for c in crabs:
					c.interact(player)
				ok.call("shells from %d crabs: %d, the quests want %d" % [crabs.size(), State.count("skorupa_kraba"), want], State.count("skorupa_kraba") == crabs.size() and crabs.size() >= want)
				await t.create_timer(2.8).timeout
				var alive := func() -> int:
					return names.filter(func(n) -> bool: return world.get_node("Entities").has_node(n)).size()
				ok.call("the beach is empty", alive.call() == 0)
				State.sleep_until(5)
				await t.process_frame
				ok.call("the next day still empty", alive.call() == 0)
				player.global_position = world._returning.filter(func(r) -> bool: return r.name == names[0])[0].pos
				State.time += 2.0 * 1440.0
				State.hour_changed.emit(5)
				await t.process_frame
				ok.call("two days later they are back, but not before Wit's eyes", alive.call() > 0 and world._returning.all(func(r) -> bool:
					return world.get_node("Entities").has_node(r.name) == (r.pos.distance_to(player.global_position) >= 480.0)))
				player.global_position = Vector2(20.0 * 32, 20.0 * 32)
				State.hour_changed.emit(5)
				await t.process_frame
				ok.call("…then all of them, as before", alive.call() == crabs.size())
				var again: Node = world.get_node("Entities/" + names[0])
				ok.call("alive, can be fought", again.state != "dead" and again.is_in_group("enemies") and not State.world.dead.has(names[0]))
				var total := func() -> Array: return [State.h("level"), State.h("xp")]
				var before: Array = total.call()
				again.take_hit(999, Vector2.RIGHT)
				ok.call("a shell again, no experience for the same crab", total.call() == before and State.world.loot[names[0]].get("skorupa_kraba", 0) == 1)
				# --- older saves (no time of death, or the time of the update): searched crabs are back as soon as it is loaded
				for v in [2, 3]:
					State.world.dead = {names[1]: true, names[2]: State.time - 60.0, "Topielec_1": true}
					State.world.looted = {names[1]: true, names[2]: true, "Topielec_1": true}
					State.save_slot("5", Vector2(23.5 * 32, 39.5 * 32))
					var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(State.slot_path("5")))
					ok.call("saves carry their version", int(raw.version) == 3)
					raw.version = v
					State.write_json(State.slot_path("5"), raw)
					load_slot("5")
					await t.create_timer(0.6).timeout
					world = t.get_first_node_in_group("world")
					player = t.get_first_node_in_group("player")
					var there: bool = world.get_node("Entities").has_node(names[2])
					ok.call("version %d: the crabs are %s" % [v, "there" if v < 3 else "not there yet"], there == (v < 3) and (v == 3 or world.get_node("Entities").has_node(names[1])))
					ok.call("…the drowned stay dead", not world.get_node("Entities").has_node("Topielec_1"))
				State.world.dead[names[2]] = 0.0
				State.world.looted.erase(names[2])
				ok.call("a body nobody searched stays", not State.came_back(names[2], 2.0))
				State.world.dead["Topielec_1"] = 0.0
				State.world.looted["Topielec_1"] = true
				ok.call("the drowned do not come back", not State.came_back("Topielec_1", float(Data.enemies.topielec.get("returns", 0))))
		"play_straznicy", "play_wrakarze", "play_mgla":
			var bot: Node = load("res://scripts/playtest.gd").new()       # plays the whole story of one faction
			t.root.add_child(bot)
			await bot.run(scenario.trim_prefix("play_"))
		"duels":
			var bot: Node = load("res://scripts/playtest.gd").new()       # how much life the fights cost
			t.root.add_child(bot)
			await bot.duels()
		"twisttest":
			# the surprises of the story: each one happens, has its choices, and cannot block the game
			var ok := func(name: String, cond: bool) -> void: print("STEP %s: %s" % ["OK  " if cond else "FAIL", name])
			var world: Node = t.get_first_node_in_group("world")
			var ui: Node = t.get_first_node_in_group("ui")
			var d: Node = ui.dialogue
			var said := func() -> String: return d._text.text if d.active else ""
			var answer := func(goto: String) -> bool:              # reads on to the choices and picks one
				var dlg: Node = t.get_first_node_in_group("ui").dialogue
				for i in 40:
					if not dlg.active:
						return false
					if dlg._list.visible:
						var at: int = dlg._choices.map(func(c) -> String: return c.goto).find(goto)
						if at >= 0:
							dlg._choose(at)
						return at >= 0
					dlg._next_line()
					await t.process_frame
				return false
			var finish := func() -> void:
				var dlg: Node = t.get_first_node_in_group("ui").dialogue
				for i in 40:
					if dlg.active and not dlg._list.visible:
						dlg._next_line()
					await t.process_frame
				if dlg.active:
					dlg._finish()
				t.get_first_node_in_group("ui")._closed_at = -10000
				await t.create_timer(0.2).timeout
			State.hero.hp_max = 900
			State.hero.hp = 900
			# --- the last drowned man of Przystań
			var last: Node2D = null
			for e in t.get_nodes_in_group("enemies"):
				if e.tag == "przystan":
					if e.name == "Topielec_5":
						last = e
					else:
						e.take_hit(999, Vector2.RIGHT)
			last.take_hit(45, Vector2.RIGHT)
			ok.call("the last one stops fighting", last.state == "yield")
			await t.create_timer(1.2).timeout
			ok.call("…and speaks: " + said.call().left(30), d.active)
			ok.call("let go", await answer.call("spare"))
			await finish.call()
			await t.create_timer(0.5).timeout
			ok.call("it goes; the compass, the net and the ring stay", State.count("cyrkiel_mistrza") == 1 and State.count("siec_marty") == 1 and State.count("obraczka_josta") == 1 and last.state == "dead")
			ok.call("the drowned of Przystań are gone, a new trail begins", State.flag("topielce_cleared") and State.quest_state("slad_mistrza") == "running")
			# --- Marta
			State.start_quest("siec", "-")
			State.run(Data.dialogue("marta").nodes.quest_ring.do)
			ok.call("Marta: the ring for the harpoon", State.count("harpun_josta") == 1 and State.flag("marta_wie") and State.quest_state("siec") == "done")
			State.traders.kostek.stock["obraczka_josta"] = 1
			ok.call("sold to Kostek she would know", State.check([["stock", "kostek", "obraczka_josta"]]))
			# --- the parcel
			State.start_quest("paczka", "-")
			State.add_item("paczka_mili", 1, true)
			State.time = 1440.0 + 10.0 * 60.0
			State.time_skipped.emit()
			player.global_position = world.spot("plaza_s") + Vector2(20, 20)
			for i in 12:
				await t.create_timer(0.5).timeout
				for n in t.get_nodes_in_group("npcs"):
					if n.npc_id == "waclaw":
						player.global_position = n.global_position + Vector2(30, 10)
				if d.active:
					break
			ok.call("Wacław stops Wit with the parcel", d.active and State.flag("paczka_check"))
			ok.call("…to see it", await answer.call("paczka_show"))
			ok.call("…Wit does not say whose", await answer.call("paczka_beach"))
			await finish.call()
			ok.call("the parcel is gone, Mila can still be told", State.count("paczka_mili") == 0 and State.check([["quest", "paczka", "running"], ["flag", "paczka_lost"]]))
			State.run(Data.dialogue("mila").nodes.job_lost.do)
			ok.call("Mila stands by Wit", State.flag("support_mila") and State.quest_state("paczka") == "done")
			# --- Ord
			State.start_quest("kusznik", "-")
			player.global_position = Vector2(1632, 1500)
			world.get_node("Entities/c_cialo_orda").interact(player)
			for i in 6:
				await t.create_timer(0.5).timeout
				if d.active:
					break
			ok.call("the body is not Ord", d.active and State.flag("ord_here"))
			await finish.call()
			var ord: Node2D = null
			for n in t.get_nodes_in_group("npcs"):
				if n.npc_id == "ord":
					ord = n
			ok.call("Ord hides in the woods", ord.present and ord.visible and ord.global_position.distance_to(world.spot("ord_post")) < 4.0)
			State.run(Data.dialogue("ord").nodes.why.do)
			State.run(Data.dialogue("ord").nodes.promise.do)
			var opts := func(who: String) -> Array: return Data.dialogue(who).nodes.start.choices.filter(func(c) -> bool: return State.check(c.get("if", []))).map(func(c) -> String: return c.goto)
			ok.call("Wacław: the truth or a lie", opts.call("waclaw").has("ord_done") and opts.call("waclaw").has("ord_truth"))
			State.run(Data.dialogue("waclaw").nodes.ord_done.do)
			ok.call("the lie: vouched for, Ord safe", State.flag("support_waclaw") and State.flag("ord_here") and State.count("zeznanie_orda") == 1)
			State.faction = "straznicy"
			State.start_quest("prawdziwe_barwy", "-")
			State.set_flag("barwy_talked")
			ok.call("Ord's word is proof enough for Kamień", opts.call("kamien").has("mutiny_ord") and not opts.call("kamien").has("mutiny_no"))
			State.faction = ""
			# --- Teo's chest
			State.start_quest("kufer", "-")
			State.run([["give", "kufer_kapitana", 1]])
			ok.call("the chest can be opened", State.use_item("kufer_kapitana") == "talk:kufer:start" and opts.call("teo").has("job_done"))
			State.run(Data.dialogue("kufer").nodes.open.do)
			ok.call("…with Wit's name in it; Teo will notice", State.count("lista_skazancow") == 1 and opts.call("teo").has("job_open") and not opts.call("teo").has("job_done"))
			State.run(Data.dialogue("teo").nodes.job_name.do)
			ok.call("he votes for Wit all the same", State.flag("support_teo") and State.count("kufer_kapitana") == 0)
			# --- the stones
			State.start_quest("kamienie", "-")
			State.add_item("spiewajacy_kamien", 3, true)
			for i in 8:
				await t.create_timer(0.4).timeout
				if d.active:
					break
			ok.call("three stones speak with the master's voice", d.active and State.flag("stone_voice") == false or State.flag("stone_voice"))
			await finish.call()
			ok.call("…once", State.flag("stone_voice"))
			# --- the night visit
			State.faction = "mgla"
			State.set_flag("chapter", 2)
			State.start_quest("krolewski_wrak", "-")
			State.finish_quest("krolewski_wrak", "-")
			State.time = 1440.0 * 3 + 20.0 * 60.0
			player.global_position = world.spot("plaza_s") + Vector2(40, 60)
			State.sleep_until(7)
			ok.call("the sleep is broken off at %s" % State.clock_text(), State.flag("zamach") and State.hour_f() > 1.0 and State.hour_f() < 4.0)
			await t.create_timer(1.0).timeout
			var men := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "zamach")
			ok.call("two men with knives", men.size() == 2 and men[0].global_position.distance_to(player.global_position) < 120.0)
			for e in men:
				e.take_hit(9999, Vector2.RIGHT)
			await t.create_timer(1.2).timeout
			ok.call("a note on one of them", State.flag("zamach_done") and State.world.loot["Najemnik_0"].has("kartka_najemnika"))
			State.run(Data.item("kartka_najemnika").read.do)
			ok.call("who is H.?", State.quest_state("podpis_h") == "running" and opts.call("hela").has("h_ask") and opts.call("halbor").has("h_ask"))
			State.sleep_until(7)
			ok.call("after that one sleeps in peace", State.hour_f() >= 7.0 and State.hour_f() < 7.2)
			# --- the blind man
			State.set_flag("chapter", 5)
			State.set_flag("fleet_here")
			ok.call("Hela: Tobiasz is gone", opts.call("hela").has("tob_gone") and Story.next_step().contains("Tobiasz"))
			go_to("karczma", "entrance")
			await t.create_timer(1.2).timeout
			player = t.get_first_node_in_group("player")
			ui = t.get_first_node_in_group("ui")
			d = ui.dialogue
			var bed: Node2D = null
			var here := true
			for n in t.get_nodes_in_group("interactables"):
				if n.get("container_id") == "c_siennik_tobiasza":
					bed = n
				if n.get("npc_id") == "tobiasz" and n.present:
					here = false
			ok.call("his place is empty, his mattress is not", bed != null and bed.can_interact() and here)
			bed.interact(player)
			await t.create_timer(0.8).timeout
			ok.call("the drafts", State.count("brudnopis_h") == 1)
			State.run(Data.item("brudnopis_h").read.do)
			ok.call("H. is found out", State.flag("tobiasz_known") and State.quest_state("podpis_h") == "done")
			# --- at the Heart
			State.set_flag("chapter", 6)
			State.set_flag("great_ebb")
			State.set_flag("grobla_held")
			State.set_flag("serce_seen")
			State.set_flag("guardian_passed")
			State.start_quest("serce_w_rekach", "-")
			State.add_item("klucz_plywow", 1, true)
			go_to("glebia", "entrance")
			await t.create_timer(1.2).timeout
			world = t.get_first_node_in_group("world")
			player = t.get_first_node_in_group("player")
			ui = t.get_first_node_in_group("ui")
			d = ui.dialogue
			State.unequip("weapon")
			player.global_position = world.spot("heart") + Vector2(0, 60)
			for i in 10:
				await t.create_timer(0.4).timeout
				if d.active:
					break
			ok.call("somebody stands at the Heart", d.active and world._hern != null)
			ok.call("out of my way", await answer.call("fight"))
			await finish.call()
			await t.create_timer(1.2).timeout
			var guard := t.get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "hern")
			ok.call("the crown's men", guard.size() == 3)
			for e in guard:
				e.take_hit(9999, Vector2.RIGHT)
			for i in 10:
				await t.create_timer(0.4).timeout
				if d.active:
					break
			ok.call("the man himself", d.active and await answer.call("spare"))
			await finish.call()
			ok.call("the master's trail ends", State.flag("tobiasz_done") and State.quest_state("slad_mistrza") == "done")
			player.global_position = world.spot("heart") + Vector2(0, 220)
			await t.create_timer(1.0).timeout
			player.global_position = world.spot("heart") + Vector2(0, 60)
			for i in 10:
				await t.create_timer(0.4).timeout
				if d.active:
					break
			ok.call("and the choice is Wit's", d.active and await answer.call("reverse"))
			await finish.call()
			ok.call("the ending tells of Hern", State.flags.get("ending", "") == "odwrocic" and load("res://scripts/ui/ending_view.gd").pages("odwrocic").any(func(p) -> bool: return p[1].contains("Hern")))
		"fighttest", "parry", "sheet", "lesson":
			# what the attributes do, and how a fight goes: parry, guard, stagger, charge, slam, bolts, healing
			var ok := func(name: String, cond: bool) -> void: print("FIGHT %s: %s" % ["OK  " if cond else "FAIL", name])
			var world: Node = t.get_first_node_in_group("world")
			var ui: Node = t.get_first_node_in_group("ui")
			for g in ["npcs", "enemies"]:
				for n in t.get_nodes_in_group(g):
					n.queue_free()
			State.set_flag("chapter", 2)
			State.time = 1440.0 + 23.0 * 60.0
			State.hero.hp_max = 500
			State.hero.hp = 500
			var base := Vector2(700, 1290)
			player.global_position = base
			player.get_node("Camera2D").reset_smoothing()
			await t.physics_frame
			var foe := func(type: String, off: Vector2) -> Node2D:
				var e: Node2D = load("res://scenes/skeleton.tscn").instantiate()
				e.name = "Test_%d" % Engine.get_physics_frames()
				e.enemy_type = type
				e.position = base + off
				world.get_node("Entities").add_child(e)
				e.set_physics_process(false)
				return e
			if scenario in ["sheet", "lesson"]:
				State.faction = "mgla"
				State.hero.lp = 15
				State.hero.dex = 18
				State.hero.talent_1h = 1
				State.add_item("kiel_mgly", 1, true)
				State.equip("kiel_mgly")
				if scenario == "sheet":
					await _key(KEY_C)
				else:
					ui.open_window("teach", "tarn")
				await t.create_timer(0.6).timeout
			elif scenario == "parry":
				for k in ["topielec_kapitan", "topielec_zbrojny"]:
					var e: Node2D = foe.call(k, Vector2(70 if k == "topielec_kapitan" else -70, 10))
					e.set_physics_process(true)
					e.aggressive = true
				await t.create_timer(1.1).timeout
			else:
				# --- attributes
				var d0 := [State.melee_damage(), State.crit_chance(), State.dodge_rest()]
				State.hero.dex = 30
				ok.call("dexterity: more critical blows, quicker dodges", State.crit_chance() > d0[1] + 0.09 and State.dodge_rest() < d0[2] - 0.15)
				ok.call("…and damage with a light weapon", State.melee_damage() == 6 + 30 and State.attack_attr() == "dex")
				State.add_item("topor_wrakarza", 1, true)
				State.hero.str = 15
				State.equip("topor_wrakarza")
				ok.call("a heavy weapon needs strength", State.melee_damage() == 11 + 15)
				State.add_item("kiel_mgly", 1, true)
				State.hero.dex = 12
				ok.call("the fang needs dexterity", State.can_equip("kiel_mgly").contains("zręczności"))
				ok.call("a lesson says what it gives: " + State.teach_preview("str5"), State.teach_preview("str5").contains("26 → 31"))
				for f in [["mgla", "tarn", "1h_2_mgla"], ["wrakarze", "kleszcz", "1h_2_wrak"], ["straznicy", "brog", "1h_2"]]:
					State.faction = f[0]
					State.hero.talent_1h = 1
					State.hero.lp = 50
					State.inventory["bursztyn"] = 500
					ok.call("%s: %s teaches mastery" % [f[0], f[1]], Data.npcs[f[1]].teach.has(f[2]) and State.teach_status(f[2]).ok)
				ok.call("…and only to their own", not State.teach_status("1h_2_mgla").ok)
				State.faction = ""
				State.hero.talent_1h = 0
				State.equipped.armor = "lachmany_wygnanca"
				# --- blocking and parrying
				var e: Node2D = foe.call("topielec_zbrojny", Vector2(20, 0))
				player.facing = "right"
				var hp := State.h("hp")
				player.take_hit(50, Vector2.LEFT, false, e)
				var plain := hp - State.h("hp")
				await t.create_timer(0.8).timeout
				player.facing = "right"
				hp = State.h("hp")
				Input.action_press("block")
				await t.create_timer(0.5).timeout
				player.take_hit(50, Vector2.LEFT, false, e)
				var blocked := hp - State.h("hp")
				ok.call("a held block takes most of it (%d instead of %d)" % [blocked, plain], blocked > 0 and blocked < plain / 2 and e._open == 0.0)
				Input.action_release("block")
				await t.create_timer(0.6).timeout
				hp = State.h("hp")
				Input.action_press("block")
				await t.physics_frame
				await t.physics_frame
				await t.physics_frame
				player.take_hit(50, Vector2.LEFT, false, e)
				ok.call("raised in time: a parry", State.h("hp") == hp and e._open > 1.0)
				player._invulnerable = 0.0
				player._block_t = 0.05
				player.take_hit(50, Vector2.LEFT, false, null, true)
				ok.call("a heavy blow cannot be parried", State.h("hp") < hp)
				Input.action_release("block")
				# --- what a blow does to them
				var ehp: int = e.hp
				e.facing = "left"
				e._guard = 1.0
				e.take_hit(40, Vector2.RIGHT)
				var opened := ehp - int(e.hp)
				e._open = 0.0
				e._poise = 0
				e.state = "chase"
				e._guard = 1.0
				ehp = e.hp
				e.take_hit(40, Vector2.RIGHT)
				var shield := ehp - int(e.hp)
				e._guard = -0.5
				e._steady = 0.0
				e.state = "chase"
				ehp = e.hp
				e.take_hit(40, Vector2.RIGHT)
				var bare := ehp - int(e.hp)
				ok.call("off balance %d > guard down %d > guard up %d" % [opened, bare, shield], opened > bare and bare > shield * 3)
				ok.call("the armoured one is not stopped by one blow", e.state == "chase")
				e.take_hit(40, Vector2.RIGHT)
				ok.call("…but by the second", e.state == "hit")
				e.state = "chase"
				e._poise = 1
				e.take_hit(10, Vector2.RIGHT)
				ok.call("not again at once", e.state == "chase")
				ok.call("armour halves, it does not cancel: %d of 100 through 14" % roundi(100 * State.through(14)), absf(State.through(14) - 0.505) < 0.01)
				e.queue_free()
				# --- their bigger moves
				State.hero.hp = 500
				player.state = "move"
				player._invulnerable = 0.0
				var cap: Node2D = foe.call("topielec_kapitan", Vector2(100, 0))
				cap.set_physics_process(true)
				cap.state = "chase"
				cap._draw_back("charge", 0.5, Vector2.LEFT * 100.0)
				ok.call("the captain draws back", cap.state == "windup")
				await t.create_timer(1.4).timeout
				ok.call("…and charges into Wit", State.h("hp") < 500 and cap.global_position.x < base.x + 90.0)
				cap.queue_free()
				await t.create_timer(0.6).timeout
				player.global_position = base
				player.state = "move"
				State.hero.hp = 500
				State.set_flag("guardian_awake")
				var g: Node2D = foe.call("straznik_serca", Vector2(40, 0))
				g.set_physics_process(true)
				g._draw_back("slam", 0.5, Vector2.LEFT * 40.0)
				ok.call("the slam shows where it will hit", is_instance_valid(g._ring))
				player.global_position = base + Vector2(-120, 0)
				await t.create_timer(0.9).timeout
				ok.call("out of the ring: unhurt", State.h("hp") == 500 and not is_instance_valid(g._ring))
				g.queue_free()
				player.global_position = base
				player._invulnerable = 0.0
				Bolt.shoot(world.get_node("Entities"), base + Vector2(90, 0), base, 20)
				await t.create_timer(0.7).timeout
				ok.call("a bolt hits", State.h("hp") < 500)
				# --- healing in a fight
				State.hero.hp = 100
				Audio.mood = "combat"
				State._healed_at = -100.0
				State.add_item("napar_z_mchu", 3, true)
				State.use_item("napar_z_mchu")
				var once := State.h("hp")
				State.use_item("napar_z_mchu")
				ok.call("in a fight one drink at a time", once == 125 and State.h("hp") == 125)
				State.time += 9.0
				State.use_item("napar_z_mchu")
				ok.call("…every 8 seconds", State.h("hp") == 150)
				Audio.mood = "day"
				State.use_item("napar_z_mchu")
				ok.call("in peace as many as you like", State.h("hp") == 175)
				# --- difficulty
				var sk: Node2D = foe.call("topielec", Vector2(60, 0))
				var dm: int = sk.damage()
				settings.difficulty = "hard"
				ok.call("hard: they hit harder and last longer", sk.damage() > dm and sk.max_hp() > 55)
				settings.difficulty = "normal"
		"seweryntest", "kufer":
			# Wit's own story can always be finished: the seal, and the proof even after the flagship burnt unsearched
			var ok := func(name: String, cond: bool) -> void: print("STEP %s: %s" % ["OK  " if cond else "FAIL", name])
			var world: Node = t.get_first_node_in_group("world")
			var chest: Node2D = world.get_node("Entities/c_kufer_fala")
			State.run(Data.item("list_seweryna").read.do)
			State.run(Data.item("pieczec_seweryna").read.do)
			State.set_flag("chapter", 5)
			State.faction = "mgla"
			await t.create_timer(0.8).timeout
			ok.call("both quests run, no chest on the beach", State.quest_state("pieczec") == "running" and State.quest_state("kto_mnie_wrobil") == "running" and not chest.can_interact())
			State.run(Data.dialogue("budowniczy").nodes.master.do)
			await t.create_timer(0.8).timeout
			ok.call("the Builder names Seweryn: the seal is solved", State.quest_state("pieczec") == "done")
			State.set_flag("flagship_burned")
			State.set_flag("opened_c_kajuta")
			await t.create_timer(0.8).timeout
			ok.call("searched on board: nothing ashore", not chest.can_interact())
			State.flags.erase("opened_c_kajuta")
			await t.create_timer(0.8).timeout
			ok.call("burnt unsearched: the chest is ashore", chest.can_interact() and State.quests.kto_mnie_wrobil.entries[-1].contains("wieloryba"))
			player.global_position = chest.global_position + Vector2(0, 26)
			player.get_node("Camera2D").reset_smoothing()
			State.time = 1440.0 * 14 + 12.0 * 60.0
			await t.create_timer(0.6).timeout
			if scenario == "seweryntest":
				chest.interact(player)
				await t.create_timer(0.8).timeout
				ok.call("the order is in it", State.count("rozkaz_mistrz") == 1)
				State.run(Data.item("rozkaz_mistrz").read.do)
				ok.call("who framed Wit: solved", State.quest_state("kto_mnie_wrobil") == "done" and State.flag("proof_master"))
				# the alliance: in time also in chapter VI, and not left open afterwards
				State.set_flag("chapter", 6)
				State.start_quest("sojusz", "-")
				State.start_quest("trzy_dni", "-")
				for f in ["sojusz_straznicy", "sojusz_wrakarze", "sojusz_mgla"]:
					State.set_flag(f)
				await t.create_timer(0.8).timeout
				ok.call("the alliance can still be made in chapter VI", State.flag("alliance") and State.quest_state("sojusz") == "done")
				State.quests.sojusz.state = "running"
				State.flags.erase("sojusz_mgla")
				State.flags["ebb_wave"] = 2
				world._wave_on = true
				await t.create_timer(1.6).timeout
				ok.call("no alliance by the end: closed", State.flag("grobla_held") and State.quest_state("sojusz") == "failed")
		"steptest", "step":
			# joining a faction closes the trials of the other two; the journal opens with "Co dalej?"
			var ok := func(name: String, cond: bool) -> void: print("STEP %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui: Node = t.get_first_node_in_group("ui")
			var says := func(word: String) -> bool: return Story.next_step().contains(word)
			var run := func(dlg: String, node: String) -> void: State.run(Data.dialogue(dlg).nodes[node].get("do", []))
			State.finish_quest("lad", "-")
			ok.call("no trial yet: the three camps are named", says.call("Halbor") and says.call("Jagna") and says.call("Oskolm"))
			for who in ["halbor", "jagna", "oskolm"]:
				run.call(who, "join")
			ok.call("who still has to vouch", says.call("Brog") and says.call("Mila") and says.call("Ivi"))
			for f in ["support_ilma", "support_tarn", "support_ivi", "support_brog", "support_waclaw", "support_kamien"]:
				State.set_flag(f)
			ok.call("all three vouched", says.call("pora powiedzieć to Oskolmowi"))
			run.call("halbor", "night")
			run.call("oskolm", "path")
			ok.call("the Path: after dark, without a weapon", says.call("po zmroku, ze zdjętą bronią"))
			run.call("oskolm", "joined")
			ok.call("joined: the own trial is done", State.faction == "mgla" and State.quest_state("proba_mgly") == "done")
			ok.call("…and the other two are closed", State.quest_state("proba_straznikow") == "closed" and State.quest_state("proba_wrakarzy") == "closed")
			ok.call("the journal says why", State.quests.proba_wrakarzy.entries[-1] == "Dołączyłem do Ludu Mgieł. Ta droga jest już zamknięta.")
			ok.call("nobody waits on the walls", not State.flag("defense_set"))
			ok.call("told to wait, with the hour", says.call("około") and says.call("odpocząć"))
			await _key(KEY_L)
			await t.create_timer(0.3).timeout
			var j: Node = ui.windows.journal
			if j.visible:
				ok.call("the journal opens on it", j._list.get_item_text(0) == "Co dalej?" and j._entries.text == Story.next_step())
				State.start_quest("dlug", "Test.")
				j.refresh()
				ok.call("in progress: only what runs", j._ids == ["", "dlug"] and j._tabs[0][1].text == "W trakcie (1)")
				await _key(KEY_TAB)
				ok.call("Tab: the quests that are over", ui.current == "journal" and j._tab == 1 and not j._ids.has("dlug")
						and j._ids.has("proba_mgly") and j._list.item_count == j._ids.size())
				var at: int = j._ids.find("proba_wrakarzy")
				j._show(at)
				ok.call("a closed trial is marked", j._entries.text.begins_with("Nieaktualne") and at > j._ids.find("proba_mgly"))
				await _key(KEY_A)
				ok.call("left: back to the running ones", j._tab == 0)
				for b in [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]:
					var press := InputEventJoypadButton.new()
					press.button_index = b
					press.pressed = true
					Input.parse_input_event(press)
					await t.process_frame
					await t.process_frame
					ok.call("pad: " + ("RB" if b == JOY_BUTTON_RIGHT_SHOULDER else "LB"), j._tab == (1 if b == JOY_BUTTON_RIGHT_SHOULDER else 0))
				for i in 12:
					State.quests.dlug.entries.append("Wpis numer %d, dość długi, żeby zajął w dzienniku co najmniej dwa wiersze tekstu." % i)
				j._list.select(1)
				j._show(1)
				await t.process_frame
				await t.process_frame
				ok.call("a long entry scrolls", j._entries.size.y > j._scroll.size.y and j._scroll.scroll_vertical == 0)
				await _key(KEY_E)
				ok.call("E: its next part", j._scroll.scroll_vertical > 100)
				for i in 8:
					if j._scroll.scroll_vertical > 0:
						await _key(KEY_E)
				ok.call("…and round to the beginning", j._scroll.scroll_vertical == 0)
				State.quests.dlug.entries = ["Test."]
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.pressed = true
				j._tabs[1][0].gui_input.emit(click)
				ok.call("a click on the tab", j._tab == 1)
				if scenario == "steptest":
					j._set_tab(0)
			if scenario == "steptest":
				await _key(KEY_ESCAPE)
				# a save made after joining, before this was fixed
				for id in ["proba_straznikow", "proba_wrakarzy"]:
					State.quests[id].state = "running"
					State.quests[id].entries.pop_back()
				State.save_game(player.global_position)
				ok.call("an older save is mended", State.load_slot("quick") and State.quest_state("proba_straznikow") == "closed"
						and State.quest_state("proba_wrakarzy") == "closed")
				var n: int = State.quests.proba_wrakarzy.entries.size()
				State.save_game(player.global_position)
				State.load_slot("quick")
				ok.call("…once", State.quests.proba_wrakarzy.entries.size() == n)
				run.call("kamien", "job_accept")
				run.call("kamien", "job_done")
				ok.call("no promise to vouch any more", State.quests.racje.entries[-1] == "Oddałem Kamieniowi dziesięć ryb.")
				# the whole story of the Lud Mgieł, step by step
				State.time = float(State.flags.chapter2_at)
				ok.call("time is up: go out", says.call("wyjść na zewnątrz"))
				State.set_flag("chapter", 2)
				State.start_quest("krolewski_wrak", "-")
				ok.call("II: the wreck and Ivi", says.call("Białej Czapli") and says.call("Ivi"))
				State.set_flag("opened_c_krolewski_wrak")
				ok.call("II: report to Oskolm", says.call("Oskolmowi"))
				run.call("oskolm", "wrak")
				run.call("ivi", "song_offer")
				ok.call("II: three places to listen", says.call("Łach") and says.call("Grobli") and says.call("pomoście"))
				for k in ["piesn_1", "piesn_2", "piesn_3"]:
					State.set_flag(k)
				ok.call("II: back to Ivi", says.call("Wracam do Ivi"))
				run.call("ivi", "song_done")
				ok.call("II: the song for Oskolm", says.call("pieśń Oskolmowi"))
				run.call("oskolm", "song")
				State.flags["chapter3_at"] = State.time + 180.0
				ok.call("II: wait", says.call("odpocząć"))
				State.set_flag("chapter", 3)
				State.start_quest("cztery_znaki", "-")
				ok.call("III: the tools first", says.call("Kostka") and says.call("Oskolma"))
				State.add_item("przybory_kartografa", 1, true)
				ok.call("III: the four Signs", says.call("przy Wieży") and says.call("pośrodku Łach"))
				for k in ["znak_wieza", "znak_zatoka", "znak_las", "znak_lachy"]:
					State.set_flag(k)
				ok.call("III: Tobiasz", says.call("Tobiaszowi"))
				run.call("tobiasz", "count")
				run.call("oskolm", "voice_offer")
				ok.call("III: the verse", says.call("zwrotki o drzwiach"))
				run.call("ivi", "verse")
				ok.call("III: the stairs at dawn", says.call("schodach"))
				State.set_flag("glos_heard")
				run.call("oskolm", "voice_end")
				State.flags["chapter4_at"] = State.time + 180.0
				ok.call("III: wait", says.call("odpocząć"))
				State.set_flag("chapter", 4)
				for at in [[9, "Stoi w Przystani"], [21, "przy ognisku"], [2, "śpi"]]:
					State.time = 1440.0 * 9 + at[0] * 60.0
					ok.call("IV: Ilma, and where she is at %d:00" % at[0], says.call("Ilma") and says.call(at[1]))
				run.call("ilma", "deep_go")
				ok.call("IV: down the stairs", says.call("Głębi"))
				State.finish_quest("zejscie", "-")
				ok.call("IV: the Builder", says.call("pamięta początek"))
				run.call("budowniczy", "key")
				run.call("budowniczy", "colors_mgla")
				ok.call("IV: Oskolm face to face", says.call("w twarz Oskolmowi"))
				run.call("oskolm", "colors")
				ok.call("IV: Tarn", says.call("Tarna"))
				run.call("tarn", "strangers")
				ok.call("IV: Ilma again", says.call("Ilmie"))
				run.call("ilma", "circle")
				State.flags["chapter5_at"] = State.time + 180.0
				ok.call("IV: wait", says.call("odpocząć"))
				State.set_flag("chapter", 5)
				State.start_quest("klucz_plywow", "-")
				State.start_quest("sojusz", "-")
				ok.call("V: three parts of the Key", says.call("klin") and says.call("róża") and says.call("Kamień pieśni"))
				ok.call("V: how to get them", says.call("między 20 a 22") and says.call("za 200") and says.call("za 300"))
				var sells := func() -> Array:
					return Data.dialogue("halbor").nodes.start.choices.filter(func(c) -> bool: return c.goto.begins_with("klin") and State.check(c.get("if", []))).map(func(c) -> String: return c.goto)
				ok.call("V: Halbor says no first", sells.call() == ["klin"])
				run.call("halbor", "klin_no")
				State.inventory.erase("bursztyn")
				ok.call("V: …then names the price", sells.call() == ["klin_price"])
				State.add_item("bursztyn", 250, true)
				ok.call("V: …and sells", sells.call() == ["klin_buy"])
				run.call("halbor", "klin_buy")
				ok.call("V: the wedge is bought, once", State.count("klin_grobli") == 1 and State.count("bursztyn") == 50 and sells.call() == [])
				var rose := func() -> Array:
					return Data.dialogue("teo").nodes.start.choices.filter(func(c) -> bool: return c.goto.begins_with("rose") and State.check(c.get("if", []))).map(func(c) -> String: return c.goto)
				ok.call("V: Teo has nothing to say about the rose yet", rose.call() == [])
				State.set_flag("jagna_gone")
				ok.call("V: Jagna gone – the rose is on the flagship", rose.call() == ["rose"])
				run.call("teo", "rose")
				State.set_flag("flagship_burned")
				ok.call("V: flagship burnt – Teo has the rose (no dead end)", rose.call() == ["rose_washed"])
				run.call("teo", "rose_washed")
				ok.call("V: …and gives it once", State.count("roza_raf") == 1 and rose.call() == [])
				State.add_item("kamien_piesni", 1, true)
				ok.call("V: to the Builder", says.call("Budowniczemu"))
				run.call("budowniczy", "assemble")
				State.flags["chapter6_at"] = State.time + 120.0
				ok.call("V: wait", says.call("Klucz Pływów"))
				State.set_flag("chapter", 6)
				State.start_quest("trzy_dni", "-")
				ok.call("VI: hold the Grobla", says.call("Dzień 1 z 3"))
				State.finish_quest("trzy_dni", "-")
				State.start_quest("serce_w_rekach", "-")
				ok.call("VI: the Heart", says.call("Serca"))
				# every task of the other two factions has a next step as well
				for f in ["straznicy", "wrakarze"]:
					State.faction = f
					for task in [["patrol", "statek_z_kosci"], ["rozkaz_z_ladu", "kradziez_map"]]:
						State.flags["chapter"] = 2 if task[0] == "patrol" else 3
						var id: String = task[0 if f == "straznicy" else 1]
						var a1 := Story.next_step()
						State.start_quest(id, "-")
						var a2 := Story.next_step()
						State.finish_quest(id, "-")
						ok.call("%s: %s" % [f, id], a1 != "" and a2 != "" and a1 != a2 and Story.next_step() != a2)
			await t.create_timer(0.2).timeout
		"bedtest", "bed":
			# a bed of his own in the tavern (Hela sells it); a chosen line is answered at once, without Wit repeating it
			var ok := func(name: String, cond: bool) -> void: print("BED %s: %s" % ["OK  " if cond else "FAIL", name])
			State.time = 1440.0 + 12.0 * 60.0
			State.set_flag("met_hela")
			if scenario == "bed":
				State.set_flag("lozko_karczma")
			go_to("karczma", "entrance")
			await t.create_timer(1.0).timeout
			player = t.get_first_node_in_group("player")
			var ui: Node = t.get_first_node_in_group("ui")
			var bed: Node2D = null
			for n in t.get_nodes_in_group("interactables"):
				if n.get("station_npc") == "lozko":
					bed = n
			ok.call("there is a bed to rent", bed != null)
			if scenario == "bed":
				player.global_position = bed.global_position + Vector2(0, 22)
				await t.create_timer(0.6).timeout
			else:
				# chooses with the E key, like a player: moves the selection to the wanted option first
				var pick := func(goto: String) -> bool:
					var i: int = ui.dialogue._choices.map(func(c) -> String: return c.goto).find(goto)
					if i < 0 or not ui.dialogue._list.visible:
						return false
					ui.dialogue._list.select(i)
					await _key(KEY_E)
					return true
				var said := func(txt: String) -> bool:
					return ui.dialogue.active and ui.dialogue._text.visible and ui.dialogue._text.text.begins_with(txt)
				var skip := func() -> void:
					var guard := 0
					while ui.dialogue.active and not ui.dialogue._list.visible and guard < 20:
						guard += 1
						ui.dialogue._next_line()
				var offers := func(goto: String) -> bool:
					return ui.dialogue._choices.any(func(c) -> bool: return c.goto == goto)
				player.global_position = bed.global_position + Vector2(0, 60)
				await t.create_timer(0.3).timeout
				Input.action_press("move_up")
				await t.create_timer(1.0).timeout
				Input.action_release("move_up")
				await t.physics_frame
				ok.call("Wit can walk up to it, not into it", player.nearest_interactable() == bed and player.global_position.y > bed.global_position.y + 14.0)
				ok.call("not his yet", bed.prompt() == "Obejrzyj: Łóżko")
				await _key(KEY_E)
				await t.create_timer(0.2).timeout
				ok.call("…he is sent to Hela, no sleeping", said.call("Siennik"))
				await _key(KEY_E)
				await _key(KEY_E)
				ok.call("…and that is all", not ui.dialogue.active and not t.paused)
				await t.create_timer(0.4).timeout
				# --- too poor
				State.inventory.bursztyn = 9
				ui.start_dialogue("hela")
				ok.call("Hela: an option about a bed", await pick.call("bed"))
				ok.call("her answer comes at once (Wit does not repeat the option)", said.call("Jest jedno") and ui.dialogue._name.text == "Hela")
				skip.call()
				ok.call("9 amber: no deal", not offers.call("bed_buy") and offers.call("start"))
				await pick.call("start")
				ok.call("back to the list at once", ui.dialogue._list.visible and offers.call("bed"))
				# --- bought
				State.inventory.bursztyn = 15
				await pick.call("bed")
				skip.call()
				await pick.call("bed_buy")
				ok.call("bought: 10 amber, answered at once", State.count("bursztyn") == 5 and State.flag("lozko_karczma") and said.call("Koc jest czysty"))
				skip.call()
				ok.call("she does not sell it twice", ui.dialogue._list.visible and not offers.call("bed"))
				await pick.call("bye")
				ok.call("goodbye is answered at once too", said.call("Wracaj."))
				ui.dialogue._finish()
				await t.create_timer(0.4).timeout
				# --- sleeping
				ok.call("now it is his", bed.prompt() == "Prześpij się w swoim łóżku")
				State.damage_hero(25)
				var day0: int = State.day()
				var amber: int = State.count("bursztyn")
				await _key(KEY_E)
				await t.create_timer(0.1).timeout
				ok.call("the choice of hours comes at once", ui.dialogue._list.visible and offers.call("sleep_morning") and offers.call("sleep_midnight"))
				await pick.call("sleep_morning")
				ok.call("the bed: slept till morning, healed, free", State.day() == day0 + 1 and absf(State.hour_f() - 7.0) < 0.1 and State.h("hp") == State.h("hp_max") and State.count("bursztyn") == amber)
				ok.call("awake and free to go", not ui.dialogue.active and not t.paused)
				await t.create_timer(0.4).timeout
				ok.call("the E that chose does not open it again", not ui.dialogue.active and player.state == "move")
				# --- a campfire gives back only half of all life, and never too much
				State.hero.hp = 5
				State.run(Data.dialogue("ognisko").nodes.sleep_noon.do)
				ok.call("a campfire: half of all life", State.h("hp") == 5 + ceili(State.h("hp_max") / 2.0) and absf(State.hour_f() - 12.0) < 0.1)
				State.run(Data.dialogue("ognisko").nodes.sleep_evening.do)
				ok.call("…twice is enough, and not over the top", State.h("hp") == State.h("hp_max"))
				ok.call("every way to rest by the fire is the same", ["morning", "noon", "evening", "midnight"].all(func(k) -> bool:
					return Data.dialogue("ognisko").nodes["sleep_" + k].do[0][2] == "half" and Data.dialogue("lozko").nodes["sleep_" + k].do[0].size() == 2))
				State.save_slot("1", player.global_position)
				State.new_game()
				ok.call("a new game: not his", not State.flag("lozko_karczma"))
				State.load_slot("1")
				ok.call("the bed stays his in the save", State.flag("lozko_karczma"))
		"bartest", "bar":
			# the quick bar (keys 1–6, D-pad) and what Wit has on, in the inventory
			var ok := func(name: String, cond: bool) -> void: print("BAR %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui: Node = t.get_first_node_in_group("ui")
			var inv: Control = ui.windows.inventory
			var floats := func(txt: String) -> bool:
				return player.get_parent().get_children().any(func(n) -> bool: return n.get_child_count() > 0 and n.get_child(0) is Label and n.get_child(0).text == txt)
			await t.create_timer(0.8).timeout
			if scenario == "bar":
				for id in ["napar_z_mchu", "esencja_plywow", "topor_wrakarza"]:
					State.add_item(id, 2, true)
				State.set_quick(4, "topor_wrakarza")
				State.damage_hero(25)
				player.global_position = Vector2(12.0 * 32, 7.0 * 32)
				player.get_node("Camera2D").reset_smoothing()
				await t.create_timer(0.6).timeout
				await _key(KEY_2)
				await t.create_timer(0.35).timeout
			else:
				ok.call("a new game: the fish lies on the bar", State.quick[0] == "suszona_ryba" and State.quick.count("") == 5)
				ok.call("the bar is on the screen", ui._bar.is_visible_in_tree() and ui._bar._cells[0][1].texture != null and ui._bar._cells[0][2].text == "2")
				await _key(KEY_1)
				ok.call("unhurt: nothing is wasted", State.count("suszona_ryba") == 2)
				State.damage_hero(25)
				var hp: int = State.h("hp")
				await _key(KEY_1)
				ok.call("1: eaten, life up, the game goes on", State.h("hp") == hp + 10 and State.count("suszona_ryba") == 1 and not t.paused)
				ok.call("…shown over Wit", floats.call("+10"))
				ok.call("…and on the bar", ui._bar._cells[0][2].text == "1")
				await _key(KEY_1)
				hp = State.h("hp")
				await _key(KEY_1)
				ok.call("none left: nothing happens, the place is kept", State.h("hp") == hp and State.count("suszona_ryba") == 0 and State.quick[0] == "suszona_ryba" and floats.call("brak"))
				State.add_item("suszona_ryba", 3, true)
				ok.call("found again: back on the bar", ui._bar._cells[0][2].text == "3")
				await _key(KEY_6)
				ok.call("an empty place does nothing", State.h("hp") == hp)
				# --- things that put themselves on the bar
				State.add_item("napar_z_mchu", 2, true)
				ok.call("a first potion takes the next place", State.quick[1] == "napar_z_mchu")
				State.add_item("grog", 1, true)
				ok.call("grog does not push in", not State.quick.has("grog"))
				State.set_quick(1, "napar_z_mchu")
				State.remove_item("napar_z_mchu", 2)
				State.add_item("napar_z_mchu", 2, true)
				ok.call("taken off by the player: stays off", not State.quick.has("napar_z_mchu"))
				# --- putting things on it
				State.add_item("topor_wrakarza", 1, true)
				State.add_item("smola", 1, true)
				ui.open_window("inventory")
				await t.create_timer(0.1).timeout
				ok.call("the bar on the screen gives way to a window", not ui._bar.visible)
				var tab: int = inv._cat
				inv._select(inv._ids.find("topor_wrakarza"))
				await _key(KEY_3)
				ok.call("inventory: 3 puts the chosen thing on place 3", State.quick[2] == "topor_wrakarza" and inv._cat == tab and inv._status.text.contains("pod 3"))
				ok.call("…and the grid shows the number", inv._grid.tags.get("topor_wrakarza") == "3")
				await _key(KEY_1)
				ok.call("onto a taken place: they change places", State.quick[0] == "topor_wrakarza" and State.quick[2] == "suszona_ryba" and State.quick.count("topor_wrakarza") == 1)
				await _key(KEY_1)
				ok.call("the same key again takes it off", not State.quick.has("topor_wrakarza"))
				inv._select(inv._ids.find("smola"))
				await _key(KEY_4)
				ok.call("tar cannot go on it", not State.quick.has("smola") and inv._status.text.begins_with("Tego"))
				# --- what Wit has on
				var rows := func() -> Array: return inv._worn.values().map(func(w) -> String: return w[2].text)
				ok.call("all four places, with what is on them", rows.call() == ["Zardzewiały kord", "Łachmany wygnańca", "—", "—"])
				ok.call("…with the effect", inv._worn.weapon[3].text == "Broń · Obrażenia 6 · lekka" and inv._worn.ring[3].text == "Pierścień")
				ok.call("worn things are marked in the grid", inv._grid.marks.get("zardzewialy_kord") == "worn")
				State.add_item("kurtka_wrakarza", 1, true)
				State.add_item("pierscien_mgly", 1, true)
				inv._select(inv._ids.find("kurtka_wrakarza"))
				ok.call("a better jacket says how much better", inv._stats.text.contains("Ochrona 7 (+5)"))
				await _key(KEY_E)
				ok.call("put on: the row and Wit himself change", inv._worn.armor[2].text == "Kurtka wrakarza" and inv._wit.sprite_frames == Data.frames("wit_wrecker") and inv._totals.text.contains("Ochrona 7"))
				inv._select(inv._ids.find("topor_wrakarza"))
				ok.call("too heavy an axe: in red", inv._stats.get_theme_color("font_color") == UIKit.C_BAD)
				inv._show_slot("ring")
				ok.call("a click on an empty place opens its tab", inv._cat == 3 and inv._ids == ["pierscien_mgly"])
				inv._set_cat(0)
				ui.close_window()
				await t.create_timer(0.4).timeout
				# --- gear by key
				State.hero.str = 20
				State.set_quick(4, "topor_wrakarza")
				await _key(KEY_5)
				ok.call("5: the axe is in hand", State.is_equipped("topor_wrakarza"))
				await _key(KEY_5)
				ok.call("5 again does not disarm", State.is_equipped("topor_wrakarza"))
				# --- when it must not work
				State.hero.hp = 5
				State.quick[0] = "napar_z_mchu"
				ui.start_dialogue("ilma")
				await t.create_timer(0.2).timeout
				await _key(KEY_1)
				ok.call("not while talking", State.h("hp") == 5 and not ui._bar.visible)
				ui.dialogue._finish()
				await t.create_timer(0.4).timeout
				ui.open_window("journal")
				await _key(KEY_1)
				ok.call("not in a window", State.h("hp") == 5)
				ui.close_window()
				await t.create_timer(0.4).timeout
				# --- the pad
				var btn := func(b: int) -> void:
					for down in [true, false]:
						var e := InputEventJoypadButton.new()
						e.button_index = b as JoyButton
						e.pressed = down
						Input.parse_input_event(e)
				var at: Vector2 = player.global_position
				btn.call(JOY_BUTTON_DPAD_UP)
				await t.create_timer(0.2).timeout
				ok.call("pad: D-pad up drinks from place 1 and does not walk", State.h("hp") == 30 and player.global_position.distance_to(at) < 1.0)
				ok.call("…the bar shows arrows", ui._bar._cells[0][3].text == "↑")
				ui.open_window("inventory")
				await t.create_timer(0.1).timeout
				inv._select(inv._ids.find("pierscien_mgly"))
				btn.call(JOY_BUTTON_X)
				await t.create_timer(0.1).timeout
				ok.call("pad: X puts the chosen thing on the bar", State.quick.has("pierscien_mgly"))
				btn.call(JOY_BUTTON_X)
				await t.create_timer(0.1).timeout
				ok.call("…and takes it off", not State.quick.has("pierscien_mgly"))
				ui.close_window()
				# --- saved games
				var bar: Array = State.quick.duplicate()
				save_to("4")
				State.quick = ["", "", "", "", "", ""]
				load_slot("4")
				await t.create_timer(0.8).timeout
				ok.call("a saved game keeps the bar", State.quick == bar)
				var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(State.slot_path("4")))
				old.erase("quick")
				old.erase("quick_seen")
				State.write_json(State.slot_path("4"), old)
				load_slot("4")
				await t.create_timer(0.8).timeout
				ok.call("a save from before the bar: filled from what Wit carries", State.quick.has("suszona_ryba") and State.quick.has("napar_z_mchu") and State.quick.size() == 6)
				# --- the dead do not drink
				player = t.get_first_node_in_group("player")
				State.quick[0] = "napar_z_mchu"
				player.take_hit(9999, Vector2.RIGHT) if player.has_method("take_hit") else player.take_damage(9999, Vector2.RIGHT)
				await t.create_timer(0.3).timeout
				await _key(KEY_1)
				ok.call("the dead do not drink", State.h("hp") <= 0)
		"quicktest", "controls", "slots2", "pausemenu":
			# F5 / F9 with real key presses, what the autosave may and may not overwrite, loading after death
			var ok := func(name: String, cond: bool) -> void: print("SAVE %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui: Node = t.get_first_node_in_group("ui")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(State.save_dir))
			for f in DirAccess.get_files_at(State.save_dir):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(State.save_dir + "/" + f))
			ok.call("tests keep away from the player's saves", State.save_dir == "user://test_saves")
			ok.call("every game knows which playthrough it is", State.run_id != "")
			if scenario != "quicktest":
				for id in (State.SAVE_SLOTS if scenario == "slots2" else []):
					save_to(id, thumbnail())
					await t.create_timer(0.05).timeout
				ui.open_window("menu", "pause")
				ui.windows.menu._go({"slots2": "load", "controls": "controls"}.get(scenario, "main"))
				if scenario == "slots2":
					ok.call("ten saves: the list scrolls", ui.windows.menu._items.size() == 11)
					ui.windows.menu._sel = 8
					ui.windows.menu._refresh()
				await t.create_timer(0.4).timeout
			else:
				var cards := func() -> String:
					return " | ".join(t.get_first_node_in_group("ui")._notes.find_children("*", "Label", true, false).map(func(l) -> String: return l.text))
				await t.create_timer(0.8).timeout
				# --- F5, F9
				State.add_item("bursztyn", 500, true)
				var amber := State.count("bursztyn")
				var spot := player.global_position
				await _key(KEY_F5)
				await t.create_timer(0.1).timeout
				ok.call("F5 saves", not State.slot_info("quick").is_empty())
				ok.call("…and says so", cards.call().contains("gra zapisana"))
				ok.call("…with a picture", FileAccess.file_exists(State.slot_path("quick").replace(".json", ".png")))
				ok.call("…and leaves no half-written file", not FileAccess.file_exists(State.slot_path("quick") + ".new"))
				State.remove_item("bursztyn", 400)
				player.global_position += Vector2(120, 0)
				await _key(KEY_F9)
				await t.create_timer(0.8).timeout
				player = t.get_first_node_in_group("player")
				ui = t.get_first_node_in_group("ui")
				ok.call("F9 brings it back", State.count("bursztyn") == amber and player.global_position.distance_to(spot) < 4.0)
				ok.call("…and says so", cards.call().contains("Dzień 1"))
				# --- in windows
				DirAccess.remove_absolute(ProjectSettings.globalize_path(State.slot_path("quick")))
				ui.open_window("inventory")
				await _key(KEY_F5)
				ok.call("F5 works in the inventory", not State.slot_info("quick").is_empty())
				ui.close_window()
				DirAccess.remove_absolute(ProjectSettings.globalize_path(State.slot_path("quick")))
				ui.start_dialogue("ilma")
				await t.create_timer(0.2).timeout
				await _key(KEY_F5)
				ok.call("not in the middle of a talk", State.slot_info("quick").is_empty())
				ui.dialogue._finish()
				await t.create_timer(0.4).timeout
				await _key(KEY_ESCAPE)
				await t.create_timer(0.2).timeout
				ok.call("pause menu offers both", ui.current == "menu" and ["quicksave", "quickload"].all(func(a) -> bool:
					return ui.windows.menu._items.any(func(i) -> bool: return i.act == a and (i.on or a == "quickload"))))
				await _key(KEY_F5)
				await t.create_timer(0.2).timeout
				ok.call("F5 in the pause menu: saved, back in the game", ui.current == "" and not t.paused and not State.slot_info("quick").is_empty())
				ui.windows.menu.thumb = null
				ui.open_window("menu", "pause")
				await _key(KEY_F9)
				await t.create_timer(0.8).timeout
				player = t.get_first_node_in_group("player")
				ui = t.get_first_node_in_group("ui")
				ok.call("F9 in the pause menu loads", ui.current == "" and not t.paused)
				# --- the level being left must not act on the state just loaded
				State.quests["lad"] = {"state": "running", "entries": ["x"]}
				player.global_position = Vector2(6.0 * 32, 49.0 * 32)
				save_to("6")
				var w: Node = t.get_first_node_in_group("world")
				var bad := 0
				for i in 6:
					w = t.get_first_node_in_group("world")
					w.player.global_position = Vector2(12.0 * 32, 6.0 * 32)      # standing in Przystań, where "lad" ends…
					State.quests["lad"].state = "done"
					await t.process_frame
					w._mood_timer = 0.0
					load_slot("6")                                             # …loading a save where it still runs
					await t.process_frame
					await t.process_frame
					if State.quest_state("lad") != "running":
						bad += 1
					await t.create_timer(0.3).timeout
				ok.call("the old level does not play on with the loaded game", bad == 0)
				# --- autosave
				for f in DirAccess.get_files_at(State.save_dir):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(State.save_dir + "/" + f))
				test_autosave = true
				var run_a := State.run_id
				State.hero.level = 7
				go_to("karczma", "entrance")
				await t.create_timer(1.6).timeout
				ok.call("a door: autosave", not State.slot_info("auto").is_empty() and State.slot_info("auto2").is_empty())
				State.hero.level = 8
				go_to("world", "karczma_out")
				await t.create_timer(1.6).timeout
				ok.call("the next door keeps the one before", int(State.slot_info("auto").level) == 8 and int(State.slot_info("auto2").level) == 7)
				State.hero.level = 3
				save_to("2")
				State.hero.level = 8
				load_slot("2")
				await t.create_timer(1.6).timeout
				ok.call("loading an older save leaves the autosave alone", State.h("level") == 3 and int(State.slot_info("auto").level) == 8)
				load_slot("auto")
				await t.create_timer(1.0).timeout
				State.hero.level = 9
				save_to("quick")
				# --- a new game (R after death)
				player = t.get_first_node_in_group("player")
				player.take_damage(9999, Vector2.RIGHT) if player.has_method("take_damage") else player.take_hit(9999, Vector2.RIGHT)
				await t.create_timer(0.3).timeout
				ok.call("fallen", player.state == "dead")
				ok.call("nothing can be saved now", not can_save())
				await _key(KEY_R)
				await t.create_timer(2.0).timeout
				ok.call("R: a new game, another playthrough", State.h("level") == 1 and State.run_id != run_a)
				ok.call("its start is autosaved", String(State.slot_info("auto").run) == State.run_id and int(State.slot_info("auto").level) == 1)
				ok.call("the old game's autosave is kept as \"Poprzednia gra\"", String(State.slot_info("old").run) == run_a and int(State.slot_info("old").level) == 8)
				ok.call("its quick save is untouched", String(State.slot_info("quick").run) == run_a)
				# --- F9 and E stay in this game
				State.add_item("smola", 3, true)
				player = t.get_first_node_in_group("player")
				player.take_damage(9999, Vector2.RIGHT) if player.has_method("take_damage") else player.take_hit(9999, Vector2.RIGHT)
				await t.create_timer(0.3).timeout
				await _key(KEY_E)
				await t.create_timer(0.3).timeout
				ok.call("E right after falling does nothing yet", t.get_first_node_in_group("player").state == "dead")
				await t.create_timer(2.5).timeout
				await _key(KEY_E)
				await t.create_timer(0.8).timeout
				ok.call("then E loads this game's newest save", t.get_first_node_in_group("player").state != "dead" and State.h("level") == 1 and State.count("smola") == 0)
				await _key(KEY_F9)
				await t.create_timer(0.8).timeout
				ok.call("F9 without a quick save here: not the other game's", State.h("level") == 1 and State.run_id != run_a)
				await _key(KEY_F5)
				await t.create_timer(0.2).timeout
				ok.call("F5: the other game's newer quick save moves to \"Poprzednia gra\"", String(State.slot_info("quick").run) == State.run_id
						and String(State.slot_info("old").run) == run_a and int(State.slot_info("old").level) == 9)
				for i in 4:
					autosave()
				ok.call("however many autosaves follow, it stays", String(State.slot_info("old").run) == run_a and int(State.slot_info("old").level) == 9)
				# --- going back to the previous game
				var run_b := State.run_id
				load_slot("old")
				await t.create_timer(1.0).timeout
				ok.call("the previous game loads", State.run_id == run_a and State.h("level") == 9)
				State.hero.level = 10
				autosave()
				ok.call("now it is the other way round", int(State.slot_info("auto").level) == 10 and String(State.slot_info("old").run) == run_b)
				# --- chapters, damaged files
				State.hero.level = 11
				State.flags["chapter"] = 2
				await t.create_timer(1.6).timeout
				ok.call("a new chapter: autosave", int(State.slot_info("auto").level) == 11)
				var broken := FileAccess.open(State.slot_path("5"), FileAccess.WRITE)
				broken.store_string("{\"hero\": ")
				broken.close()
				ok.call("a damaged save counts as empty", State.slot_info("5").is_empty() and State.latest_slot() != "5")
				test_autosave = false
		"menutest", "title", "slots":
			var ok := func(name: String, cond: bool) -> void: print("MENU %s: %s" % ["OK  " if cond else "FAIL", name])
			var ui: Node = t.get_first_node_in_group("ui")
			var menu: Node = ui.windows.menu
			var acts := func() -> Array: return t.get_first_node_in_group("ui").windows.menu._items.map(func(i) -> String: return i.act)
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(State.save_dir))
			for f in DirAccess.get_files_at(State.save_dir):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(State.save_dir + "/" + f))
			if scenario == "menutest":
				ok.call("no saves yet: nothing to continue", State.latest_slot() == "")
				ui.open_window("menu", "title")
				await t.process_frame
				ok.call("title menu", menu.visible and acts.call() == ["continue", "new", "load_page", "settings", "controls", "credits", "quit"] and not menu._items[0].on)
				ok.call("game paused under the menu", t.paused)
				ui.close_window()
				# save into slot 3, change things, load it back
				player.global_position = Vector2(26.0 * 32, 44.0 * 32)
				await t.create_timer(0.6).timeout
				State.add_item("bursztyn", 77, true)
				var amber := State.count("bursztyn")
				var when := State.time
				var saved_at: Vector2 = player.global_position
				ok.call("saved into slot 3", Game.save_to("3", Game.thumbnail()))
				var info := State.slot_info("3")
				ok.call("slot describes the game", int(info.chapter) == 1 and int(info.level) == State.h("level") and String(info.place) != "" and String(info.saved_at) != "")
				ok.call("slot has a picture", FileAccess.file_exists(State.slot_path("3").replace(".json", ".png")))
				ok.call("latest = slot 3", State.latest_slot() == "3")
				State.remove_item("bursztyn", 50)
				State.time += 300.0
				Game.load_slot("3")
				await t.create_timer(1.0).timeout
				player = t.get_first_node_in_group("player")
				ok.call("loaded: amber and time back", State.count("bursztyn") == amber and absf(State.time - when) < 1.0)
				ok.call("loaded: same place", player.global_position.distance_to(saved_at) < 2.0)
				# Esc opens the pause menu, Esc closes it
				ui = t.get_first_node_in_group("ui")
				menu = ui.windows.menu
				var esc := InputEventAction.new()
				esc.action = "ui_cancel"
				esc.pressed = true
				Input.parse_input_event(esc)
				await t.process_frame
				await t.process_frame
				ok.call("Esc: pause menu", menu.visible and acts.call()[0] == "resume" and menu.thumb != null)
				menu._sel = acts.call().find("save_page")
				menu._activate()
				ok.call("save page lists six slots", menu._page == "save" and menu._items.size() == 7)
				menu._sel = 0
				menu._activate()
				ok.call("saved to slot 1 from the menu", not State.slot_info("1").is_empty())
				menu._go("load")
				ok.call("load page: the filled slots, newest first", menu._items.map(func(i) -> String: return i.slot) == ["1", "3", ""])
				menu._go("settings")
				var music := float(Game.settings.music)
				menu._sel = 0
				menu._adjust("music", -1)
				ok.call("music volume down", float(Game.settings.music) < music and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) < 0.0)
				Game.settings.music = music
				Game.apply_settings()
				menu._go("main")
				menu._sel = acts.call().find("ask_title")
				menu._activate()
				ok.call("asks before leaving to the title", menu._page == "confirm")
				menu._go("main")
				menu._sel = 0
				menu._activate()
				ok.call("back to the game", not menu.visible and not t.paused)
				# the ending's quick save / death: F9 loads the newest
				ok.call("Kontynuuj picks the newest save", State.latest_slot() == "1")
				ui.open_window("menu", "pause")
				menu._go("settings")
				ok.call("graphics settings: fullscreen, window size, pixels, vsync, fps", ["fullscreen", "window_scale", "pixel_perfect", "vsync", "show_fps"].all(func(a) -> bool: return acts.call().has(a)))
				menu._adjust("show_fps", 1)
				await t.process_frame
				ok.call("fps counter shows", ui._fps.visible and ui._fps.text.contains("kl./s"))
				menu._adjust("show_fps", 1)
				menu._adjust("pixel_perfect", 1)
				ok.call("non-integer scaling fills the screen", t.root.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_FRACTIONAL)
				menu._adjust("pixel_perfect", 1)
				menu._go("controls")
				ok.call("controls page", menu._title.text == "Sterowanie" and menu._items.size() == 1)
				ui.close_window()
				# F8: a bug report folder with text, picture, game state and log
				var dir: String = load("res://scripts/ui/report_view.gd").save_report("test zgłoszenia", Game.thumbnail())
				var files := DirAccess.get_files_at(dir) if dir != "" else PackedStringArray()
				ok.call("bug report written", files.has("opis.txt") and files.has("save.json") and files.has("ekran.png"))
				ok.call("report describes the moment", FileAccess.get_file_as_string(dir + "/opis.txt").contains("test zgłoszenia") and FileAccess.get_file_as_string(dir + "/opis.txt").contains(Game.version()))
				for f in files:
					DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + f))
				DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
				var f8 := InputEventAction.new()
				f8.action = "bug_report"
				f8.pressed = true
				Input.parse_input_event(f8)
				await t.process_frame
				await t.process_frame
				ok.call("F8 opens the report window", ui.current == "report")
				ui.close_window()
			else:
				player.global_position = Vector2(20.0 * 32, 12.0 * 32) if scenario == "title" else player.global_position
				player.get_node("Camera2D").reset_smoothing()
				await t.create_timer(0.6).timeout
				for id in ["auto", "2"]:
					Game.save_to(id, Game.thumbnail())
				Game.show_title = scenario == "title"
				ui.open_window("menu", "title" if scenario == "title" else "pause")
				if scenario == "slots":
					menu._go("load")
				await t.create_timer(0.4).timeout
		"royal":
			State.set_flag("chapter", 2)
			State.time = 1440.0 + 17.4 * 60.0
			State.time_skipped.emit()
			t.get_first_node_in_group("world")._apply_chapter()
			player.global_position = Vector2(42.0 * 32, 43.6 * 32)
			player.get_node("Camera2D").reset_smoothing()
			await t.create_timer(5.0).timeout
		"combo":
			var enemy := t.get_first_node_in_group("enemies") as Node2D
			player.global_position = enemy.global_position + Vector2(-22, 0)
			player.facing = "right"
			await _tap("attack")
			await t.create_timer(0.32).timeout
			await _tap("attack")
			await t.create_timer(0.15).timeout
		_:
			Input.action_press("move_right")
			await t.create_timer(1.0).timeout
	if DisplayServer.get_name() != "headless":          # no window (tests run with --headless): no picture
		get_viewport().get_texture().get_image().save_png(path)
	t.quit()
