class_name Fx
extends RefCounted
## Small visual effects: floating combat text.

const FONT := UIKit.FONT


static func text(parent: Node, pos: Vector2, s: String, color: Color, big: bool = false, slow: bool = false) -> void:
	if parent == null:
		return
	var holder := Node2D.new()
	holder.z_index = 100
	holder.position = pos
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", 16 if big else 13)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.1))
	l.add_theme_constant_override("outline_size", 3)
	l.position = Vector2(-50, -10)
	l.size = Vector2(100, 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(l)
	parent.add_child(holder)
	var t := holder.create_tween()
	t.set_parallel(true)
	var rise := 1.6 if slow else 0.7          # a reward stays long enough to be read
	t.tween_property(holder, "position:y", pos.y - (26 if slow else 18), rise).set_ease(Tween.EASE_OUT)
	t.tween_property(holder, "modulate:a", 0.0, 0.4).set_delay(rise - 0.4)
	t.chain().tween_callback(holder.queue_free)
