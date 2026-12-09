extends StaticBody2D
## Street lantern: glows only at night.

@export var anchor := Vector2.ZERO
@export var base_texture: Texture2D

var _t := randf() * 10.0

@onready var sprite: Sprite2D = $Sprite
@onready var light: PointLight2D = $Light


func _ready() -> void:
	sprite.texture = base_texture
	sprite.centered = false
	sprite.offset = -anchor


func _process(delta: float) -> void:
	_t += delta
	var world := get_tree().get_first_node_in_group("world")
	var night: float = world.night_factor if world else 0.0
	light.energy = night * 1.1 * (0.95 + 0.05 * sin(_t * 7.0))
	light.visible = night > 0.02
