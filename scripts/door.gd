extends Node2D
## Door into another level (E). A guard may refuse entry at night unless bribed or you are one of them.

@export var label := ""
@export var target := "world"
@export var spawn := "entrance"
@export var guard := ""                   # npc id watching this door at night
@export var verb := "Wejdź"
@export var show_if: Array = []           # conditions for the door to be usable at all (chapter IV: the Deep)
@export var enter_if: Array = []          # conditions to pass now (low tide), else closed_text
@export var closed_text := ""
@export var set_flag := ""                # remembered once used (the passage under the Stone Circles)


func _ready() -> void:
	add_to_group("interactables")


func can_interact() -> bool:
	return State.check(show_if)


func prompt() -> String:
	return "Wyjdź" if label == "" else "%s: %s" % [verb, label]


func _night_closed() -> bool:
	if guard == "" or State.faction == "straznicy":
		return false
	var h := State.hour_f()
	if not (h >= 22.0 or h < 7.0):
		return false
	var bribe := int(State.flags.get(guard + "_bribe", 0))
	if bribe == State.day() or (bribe == State.day() - 1 and h < 7.0):
		return false
	for n in get_tree().get_nodes_in_group("npcs"):
		if n.npc_id == guard and n.present and n.act != "sleep" and n.global_position.distance_to(global_position) < 420.0:
			return true
	return false


func interact(_player: Node) -> void:
	if _night_closed():
		get_tree().get_first_node_in_group("ui").start_dialogue(guard, "night_block")
		return
	if not State.check(enter_if):
		State.notify.emit(closed_text, State.C_INFO)
		return
	if set_flag != "":
		State.set_flag(set_flag)
	Game.go_to(target, spawn)
