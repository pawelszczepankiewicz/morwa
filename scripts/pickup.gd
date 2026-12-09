extends Node2D
## An item lying in the world. E picks it up.

@export var item_id := "napar_z_mchu"
@export var amount := 1
@export var pickup_id := ""

var _t := 0.0

@onready var icon: Sprite2D = $Icon


func _ready() -> void:
	if State.world.picked.has(pickup_id):
		queue_free()
		return
	add_to_group("interactables")
	icon.texture = Data.icon(item_id)


func _process(delta: float) -> void:
	_t += delta
	icon.position.y = -8.0 + round(sin(_t * 3.0) * 1.5)
	icon.modulate = Color(1, 1, 1).lerp(Color(1.4, 1.4, 1.2), 0.5 + 0.5 * sin(_t * 5.0))


func can_interact() -> bool:
	return true


func prompt() -> String:
	var n: String = Data.item(item_id).name
	return "Podnieś: " + (n if amount == 1 else "%s ×%d" % [n, amount])


func interact(player: Node) -> void:
	State.world.picked[pickup_id] = true
	State.add_item(item_id, amount)
	player.play_pickup()
	queue_free()
