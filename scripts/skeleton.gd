extends CharacterBody2D
## A creature of the island (data/enemies.json): the drowned hunt, rock crabs guard their patch of sand.
## Some are out only at low tide or only at night. Defeated, the body stays and can be searched (E).

signal defeated

const WALK_SPEED := 24.0
const CHASE_SPEED := 40.0
const SIGHT := 120.0
const ATTACK_RANGE := 22.0
const HIT_FRAME := 3

@export var enemy_type := "topielec"
@export var loot_extra := {}          # quest items carried by this particular one
@export var tag := ""                 # group for quests, e.g. "przystan"
@export var aggressive := false       # hunts the player from far away (attacks on the tower)

var stats: Dictionary
var hp := 1
var facing := "down"
var state := "idle"           # idle, wander, chase, attack, hit, dead
var home := Vector2.ZERO
var _think := 0.0
var _cooldown := 0.0
var _attack_landed := false
var angry := false            # territorial creatures: provoked (attacked or the warning was ignored)
var _warn := 0.0
var _poise := 0               # blows taken since the last stagger: the strong ones are not stopped by every hit
var _steady := 0.0            # just staggered: for a moment no blow stops it again
var _open := 0.0              # thrown off balance (parried): cannot act, every blow is critical
var _guard := 0.0             # shield-bearers: > 0 guard up, < 0 guard down (counts down, then flips)
var _wind := 0.0              # drawing back for a blow
var _move := ""               # which blow it draws back for: "", charge, slam, shoot
var _rush := Vector2.ZERO
var _side := 1.0              # which way it circles
var _ring: Node2D             # the ground a slam is going to hit
var _out := true              # active right now (tide / time of day)

@onready var sprite: AnimatedSprite2D = $Sprite


func _ready() -> void:
	stats = Data.enemies[enemy_type]
	hp = max_hp()
	_side = [-1.0, 1.0].pick_random()
	sprite.sprite_frames = Data.frames(stats.get("frames", "skeleton"))
	sprite.offset = Data.frame_offset(stats.get("frames", "skeleton"))
	if stats.has("tint"):
		modulate = Color(stats.tint)
	home = global_position
	_think = randf_range(0.5, 2.0)
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	if State.world.dead.has(name) and tag not in ["obrona", "fala"] \
			and not State.came_back(name, float(stats.get("returns", 0))):       # attack waves come back whole
		if State.world.looted.has(name):
			queue_free()
			return
		_become_corpse(true)
		return
	add_to_group("enemies")
	sprite.frame = randi() % 4
	_play("idle")
	_out = _is_active()
	_set_out(_out)


## Crabs come out at low tide, some drowned only at night.
func _is_active() -> bool:
	var a: String = stats.get("active", "always")
	if a.begins_with("flag:"):                       # the stone guardian: wakes when iron comes near the Heart
		return State.flag(a.substr(5))
	match a:
		"low_tide": return State.low_tide()
		"night": return State.is_night()
		"chapter2": return State.chapter() >= 2
		"chapter2_night": return State.chapter() >= 2 and State.is_night()
	return true


func _set_out(v: bool) -> void:
	_out = v
	var statue: bool = stats.get("statue", false)     # asleep it still stands there, as stone
	visible = v or statue
	collision_layer = 1 if v or statue else 0
	collision_mask = 1 if v or statue else 0
	if statue:
		sprite.modulate = Color.WHITE if v else Color(0.72, 0.74, 0.8)
		if v:
			sprite.play()
		else:
			sprite.pause()
	if v:
		global_position = home
		hp = max_hp()
		state = "idle"
		angry = false


func display_name() -> String:
	return stats.name


func max_hp() -> int:
	return roundi(float(stats.hp) * float(Game.difficulty()[2]))


func damage() -> int:
	return roundi(float(stats.damage) * float(Game.difficulty()[1]))


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_steady = maxf(0.0, _steady - delta)
	if state == "dead":
		return
	if state == "yield":
		_after_yield()
		return
	if state == "attack":                                  # a step into the blow
		velocity = velocity.move_toward(Vector2.ZERO, 260.0 * delta)
		move_and_slide()
		return
	if _special(delta):
		return
	var active := _is_active()
	if active != _out and state not in ["chase", "hit"]:
		_set_out(active)           # walks out of the sea / burrows back in
	if not _out:
		return
	if state == "hit":
		velocity = velocity.move_toward(Vector2.ZERO, 400.0 * delta)
		move_and_slide()
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D
	var to_player := Vector2.INF
	if player and player.state != "dead":
		to_player = player.global_position - global_position

	var dist := to_player.length()
	_update_guard(delta, dist)
	if dist < 190.0 and (state == "chase" or aggressive) and _cooldown == 0.0 and _choose_special(dist, to_player):
		return
	if dist < float(stats.get("reach", ATTACK_RANGE)):
		facing = Dirs.dir_name(to_player, facing)
		if _cooldown == 0.0:
			velocity = Vector2.ZERO
			_draw_back("", float(stats.get("windup", 0.1)), to_player)
		else:                                              # between blows it does not stand and wait: it walks around Wit
			velocity = to_player.normalized().orthogonal() * _side * 24.0
			if dist < 15.0:
				velocity -= to_player.normalized() * 14.0
			_play("walk")
			move_and_slide()
			if get_slide_collision_count() > 0:
				_side = -_side
		return
	if stats.has("shoot") and state == "chase" and dist < 80.0:     # a crossbowman backs away
		velocity = -to_player.normalized() * float(stats.get("speed", CHASE_SPEED)) * 0.8
		facing = Dirs.dir_name(to_player, facing)
		_play("walk")
		move_and_slide()
		return
	var territorial: bool = stats.get("behavior", "hunter") == "territorial"
	var sight: float = float(stats.get("sight", SIGHT)) * (1.3 if State.is_night() and not territorial else 1.0)
	var speed: float = float(stats.get("speed", CHASE_SPEED))
	if territorial and not angry:
		# warn first (claws up, clicking); attack only if the warning is ignored
		if to_player.length() < sight:
			velocity = Vector2.ZERO
			facing = Dirs.dir_name(to_player, facing)
			if _warn == 0.0:
				Fx.text(get_parent(), global_position + Vector2(0, -30), "klik-klak!", Color("f0b080"))
			_warn += delta
			_play("warn")
			if _warn > 1.6 and to_player.length() < sight * 0.75:
				_provoke()
			return
		_warn = 0.0
	if territorial and angry and global_position.distance_to(home) > 170.0:
		angry = false                               # does not leave its patch of beach for long
	if to_player != Vector2.INF and (aggressive or (to_player.length() < sight and (not territorial or angry))):
		if state != "chase" and not territorial:
			_rouse()
		state = "chase"
		velocity = to_player.normalized() * speed
	else:
		_think -= delta
		if _think <= 0.0:
			_think = randf_range(1.2, 3.0)
			if state == "wander" or randf() < 0.4:
				state = "idle"
				velocity = Vector2.ZERO
			else:
				state = "wander"
				var target := home + Vector2(randf_range(-40, 40), randf_range(-30, 30))
				velocity = (target - global_position).normalized() * WALK_SPEED
		elif state == "chase":
			state = "idle"
			velocity = Vector2.ZERO
	if velocity.length() > 1.0:
		facing = Dirs.dir_name(velocity, facing)
		_play("walk")
	else:
		_play("idle")
	move_and_slide()


# ------------------------------------------------------------ how they fight
## Shield-bearers hold their guard up most of the time; it drops for a moment after their own blow.
func _update_guard(delta: float, dist: float) -> void:
	if not stats.get("guard", false):
		return
	if dist > 90.0:
		_guard = 0.0
	elif _guard == 0.0:
		_guard = 1.1
	else:
		var up := _guard > 0.0
		_guard = move_toward(_guard, 0.0, delta)
		if _guard == 0.0:
			_guard = -0.7 if up else 1.1
	sprite.self_modulate = Color(0.82, 0.92, 1.25) if _guard > 0.0 else Color.WHITE


## Draw back before the blow: the moment to dodge, or to raise the guard for a parry.
func _draw_back(move: String, secs: float, to_player: Vector2) -> void:
	state = "windup"
	_move = move
	_wind = secs * randf_range(0.85, 1.25)
	_rush = to_player.normalized()
	velocity = Vector2.ZERO
	facing = Dirs.dir_name(to_player, facing)
	_play("idle")
	_show_target()
	if secs >= 0.3:
		Fx.text(get_parent(), global_position + Vector2(0, -58), "!", Color("ff9a5a"), true)
		State.tip("windup", "Wykrzyknik: wróg bierze zamach. Odskocz (Q), a uderz dopiero po jego ciosie.")
	if move == "slam":
		_ring = Node2D.new()
		_ring.z_index = -1
		_ring.draw.connect(func() -> void:
			_ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 0.6))
			_ring.draw_circle(Vector2.ZERO, float(stats.slam), Color(1.0, 0.35, 0.2, 0.22))
			_ring.draw_arc(Vector2.ZERO, float(stats.slam), 0, TAU, 40, Color(1.0, 0.5, 0.3, 0.7), 2.0))
		_ring.position = global_position
		get_parent().add_child(_ring)


## A bigger move now and then: a charge, a slam, a bolt.
func _choose_special(dist: float, to_player: Vector2) -> bool:
	if stats.has("shoot") and dist > 45.0 and dist < 180.0:
		_draw_back("shoot", 0.55, to_player)
		return true
	if stats.has("slam") and dist < float(stats.slam) * 0.9 and randf() < 0.55:
		_draw_back("slam", 0.75, to_player)
		return true
	if stats.has("charge") and dist > 55.0 and dist < 135.0 and randf() < 0.04:
		_draw_back("charge", 0.5, to_player)
		return true
	return false


## True while a special state runs: thrown off balance, drawing back, charging.
func _special(delta: float) -> bool:
	if _open > 0.0:
		_open = maxf(0.0, _open - delta)
		velocity = velocity.move_toward(Vector2.ZERO, 300.0 * delta)
		move_and_slide()
		if _open == 0.0:
			sprite.self_modulate = Color.WHITE
			state = "chase"
			_cooldown = maxf(_cooldown, 0.4)
		return true
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if state == "windup":
		_wind -= delta
		sprite.self_modulate = Color(1.25, 1.0, 0.85) if int(_wind * 14.0) % 2 == 0 else Color.WHITE
		if _wind > 0.0:
			return true
		sprite.self_modulate = Color.WHITE
		if player == null or player.state == "dead":
			state = "idle"
			return true
		var to := player.global_position - global_position
		match _move:
			"charge":
				state = "charge"
				_wind = 0.6
				velocity = to.normalized() * float(stats.charge)
				sprite.play("walk_" + facing)
				sprite.speed_scale = 2.0
			"slam":
				_drop_ring()
				state = "attack"
				_attack_landed = true
				sprite.play("attack_" + facing)
				Audio.sfx("bone_death", 0.2)
				if to.length() < float(stats.slam):
					player.take_hit(roundi(damage() * 1.2), to.normalized(), false, self, true)
			"shoot":
				Bolt.shoot(get_parent(), global_position + _muzzle(to), player.global_position, damage())
				state = "attack"
				_attack_landed = true
				sprite.play("attack_" + Dirs.dir_name(to, facing))
			_:
				velocity = to.normalized() * float(stats.get("lunge", 40.0))
				_start_attack()
		return true
	if state == "charge":
		_wind -= delta
		move_and_slide()
		var near: bool = player != null and player.global_position.distance_to(global_position) < 24.0
		if near:
			player.take_hit(roundi(damage() * 1.25), velocity.normalized(), false, self)
		if near or _wind <= 0.0 or get_slide_collision_count() > 0:
			sprite.speed_scale = 1.0
			if state == "charge":                            # (a parry may have stopped it already)
				state = "chase"
				_cooldown = 1.5
		return true
	return false


func _muzzle(to: Vector2) -> Vector2:
	return to.normalized() * 14.0


func _drop_ring() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null


## Wit's guard met the blow at the right moment.
func parried() -> void:
	if state == "dead":
		return
	_drop_ring()
	sprite.speed_scale = 1.0
	_open = float(stats.get("off_balance", 1.2))
	_guard = -0.7
	state = "hit"
	velocity = -Dirs.dir_vector(facing) * 70.0
	sprite.self_modulate = Color(1.2, 1.1, 0.7)
	sprite.play("hit_" + facing)


## The first one to notice Wit brings the others near it.
func _rouse() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != self and e._out and e.state in ["idle", "wander"] and e.stats.get("behavior", "hunter") != "territorial" \
				and e.global_position.distance_to(global_position) < 110.0:
			e.state = "chase"


func _start_attack() -> void:
	state = "attack"
	_attack_landed = false
	sprite.play("attack_" + facing)
	_show_target()


func _on_frame_changed() -> void:
	if state == "attack" and not _attack_landed and sprite.frame >= HIT_FRAME:
		_attack_landed = true
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if player:
			var d := player.global_position - global_position
			if d.length() < float(stats.get("reach", ATTACK_RANGE)) + 8.0:
				player.take_hit(damage(), d.normalized(), false, self, stats.get("heavy", false))


func _on_animation_finished() -> void:
	if state == "attack":
		state = "chase"
		var rest: Array = stats.get("rest", [0.8, 1.3])
		_cooldown = randf_range(float(rest[0]), float(rest[1]))
		if stats.get("guard", false):
			_guard = -0.7
		if randf() < 0.4:
			_side = -_side
	elif state == "hit" and _open <= 0.0:
		state = "chase"


func _provoke() -> void:
	if angry:
		return
	angry = true
	for e in get_tree().get_nodes_in_group("enemies"):    # the whole group joins in
		if e != self and e.enemy_type == enemy_type and e.global_position.distance_to(global_position) < 130.0:
			e.angry = true


func take_hit(raw: int, from_dir: Vector2, crit: bool = false) -> void:
	if not _out and stats.get("statue", false) and String(stats.get("active", "")).begins_with("flag:"):
		State.set_flag(String(stats.active).substr(5))     # hitting the statue wakes it
		return
	if state in ["dead", "yield"] or not _out:
		return
	_provoke()
	if _open > 0.0 and not crit:
		crit = true
		raw = int(raw * 1.5)
	var guarded: bool = _guard > 0.0 and _open <= 0.0 and state not in ["attack", "hit", "windup", "charge"] \
			and from_dir.dot(Dirs.dir_vector(facing)) < -0.3
	var dmg := maxi(1, roundi(raw * State.through(int(stats.protection)) * (0.2 if guarded else 1.0)))
	hp -= dmg
	if guarded and hp > 0:
		Audio.sfx("block", 0.1)
		Fx.text(get_parent(), global_position + Vector2(0, -48), "osłona %d" % dmg, Color(0.75, 0.85, 1.0))
		State.tip("guard", "Wróg się zasłania. Uderz tuż po jego ciosie albo podnieś blok (Shift) w ostatniej chwili: straci równowagę.")
		_show_target()
		velocity = from_dir * 40.0
		move_and_slide()
		return
	Audio.sfx("crab" if String(stats.get("frames", "skeleton")).begins_with("crab") else "bone_hit", 0.15)
	Fx.text(get_parent(), global_position + Vector2(0, -48), ("%d!" if crit else "%d") % dmg,
			Color("f2d16b") if crit else Color.WHITE, crit)
	var t := create_tween()
	sprite.modulate = Color(2.0, 2.0, 2.0)
	t.tween_property(sprite, "modulate", Color.WHITE, 0.25)
	facing = Dirs.dir_name(-from_dir, facing)
	_show_target()
	if hp <= max_hp() * 0.35 and raw < 900 and _has_something_to_say():
		_yield()
		return
	if hp <= 0:
		_die()
		return
	_poise += 2 if crit else 1
	if (_poise < int(stats.get("poise", 1)) or _steady > 0.0) and _open <= 0.0:
		return                                             # it feels the blow, but goes on with its own
	_poise = 0
	_steady = 1.1
	_drop_ring()
	sprite.speed_scale = 1.0
	sprite.self_modulate = Color.WHITE
	state = "hit"
	velocity = from_dir * (110.0 if int(stats.get("poise", 1)) < 3 else 50.0)
	sprite.play("hit_" + facing)


## The last of the drowned around Przystań does not fight to the end (it wears the compass of Wit's master).
func _has_something_to_say() -> bool:
	if tag != "przystan" or State.flag("topielec_spoke"):
		return false
	return get_tree().get_nodes_in_group("enemies").all(func(e) -> bool: return e == self or e.tag != "przystan")


func _yield() -> void:
	State.set_flag("topielec_spoke")
	hp = maxi(1, hp)
	state = "yield"
	velocity = Vector2.ZERO
	sprite.play("idle_" + facing)
	await get_tree().create_timer(0.7).timeout
	get_tree().get_first_node_in_group("ui").start_dialogue("topielec_mowi", "start", "topielec_mowi")


## …and goes back to the sea, or not.
func _after_yield() -> void:
	if State.flag("topielec_spared"):
		state = "dead"
		remove_from_group("enemies")
		State.world.dead[name] = State.time
		State.world.looted[name] = true
		for id in loot_extra:                            # (nothing Wit may need goes into the sea with it)
			State.add_item(id, int(loot_extra[id]))
		$Collision.set_deferred("disabled", true)
		sprite.play("walk_down")
		var t := create_tween()
		t.tween_property(self, "position", position + Vector2(0, 60), 3.0)
		t.parallel().tween_property(self, "modulate:a", 0.0, 3.0)
		t.tween_callback(queue_free)
		defeated.emit()
	elif State.flag("topielec_killed"):
		_die()


func _show_target() -> void:
	var ui := get_tree().get_first_node_in_group("ui")
	if ui:
		ui.set_target(self)


func _die() -> void:
	Audio.sfx("bone_death", 0.1)
	_drop_ring()
	sprite.self_modulate = Color.WHITE
	sprite.speed_scale = 1.0
	State.world.dead[name] = State.time
	State.world.loot[name] = _roll_loot()
	if not State.world.get("back", {}).has(name):      # killed for the second time: nothing new to learn
		State.give_xp(int(stats.xp), global_position)
	_become_corpse(false)
	defeated.emit()


func _roll_loot() -> Dictionary:
	var loot := {}
	for entry in stats.loot:
		if randf() <= float(entry[3]):
			loot[entry[0]] = randi_range(int(entry[1]), int(entry[2]))
	for id in loot_extra:
		loot[id] = int(loot_extra[id])
	if not State.flag("letter_dropped"):     # the first drowned sailor carries a letter (personal story hook)
		State.set_flag("letter_dropped")
		loot["list_seweryna"] = 1
	return loot


func _become_corpse(instant: bool) -> void:
	state = "dead"
	hp = 0
	velocity = Vector2.ZERO
	remove_from_group("enemies")
	add_to_group("interactables")
	$Collision.set_deferred("disabled", true)
	sprite.play(("death_" if sprite.sprite_frames.has_animation("death_" + facing) else "knocked_") + facing)
	if instant:
		sprite.frame = sprite.sprite_frames.get_frame_count(sprite.animation) - 1
		sprite.pause()


# ---- interactable (search the body)
func can_interact() -> bool:
	return state == "dead" and not State.world.looted.has(name)


func prompt() -> String:
	return "Przeszukaj: " + stats.name


func interact(player: Node) -> void:
	State.world.looted[name] = true
	var loot: Dictionary = State.world.loot.get(name, {})
	if loot.is_empty():
		State.notify.emit("Nic tu nie ma.", State.C_INFO)
	for id in loot:
		State.add_item(id, int(loot[id]))
	player.play_pickup()
	var t := create_tween()
	t.tween_interval(1.5)
	t.tween_property(self, "modulate:a", 0.0, 0.8)
	t.tween_callback(queue_free)


func _play(anim: String) -> void:
	var full := anim + "_" + facing
	if sprite.animation != full:
		sprite.play(full)
