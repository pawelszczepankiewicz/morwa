extends Control
## Wit's map: only what he has seen. No quest markers – just the island, the places he named, and himself.

const PAPER := Color8(232, 220, 186)
const MINI := 2                     # minimap pixels per tile
const CELL := 4                     # tiles per explored cell

var ui: Node
var _map: TextureRect
var _me: ColorRect
var _labels: Control
var _info: Label


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	var p := UIKit.panel(self, Rect2(72, 6, 336, 258))
	UIKit.label(p, "Mapa Morwy – szkic Wita", Rect2(10, 4, 316, 14), UIKit.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_map = TextureRect.new()
	_map.position = Vector2(8, 20)
	_map.size = Vector2(320, 224)
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.add_child(_map)
	_labels = Control.new()
	_labels.position = _map.position
	p.add_child(_labels)
	_me = ColorRect.new()
	_me.color = Color("c23a3a")
	_me.size = Vector2(4, 4)
	_map.add_child(_me)
	_info = UIKit.label(p, "", Rect2(10, 242, 316, 14), UIKit.C_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func open(_arg: Variant) -> void:
	var img: Image = load("res://assets/ui/minimap.png").get_image()
	img.convert(Image.FORMAT_RGBA8)
	var ex: Dictionary = State.world.get("explored", {})
	var cell_px := CELL * MINI
	for cy in int(ceil(img.get_height() / float(cell_px))):
		for cx in int(ceil(img.get_width() / float(cell_px))):
			if ex.has("%d,%d" % [cx, cy]):
				continue
			for y in range(cy * cell_px, mini((cy + 1) * cell_px, img.get_height())):
				for x in range(cx * cell_px, mini((cx + 1) * cell_px, img.get_width())):
					img.set_pixel(x, y, PAPER.darkened(0.03 * ((x * 7 + y * 13) % 3)))
	_map.texture = ImageTexture.create_from_image(img)
	for c in _labels.get_children():
		c.queue_free()
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/map.json"))
	var mr: Dictionary = State.world.get("mapped_regions", {})
	for r in map.get("regions", []):
		if mr.has(r.name):
			var center := Vector2(r.rect[0] + r.rect[2] / 2.0, r.rect[1] + r.rect[3] / 2.0) / 32.0 * MINI * 2.0
			var lx := clampf(center.x - 60.0, 0.0, 320.0 - 120.0)
			var l := UIKit.label(_labels, r.name, Rect2(lx, center.y - 7, 120, 14), Color("4a3524"), HORIZONTAL_ALIGNMENT_CENTER)
			l.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.25))
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var world := get_tree().get_first_node_in_group("world")
	if player and world and not world.interior:
		_me.visible = true
		_me.position = player.global_position / 32.0 * MINI * 2.0 - Vector2(2, 2)
		_info.text = "%d krain na mapie   ·   %s" % [mr.size(), UIKit.k("M / Esc: zamknij", "B: zamknij")]
	else:
		_me.visible = false
		_info.text = "Jesteś pod dachem: %s   ·   %s" % [world.level_name if world else "", UIKit.k("M / Esc: zamknij", "B: zamknij")]
