extends StaticBody2D
## Campfire: animated flame, flickering light, rest until morning/noon/evening/midnight (E).

const FLAME := preload("res://assets/sprites/fx/flame.png")

@export var anchor := Vector2.ZERO
@export var base_texture: Texture2D

var _t := 0.0

@onready var sprite: Sprite2D = $Sprite
@onready var flame: AnimatedSprite2D = $Flame
@onready var light: PointLight2D = $Light


func _ready() -> void:
	add_to_group("interactables")
	sprite.texture = base_texture
	sprite.centered = false
	sprite.offset = -anchor
	var sf := SpriteFrames.new()
	sf.set_animation_speed("default", 9)
	for i in 4:
		var at := AtlasTexture.new()
		at.atlas = FLAME
		at.region = Rect2(i * 16, 0, 16, 22)
		sf.add_frame("default", at)
	flame.sprite_frames = sf
	flame.play("default")


func _process(delta: float) -> void:
	_t += delta
	var night: float = get_tree().get_first_node_in_group("world").night_factor if get_tree().get_first_node_in_group("world") else 0.0
	light.energy = (0.25 + 0.75 * night) * (0.9 + 0.1 * sin(_t * 11.0) + 0.05 * sin(_t * 23.0))


func can_interact() -> bool:
	return true


func prompt() -> String:
	return "Odpocznij przy ognisku"


func interact(_player: Node) -> void:
	var ui := get_tree().get_first_node_in_group("ui")
	if ui:
		ui.start_dialogue("ognisko")
