extends CharacterBody2D
## Villager with a daily schedule (data/npcs.json): walks between places along a path,
## works, sits by the fire, sleeps at night. Talking uses data/dialogues/<id>.json.

const SPEED := 34.0
const CHASE_SPEED := 56.0
const ANIM_OF := {"idle": "idle", "work": "work", "sit": "sit", "sleep": "sleep", "walk": "walk", "wait": "idle",
	"chase": "walk", "fight": "idle"}
const KNOCKED_MINUTES := 60.0

@export var npc_id := "ilma"
@export var facing := "down"

var act := "idle"                 # idle, work, sit, sleep, walk, wait, chase, fight, knocked
var present := true               # false = this person is in another level right now
var _entry: Dictionary = {}
var _entry_key := ""
var _path: PackedVector2Array = []
var _route_i := 0
var _wait := 0.0
var _stuck := 0.0
var _ghost := 0.0
var _last_pos := Vector2.ZERO
var _world: Node
# fighting (people are knocked out, not killed)
var hp := 1
var hostile := false
var nervous := 0.0                 # grows while the player waves a weapon nearby
var _calm := 0.0
var _cd := 0.0
var _swing := false
var _landed := false
var _knocked_until := 0.0
var _robbed := false
# in bed: only the head and a shape under the blanket (tools/pipeline/make_beds.py)
var lying := false
var _bedside := Vector2.ZERO       # where they get up
var _tucked: Sprite2D
var _feet: Shape2D

@onready var sprite: AnimatedSprite2D = $Sprite


func _ready() -> void:
	add_to_group("npcs")
	add_to_group("interactables")
	sprite.sprite_frames = Data.frames(Data.npcs[npc_id].frames)
	sprite.offset = Data.frame_offset(Data.npcs[npc_id].frames)
	if Data.npcs[npc_id].get("ghost", false):          # the Last Builder: mist you can see through
		sprite.modulate = Color(0.62, 0.86, 1.0, 0.62)
	_world = get_tree().get_first_node_in_group("world")
	if not Data.npcs[npc_id].get("schedule", []).is_empty():
		_set_present(false)
		_entry_key = "?"
	hp = max_hp()
	sprite.animation_finished.connect(_on_anim_finished)
	sprite.frame_changed.connect(_on_frame_changed)
	State.hour_changed.connect(func(_h: int) -> void: _update_schedule(false))
	State.time_skipped.connect(func() -> void: _update_schedule(true))
	State.changed.connect(func() -> void:
		if present and _gone():
			_set_present(false))
	_update_schedule(true)
	sprite.frame = randi() % 4


func display_name() -> String:
	return Data.npcs[npc_id].name


func is_guard() -> bool:
	return Data.npcs[npc_id].get("faction", "") == "straznicy"


func max_hp() -> int:
	return 130 if is_guard() else 50


func damage() -> int:
	return 20 if is_guard() else 9


# ------------------------------------------------------------ schedule
func _entry_for(hour: float) -> Dictionary:
	for e in Data.npcs[npc_id].get("schedule", []):
		if e.has("if") and not State.check(e["if"]):
			continue                     # e.g. Lucek's dawn visits to the dovecote, only in chapter III
		var a := float(e.from)
		var b := float(e.to)
		if (a <= b and hour >= a and hour < b) or (a > b and (hour >= a or hour < b)):
			return e
	return {}


## Left the island's story for good (a deposed leader): never seen again.
func _gone() -> bool:
	return Data.npcs[npc_id].has("gone_if") and State.check(Data.npcs[npc_id].gone_if)


func _update_schedule(snap: bool) -> void:
	if _gone():
		_set_present(false)
		return
	if hostile or act == "knocked":
		return
	var e := _entry_for(State.hour_f())
	var key := "%s-%s" % [e.get("from", ""), e.get("to", "")]
	if e.is_empty() or (key == _entry_key and not snap):
		return
	var here: String = e.get("scene", Data.npcs[npc_id].get("home", "world"))
	var was_present := present
	_set_present(_world == null or here == _world.scene_id)
	if not present:
		_entry = e
		_entry_key = key
		return
	if not was_present:
		snap = true                       # just came in from another level
	_entry = e
	_entry_key = key
	_route_i = 0
	_go(snap)


func _set_present(v: bool) -> void:
	if not v:
		_leave_bed()
	present = v
	visible = v
	set_physics_process(v)
	collision_layer = 1 if v else 0
	collision_mask = 1 if v else 0


func _target_name() -> String:
	if _entry.has("route"):
		return _entry.route[_route_i % _entry.route.size()]
	return _entry.spot


func _go(snap: bool) -> void:
	if _world == null:
		return
	_leave_bed()
	var target: Vector2 = _world.spot(_target_name())
	if snap:
		global_position = target
		_path = PackedVector2Array()
		_arrive()
		return
	_path = _world.find_path(global_position, target)
	act = "walk"


func _arrive() -> void:
	velocity = Vector2.ZERO
	if _entry.has("route"):
		act = "wait"
		_wait = randf_range(2.0, 5.0)
	else:
		act = _entry.get("act", "idle")
		if _entry.has("face_to"):
			facing = Dirs.dir_name(_world.spot(_entry.face_to) - global_position, facing)
		elif _entry.has("face"):
			facing = _entry.face
	_play()
	if act == "sleep":
		_lie_down()


## Into the bed (or onto the bedroll) that belongs to this place. Where there is none – Lucek on the tavern floor –
## people sleep where they drop.
func _lie_down() -> void:
	var bed: Variant = _world.bed(_target_name())
	var look: String = Data.npcs[npc_id].frames
	var pic := "res://assets/sprites/characters/%s/%s_bed.png" % [look, look]
	if lying or bed == null or not ResourceLoader.exists(pic):
		return
	lying = true
	_bedside = global_position
	global_position = bed + Vector2(0, 1)          # drawn over the bed
	if _tucked == null:
		_tucked = Sprite2D.new()
		_tucked.texture = load(pic)
		_tucked.hframes = 2
		_tucked.centered = false
		_tucked.offset = Vector2(-16, -31)         # the bed's own anchor
		add_child(_tucked)
		_feet = $Collision.shape
	_tucked.visible = true
	sprite.visible = false
	$Shadow.visible = false
	$Collision.shape = RectangleShape2D.new()      # nobody walks over a sleeper (the shape is turned by 90°)
	$Collision.shape.size = Vector2(26, 18)
	$Collision.position = Vector2(0, -4)


func _leave_bed() -> void:
	if not lying:
		return
	lying = false
	global_position = _bedside
	_tucked.visible = false
	sprite.visible = true
	$Shadow.visible = true
	$Collision.shape = _feet
	$Collision.position = Vector2.ZERO


func _physics_process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	if act == "knocked":
		if State.time >= _knocked_until:
			_get_up()
		return
	if hostile:
		_fight(delta)
		return
	if lying:                              # breathing
		_tucked.frame = (Time.get_ticks_msec() / 1100 + npc_id.length()) % 2
		return
	if _ghost > 0.0:
		_ghost -= delta
		if _ghost <= 0.0:
			collision_mask = 1
	match act:
		"wait":
			_wait -= delta
			if _wait <= 0.0:
				_route_i += 1
				_go(false)
		"walk":
			if _path.is_empty():
				_arrive()
				return
			var to := _path[0] - global_position
			if to.length() < 3.0:
				_path.remove_at(0)
				return
			velocity = to.normalized() * SPEED
			facing = Dirs.dir_name(velocity, facing)
			_play()
			move_and_slide()
			# someone stands in the way (usually the player): walk through for a moment
			_stuck = _stuck + delta if global_position.distance_to(_last_pos) < 0.3 else 0.0
			_last_pos = global_position
			if _stuck > 0.8:
				_stuck = 0.0
				_ghost = 1.0
				collision_mask = 0


# ------------------------------------------------------------ fighting
func become_hostile() -> void:
	if hostile or act == "knocked" or not present:
		return
	_leave_bed()
	hostile = true
	_calm = 0.0
	act = "chase"
	Fx.text(get_parent(), global_position + Vector2(0, -52), "Ty draniu!" if not is_guard() else "Straż!", Color("e05a5a"))


func calm_down() -> void:
	if not hostile:
		return
	hostile = false
	nervous = 0.0
	_swing = false
	_entry_key = ""
	_update_schedule(false)
	if act in ["chase", "fight"]:
		act = "idle"
		_play()


func _fight(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player.state in ["dead", "knocked"]:
		calm_down()
		return
	var to := player.global_position - global_position
	_calm = _calm + delta if to.length() > 320.0 else 0.0
	if _calm > 6.0:
		calm_down()
		return
	if _swing:
		return
	facing = Dirs.dir_name(to, facing)
	if to.length() > 22.0:
		act = "chase"
		velocity = to.normalized() * CHASE_SPEED
		_play()
		move_and_slide()
	elif _cd == 0.0:
		_swing = true
		_landed = false
		velocity = Vector2.ZERO
		sprite.play("attack_" + facing)
	else:
		act = "fight"
		_play()


func _on_frame_changed() -> void:
	if _swing and not _landed and sprite.frame >= 3:
		_landed = true
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if player and player.global_position.distance_to(global_position) < 32.0:
			player.take_hit(damage(), (player.global_position - global_position).normalized(), true)


func _on_anim_finished() -> void:
	if _swing:
		_swing = false
		_cd = randf_range(0.8, 1.3)
	elif sprite.animation.begins_with("hit_") and hostile:
		act = "chase"


## Hit by the player: everyone of the same camp who sees it joins in.
func take_hit(raw: int, from_dir: Vector2, crit: bool = false) -> void:
	if act == "knocked" or not present or Data.npcs[npc_id].get("ghost", false):
		return
	var dmg := maxi(1, raw)
	hp -= dmg
	Audio.sfx("hit", 0.1)
	Fx.text(get_parent(), global_position + Vector2(0, -50), ("%d!" if crit else "%d") % dmg, Color.WHITE)
	var t := create_tween()
	sprite.modulate = Color(1.8, 1.8, 1.8)
	t.tween_property(sprite, "modulate", Color.WHITE, 0.25)
	var ui := get_tree().get_first_node_in_group("ui")
	if ui:
		ui.set_target(self)
	if hp <= 0:
		_knock_out()
		return
	become_hostile()
	for n in get_tree().get_nodes_in_group("npcs"):
		if n != self and n.present and n.act not in ["sleep", "knocked"] and n.global_position.distance_to(global_position) < 200.0:
			if n.is_guard() or Data.npcs[n.npc_id].get("faction", "") == Data.npcs[npc_id].get("faction", "@"):
				n.become_hostile()
	if not _swing:
		velocity = from_dir * 90.0
		move_and_slide()
		sprite.play("hit_" + facing)


func _knock_out() -> void:
	_leave_bed()
	hostile = false
	_swing = false
	act = "knocked"
	hp = 0
	_robbed = false
	_knocked_until = State.time + KNOCKED_MINUTES
	velocity = Vector2.ZERO
	sprite.play("knocked_" + facing)
	State.set_flag("pobity_" + npc_id)
	State.notify.emit("%s pada nieprzytomny." % display_name(), State.C_INFO)


func _get_up() -> void:
	hp = max_hp()
	act = "idle"
	_entry_key = ""
	_update_schedule(false)
	_play()


func _play() -> void:
	var anim: String = ANIM_OF.get(act, "idle") + "_" + facing
	if sprite.sprite_frames.has_animation(anim) and sprite.animation != anim:
		sprite.play(anim)


# ------------------------------------------------------------ interaction
func can_interact() -> bool:
	return present and not hostile and (act != "knocked" or not _robbed)


func prompt() -> String:
	if act == "knocked":
		return "Przeszukaj: " + display_name()
	return ("Obudź: " if act == "sleep" else "Porozmawiaj: ") + display_name()


func interact(player: Node2D) -> void:
	var ui := get_tree().get_first_node_in_group("ui")
	if ui == null:
		return
	if act == "knocked":                   # search the unconscious body: a few coins, a lot of lost respect
		_robbed = true
		State.add_item("bursztyn", randi_range(4, 16))
		State.set_flag("okradziony_" + npc_id)
		player.play_pickup()
		return
	if act == "sleep":
		if Data.dialogue(Data.npcs[npc_id].dialogue).nodes.has("woken"):
			ui.start_dialogue(npc_id, "woken")
		else:
			State.notify.emit("%s śpi. Lepiej nie budzić." % display_name(), State.C_INFO)
		return
	if act in ["idle", "work", "wait", "walk"]:
		facing = Dirs.dir_name(player.global_position - global_position, facing)
		var anim := "idle_" + facing
		sprite.play(anim)
	ui.start_dialogue(npc_id)
