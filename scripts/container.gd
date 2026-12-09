extends StaticBody2D
## Chest / stash / body with fixed loot. May need a key. Opened state is saved.

@export var container_id := ""
@export var label := "Skrzynia"
@export var loot := {}
@export var requires := ""                 # item id of a key ("" = open)
@export var owner_npc := ""                # whose it is – opening it in front of them (or their people) is theft
@export var faction := ""
@export var lock_code := ""                # e.g. "LRRLR" – needs lockpicking (or the key in `requires`)
@export var closed_texture: Texture2D
@export var open_texture: Texture2D
@export var anchor := Vector2.ZERO
@export var verb := "Przeszukaj"           # "Wyłam", "Odetnij"… for things that are not chests
@export var work_time := 0.0               # seconds of work before it gives the loot (breaking off ribs…)
@export var watch := 170.0                 # how far the owner's people notice a thief (Oskolm sees his hut from the fire)

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	sprite.centered = false
	sprite.offset = -anchor
	_apply()
	if not opened():
		add_to_group("interactables")


func opened() -> bool:
	return State.world.picked.has(container_id)


func _apply() -> void:
	sprite.texture = open_texture if opened() and open_texture else closed_texture


func can_interact() -> bool:
	return visible and not opened()


func prompt() -> String:
	return _prompt() + ("  (ktoś patrzy)" if not _witnesses().is_empty() else "")


func _prompt() -> String:
	if lock_code != "" and (requires == "" or State.count(requires) == 0):
		return "%s (zamek)" % label
	if requires != "" and State.count(requires) == 0:
		return "%s (zamknięte)" % label
	return "%s: %s" % [verb, label]


var _player: Node


func interact(player: Node) -> void:
	_player = player
	var has_key := requires != "" and State.count(requires) > 0
	if lock_code != "" and not has_key:
		if State.h("talent_zamki") < 1:
			State.notify.emit("Zamek. Nie umiesz otwierać zamków.", State.C_BAD)
			return
		if State.count("wytrych") == 0:
			State.notify.emit("Zamek. Potrzebujesz wytrycha.", State.C_BAD)
			return
		if _caught():
			return
		get_tree().get_first_node_in_group("ui").open_window("lockpick", self)
		return
	if requires != "" and not has_key:
		State.notify.emit("Zamknięte. Potrzebny klucz.", State.C_BAD)
		return
	if _caught():
		return
	if has_key:
		State.notify.emit("Klucz pasuje.", State.C_INFO)
	if work_time > 0.0 and player.has_method("do_work"):
		player.do_work(work_time, _open)
		return
	_open()


## Who would see Wit take it, the owner first. Bribed people look away for an hour – but not while the owner is there.
func _witnesses() -> Array:
	if owner_npc == "":
		return []
	var seen: Array = get_tree().get_first_node_in_group("world").witnesses(owner_npc, faction, watch)
	var owner_sees := seen.filter(func(n) -> bool: return n.npc_id == owner_npc)
	if owner_sees.is_empty() and State.time < float(State.flags.get("look_away:" + faction, 0.0)):
		return []
	return owner_sees + seen.filter(func(n) -> bool: return n.npc_id != owner_npc)


## Someone who cares saw it: they shout, nothing is taken, and the dialogue decides the price.
func _caught() -> bool:
	var seen := _witnesses()
	if seen.is_empty():
		return false
	State.last_theft_faction = faction
	var w: Node = seen[0]
	State.set_flag("theft_owner", w.npc_id == owner_npc)          # the owner cannot be bribed
	w.facing = Dirs.dir_name(_player.global_position - w.global_position, w.facing)
	get_tree().get_first_node_in_group("ui").start_dialogue(w.npc_id, "", "kradziez")
	return true


## Called by the lockpicking window when the lock gave way.
func unlock_done() -> void:
	if _caught():
		return
	_open()


func _open() -> void:
	var player := _player
	State.world.picked[container_id] = true
	State.set_flag("opened_" + container_id)
	if owner_npc != "":
		if container_id == "c_skrzynia_halbora":
			State.set_flag("mapa_stolen")
	for id in loot:
		State.add_item(id, int(loot[id]))
	remove_from_group("interactables")
	if player and work_time <= 0.0:
		player.play_pickup()
	_apply()
