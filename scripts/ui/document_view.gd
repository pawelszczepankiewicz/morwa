extends Control
## Reading letters, notes and books. Reading may trigger actions once (e.g. start a quest).

var ui: Node
var _title: Label
var _text: Label


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.86, 0.79, 0.62)
	bg.position = Vector2(64, 8)
	bg.size = Vector2(352, 254)
	add_child(bg)
	var border := ReferenceRect.new()
	border.border_color = Color(0.36, 0.26, 0.16)
	border.border_width = 2
	border.editor_only = false
	border.position = Vector2(68, 12)
	border.size = Vector2(344, 246)
	add_child(border)
	_title = UIKit.label(self, "", Rect2(80, 20, 320, 16), Color(0.35, 0.12, 0.08), HORIZONTAL_ALIGNMENT_CENTER)
	_text = UIKit.label(self, "", Rect2(80, 40, 320, 196), Color(0.2, 0.14, 0.1), HORIZONTAL_ALIGNMENT_LEFT, true)
	for l in [_title, _text]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	UIKit.hint(self, "E / Esc: zamknij", "A / B: zamknij", Rect2(80, 240, 320, 14), Color(0.45, 0.36, 0.26), HORIZONTAL_ALIGNMENT_CENTER) \
		.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))


func open(item_id: Variant) -> void:
	var read: Dictionary = Data.item(item_id).get("read", {})
	_title.text = read.get("title", "")
	_text.text = read.get("text", "")
	if not State.flag("read_" + item_id):
		State.set_flag("read_" + item_id)
		State.run(read.get("do", []))


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and (event.physical_keycode == KEY_E or event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		ui.close_window()
