extends CharacterBody2D
## Hero (Wit): movement, timed combo attacks, block, dodge, interaction.
## Stats, equipment and HP live in the State autoload.

signal died

const SPEED := 88.0                  # walking (was 72: a bit quicker to cross the island)
const BLOCK_SPEED := 22.0
const ATTACK_RANGE := 30.0
const HIT_FRAME := 3
const DODGE_SPEED := 170.0
const INTERACT_RANGE := 30.0
const PARRY := 0.22                  # a block raised this shortly before the blow throws the attacker off balance
## Per one-handed talent tier: [max combo, animation speed, combo window start (0..1 of anim), crit chance, swings]
## Skill is visible: a novice hacks with slow overhead chops, a master flows through slashes and thrusts.
const TIERS := [
	[2, 0.85, 0.6, 0.0, ["attack3", "attack3"]],
	[3, 1.1, 0.45, 0.1, ["attack1", "attack2", "attack3"]],
	[4, 1.3, 0.35, 0.2, ["attack1", "attack2", "attack4", "attack3"]],
]

var facing := "down"
var state := "move"          # move, block, attack, dodge, hit, busy, dead
var combo := 0
var _queued := false
var _broken := false
var _landed := false
var _invulnerable := 0.0
var _dodge_cooldown := 0.0
var _stuck := 0.0            # pushing against something and not moving
var _block_t := 0.0          # how long the guard has been up
var _block_rest := 0.0       # …and how long ago it went down (hammering the key is no parry)
var _look := ""
var wading := false          # set by the world while standing in high-tide water
var weapon_out := false      # sword in hand (X) – people in camps do not like that

@onready var sprite: AnimatedSprite2D = $Sprite


func _ready() -> void:
	add_to_group("player")
	if State.pending_position != null:
		global_position = State.pending_position
		State.pending_position = null
	State.changed.connect(_refresh_look)
	_refresh_look()
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	_play("idle")


func _refresh_look() -> void:
	var look := State.look()
	if look == _look:
		return
	_look = look
	var anim := sprite.animation
	var frame := sprite.frame
	sprite.sprite_frames = Data.frames(look)
	sprite.offset = Data.frame_offset(look)
	if sprite.sprite_frames.has_animation(anim):
		sprite.play(anim)
		sprite.frame = frame


func _ui_blocking() -> bool:
	var ui := get_tree().get_first_node_in_group("ui")
	return ui != null and ui.is_blocking()


func _physics_process(delta: float) -> void:
	_invulnerable = maxf(0.0, _invulnerable - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	if state == "block":
		_block_t += delta
		_block_rest = 0.0
	else:
		_block_rest += delta
		_block_t = 0.0 if _block_rest > 0.3 else PARRY
	match state:
		"move", "block":
			if _ui_blocking():
				velocity = Vector2.ZERO
				state = "move"
				_play("idle")
				return
			var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
			if Input.is_action_pressed("block"):
				state = "block"
				velocity = input * BLOCK_SPEED
				_play("block")
			else:
				state = "move"
				velocity = input * SPEED * (0.55 if wading else 1.0)
				facing = Dirs.dir_name(input, facing)
				_play("walk" if input != Vector2.ZERO else "idle")
				sprite.speed_scale = 1.2 if input != Vector2.ZERO and not wading else 1.0   # feet keep up with the faster pace
			move_and_slide()
			_squeeze_past(input, delta)
			if Input.is_action_just_pressed("draw"):
				weapon_out = not weapon_out
				Audio.sfx("swing", 0.05, -12.0)
				_play("idle")
			if Input.is_action_just_pressed("attack"):
				weapon_out = true
				_start_attack(1)
			elif Input.is_action_just_pressed("dodge") and _dodge_cooldown == 0.0:
				_start_dodge()
			elif Input.is_action_just_pressed("interact") and state == "move":
				var target := nearest_interactable()
				if target:
					facing = Dirs.dir_name(target.global_position - global_position, facing)
					_play("idle")
					target.interact(self)
		"attack":
			if Input.is_action_just_pressed("attack"):
				_combo_input()
			velocity = velocity.move_toward(Vector2.ZERO, 300.0 * delta)
			move_and_slide()
		"dodge", "hit":
			velocity = velocity.move_toward(Vector2.ZERO, 500.0 * delta)
			move_and_slide()


## Somebody sits or stands so that Wit cannot move (wedged between a person and a fire, a doorway): after a moment of
## pushing he squeezes past them. (People do the same with him.)
func _squeeze_past(input: Vector2, delta: float) -> void:
	_stuck = _stuck + delta if input != Vector2.ZERO and get_real_velocity().length() < 3.0 else 0.0
	if _stuck < 0.4:
		return
	_stuck = 0.0
	for n in get_tree().get_nodes_in_group("npcs"):
		if n.present and n.global_position.distance_to(global_position) < 26.0:
			add_collision_exception_with(n)
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				if is_instance_valid(self) and is_instance_valid(n):
					remove_collision_exception_with(n))


# ------------------------------------------------------------- combat
func _tier() -> Array:
	return TIERS[clampi(State.talent(), 0, TIERS.size() - 1)]


func _start_attack(n: int) -> void:
	state = "attack"
	combo = n
	_queued = false
	_broken = false
	_landed = false
	sprite.speed_scale = _tier()[1]
	velocity = Dirs.dir_vector(facing) * 45.0      # small step into the swing
	Audio.sfx("swing", 0.12)
	var swings: Array = _tier()[4]
	sprite.play("%s_%s" % [swings[(n - 1) % swings.size()], facing])


func _anim_progress() -> float:
	var count := sprite.sprite_frames.get_frame_count(sprite.animation)
	return (sprite.frame + sprite.frame_progress) / float(count)


## Pressing attack during a swing: in the window -> next hit of the combo, too early -> combo breaks.
func _combo_input() -> void:
	if _queued or _broken or combo >= int(_tier()[0]):
		return
	if _anim_progress() >= float(_tier()[2]):
		_queued = true
	else:
		_broken = true
		Fx.text(get_parent(), global_position + Vector2(0, -50), "za wcześnie", Color(0.7, 0.7, 0.75))


func _on_frame_changed() -> void:
	if state != "attack" or _landed or sprite.frame < HIT_FRAME:
		return
	_landed = true
	var dir := Dirs.dir_vector(facing)
	var targets: Array = get_tree().get_nodes_in_group("enemies")
	for n in get_tree().get_nodes_in_group("npcs"):
		if n.present and n.act != "knocked":
			targets.append(n)
	targets.sort_custom(func(a, b) -> bool: return a.global_position.distance_squared_to(global_position) < b.global_position.distance_squared_to(global_position))
	var struck := 0                                  # the nearest takes the blow, one more behind it half of it
	for enemy in targets:
		if struck >= 2:
			break
		var to_enemy: Vector2 = enemy.global_position - global_position
		if to_enemy.length() < ATTACK_RANGE and (to_enemy.length() < 12.0 or to_enemy.normalized().dot(dir) > 0.25):
			var dmg := State.melee_damage()
			var crit := randf() < State.crit_chance()
			if crit:
				dmg = int(dmg * 1.5)
			struck += 1
			enemy.take_hit(dmg if struck == 1 else dmg / 2, to_enemy.normalized(), crit)


func _start_dodge() -> void:
	state = "dodge"
	_dodge_cooldown = State.dodge_rest()
	_invulnerable = 0.3
	sprite.speed_scale = 1.0
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = (input.normalized() if input != Vector2.ZERO else -Dirs.dir_vector(facing)) * DODGE_SPEED      # where Wit is going, else back
	Audio.sfx("dodge")
	sprite.play("dodge_" + facing)


func _on_animation_finished() -> void:
	match state:
		"attack":
			if _queued and combo < int(_tier()[0]):
				_start_attack(combo + 1)
			else:
				_end_action()
		"dodge", "hit", "busy":
			_end_action()
		"dead":
			died.emit()


func _end_action() -> void:
	state = "move"
	combo = 0
	sprite.speed_scale = 1.0
	_play("idle")


## from_dir: direction from the attacker towards the hero. People (nonlethal) knock you out instead of killing.
## heavy: a blow that cannot be stopped with a sword (the stone guardian) – only dodged.
func take_hit(raw: int, from_dir: Vector2, nonlethal: bool = false, attacker: Node = null, heavy: bool = false) -> void:
	if state == "dead" or state == "knocked":
		return
	if _invulnerable > 0.0:
		if state == "dodge":
			Fx.text(get_parent(), global_position + Vector2(0, -50), "unik", Color(0.75, 0.85, 1.0))
		return
	var dmg := maxi(1, roundi(raw * State.through(State.protection())))
	var blocked := not heavy and state == "block" and from_dir.dot(Dirs.dir_vector(facing)) < -0.2
	if blocked and _block_t < PARRY:
		Audio.sfx("block")
		Fx.text(get_parent(), global_position + Vector2(0, -50), "parada!", Color("f2d16b"), true)
		_invulnerable = 0.3
		if attacker and attacker.has_method("parried"):
			attacker.parried()
		return
	if blocked:
		dmg = maxi(1, int(round(dmg * 0.25)))
	if nonlethal and State.h("hp") - dmg <= 0:
		dmg = State.h("hp") - 1
		State.damage_hero(dmg)
		_knock_out()
		return
	State.damage_hero(dmg)
	Audio.sfx("block" if blocked else "hit")
	Fx.text(get_parent(), global_position + Vector2(0, -50), ("blok %d" if blocked else "%d") % dmg,
			Color(0.75, 0.75, 0.8) if blocked else Color(1.0, 0.4, 0.35))
	_invulnerable = 0.45
	if State.h("hp") <= 0:
		_die()
		return
	if blocked:
		velocity = from_dir * 60.0
		move_and_slide()
		return
	state = "hit"
	sprite.speed_scale = 1.0
	velocity = from_dir * 140.0
	sprite.play("hit_" + facing)
	var t := create_tween()
	sprite.modulate = Color(1.0, 0.35, 0.35)
	t.tween_property(sprite, "modulate", Color.WHITE, 0.3)


func _knock_out() -> void:
	state = "knocked"
	velocity = Vector2.ZERO
	sprite.speed_scale = 1.0
	sprite.play("death_" + facing)
	Audio.sfx("hit")
	get_tree().get_first_node_in_group("world").player_knocked_out()
	await get_tree().create_timer(2.5).timeout
	state = "move"
	_invulnerable = 1.5
	_play("idle")


func _die() -> void:
	state = "dead"
	velocity = Vector2.ZERO
	sprite.speed_scale = 1.0
	$Collision.set_deferred("disabled", true)
	sprite.play("death_" + facing)


# ------------------------------------------------------------- interaction
func nearest_interactable() -> Node2D:
	var best: Node2D = null
	var best_d := INTERACT_RANGE
	for n in get_tree().get_nodes_in_group("interactables"):
		if not n.can_interact():
			continue
		var d: float = n.global_position.distance_to(global_position)
		if d < best_d:
			best = n
			best_d = d
	return best


## Crafting at a station: work animation for a while, then the result.
func do_work(seconds: float, done: Callable) -> void:
	state = "busy"
	velocity = Vector2.ZERO
	if sprite.sprite_frames.has_animation("work_" + facing):
		sprite.play("work_" + facing)
	Audio.sfx("fire_rest", 0.2, -10.0)
	await get_tree().create_timer(seconds).timeout
	done.call()
	_end_action()


## Called by pickups/corpses: short "bend down" animation.
func play_pickup() -> void:
	state = "busy"
	velocity = Vector2.ZERO
	sprite.play("pickup_" + facing)


func _play(anim: String) -> void:
	if not weapon_out and anim in ["idle", "walk"] and sprite.sprite_frames.has_animation(anim + "_u_" + facing):
		anim += "_u"
	var full := anim + "_" + facing
	if sprite.animation != full or not sprite.is_playing():
		sprite.play(full)
