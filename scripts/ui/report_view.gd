extends Control
## F8: a bug report for beta testers. One line of description, then a folder in user://bug_reports/ with
## the description, system info, a screenshot, the exact game state (save.json) and the game log.
## The folder opens by itself – the tester only has to send it.

var ui: Node
var shot: Image                       # the screen before this window covered it
var _edit: LineEdit
var _info: Label


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	UIKit.cover(self, Color(0.03, 0.04, 0.07, 0.8))
	var p := UIKit.panel(self, Rect2(40, 60, 400, 140))
	UIKit.label(p, "Zgłoś błąd", Rect2(10, 6, 380, 14), UIKit.C_GOLD)
	UIKit.label(p, "Co się stało? Jedno zdanie wystarczy (można zostawić puste).", Rect2(10, 26, 380, 14), UIKit.C_DIM)
	_edit = LineEdit.new()
	_edit.position = Vector2(10, 46)
	_edit.size = Vector2(380, 22)
	_edit.max_length = 300
	_edit.placeholder_text = "np. Kamień nie chce ze mną rozmawiać po zmroku"
	_edit.text_submitted.connect(func(_t: String) -> void: _save())
	p.add_child(_edit)
	_info = UIKit.label(p, "", Rect2(10, 76, 380, 40), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	UIKit.label(p, "Enter: zapisz zgłoszenie   ·   Esc: anuluj", Rect2(10, 120, 380, 14), UIKit.C_DIM)


func open(_arg: Variant) -> void:
	_edit.text = ""
	_info.text = "Do zgłoszenia trafi zrzut ekranu, stan gry i dziennik zdarzeń. Nic więcej."
	_edit.grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		ui.close_window()


func _save() -> void:
	var dir := save_report(_edit.text, shot)
	ui.close_window()
	if dir == "":
		State.notify.emit("Nie udało się zapisać zgłoszenia.", State.C_BAD)
		return
	State.notify.emit("Zgłoszenie zapisane – wyślij nam folder, który się otworzył.", State.C_GOOD)
	if not Game.testing:
		OS.shell_open(ProjectSettings.globalize_path(dir))


## Writes the report folder and returns its user:// path ("" on failure).
static func save_report(text: String, image: Image) -> String:
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var dir := "user://%s/%s" % ["test_bug_reports" if Game.testing else "bug_reports", stamp]
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK:
		return ""
	var tree := Engine.get_main_loop() as SceneTree
	var player := tree.get_first_node_in_group("player") as Node2D
	var world := tree.get_first_node_in_group("world")
	var pos: Vector2 = player.global_position if player else Vector2.ZERO
	var running: PackedStringArray = []
	for q in State.quests:
		if State.quests[q].state == "running":
			running.append(Data.quests.get(q, {}).get("title", q))
	var lines := PackedStringArray([
		"Opis: " + (text if text.strip_edges() != "" else "(brak)"),
		"",
		"Morwa " + Game.version(),
		"System: %s %s  ·  %s" % [OS.get_name(), OS.get_version(), OS.get_processor_name()],
		"Grafika: %s  ·  okno %s  ·  ustawienia %s" % [RenderingServer.get_video_adapter_name(), str(DisplayServer.window_get_size()), JSON.stringify(Game.settings)],
		"Zgłoszono: " + Time.get_datetime_string_from_system(false, true),
		"",
		"Miejsce: %s  ·  pozycja %s (kafelki %s)" % [State.scene, str(pos.round()), str((pos / 32.0).snapped(Vector2(0.1, 0.1)))],
		"Region: %s" % (world.level_name if world and world.interior else (world._region if world else "?")),
		"Czas gry: %s  ·  rozdział %d  ·  poziom %d  ·  frakcja: %s" % [State.clock_text(), State.chapter(), State.h("level"), State.faction],
		"Życie: %d / %d" % [State.h("hp"), State.h("hp_max")],
		"Zadania w toku: " + ", ".join(running),
	])
	var f := FileAccess.open(dir + "/opis.txt", FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string("\n".join(lines) + "\n")
	f.close()
	State.write_json(dir + "/save.json", State.snapshot(pos))
	if image != null:
		image.save_png(dir + "/ekran.png")
	var log_path := "user://logs/godot.log"
	if FileAccess.file_exists(log_path):
		var lf := FileAccess.open(dir + "/godot.log", FileAccess.WRITE)
		if lf:
			lf.store_string(FileAccess.get_file_as_string(log_path))
			lf.close()
	return dir
