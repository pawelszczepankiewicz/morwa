extends Node2D
## Seagull on the beach: pecks around, takes off screaming when you come close, comes back later.

const STRIP := preload("res://assets/sprites/fx/seagull.png")

var home := Vector2.ZERO
var _state := "sit"
var _t := 0.0
var _vel := Vector2.ZERO
var _away := 0.0

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shadow: Sprite2D = $Shadow


func _ready() -> void:
	home = position
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for anim in [["sit", [0, 1, 0, 0], 3], ["fly", [2, 3, 4, 5], 10]]:
		sf.add_animation(anim[0])
		sf.set_animation_speed(anim[0], anim[2])
		for f in anim[1]:
			var at := AtlasTexture.new()
			at.atlas = STRIP
			at.region = Rect2(f * 16, 0, 16, 12)
			sf.add_frame(anim[0], at)
	sprite.sprite_frames = sf
	sprite.flip_h = randf() < 0.5
	sprite.play("sit")
	sprite.frame = randi() % 4
	shadow.visible = false


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	match _state:
		"sit":
			if player and player.global_position.distance_to(global_position) < 56.0:
				_take_off(player.global_position)
		"fly":
			_t += delta
			_vel.y -= 14.0 * delta
			position += _vel * delta
			sprite.position.y = -6.0 - _t * 22.0          # climbing: sprite rises above its shadow
			shadow.modulate.a = maxf(0.0, 0.5 - _t * 0.15)
			if _t > 4.0:
				_state = "away"
				visible = false
				_away = randf_range(40.0, 90.0)
		"away":
			_away -= delta
			if _away <= 0.0 and (player == null or player.global_position.distance_to(home) > 220.0):
				position = home
				sprite.position.y = -6.0
				visible = true
				shadow.visible = false
				_state = "sit"
				sprite.play("sit")


func _take_off(from: Vector2) -> void:
	_state = "fly"
	_t = 0.0
	var dir := (global_position - from).normalized().rotated(randf_range(-0.5, 0.5))
	_vel = dir * randf_range(70.0, 95.0)
	sprite.flip_h = _vel.x < 0.0
	sprite.play("fly")
	shadow.visible = true
	Audio.sfx("mewa", 0.2, -10.0)
