extends StaticBody2D
## A work station (alchemy table…). Talking to it lists what can be made there (data/recipes.json).

@export var anchor := Vector2.ZERO
@export var base_texture: Texture2D
@export var station_npc := "stol_alchemiczny"
@export var entry := ""                    # dialogue node to start at ("" = the usual start)
@export var verb := "Użyj"
@export var footprint := Vector2.ZERO      # its own collision size (a bed), else that of the alchemy table

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	add_to_group("interactables")
	sprite.texture = base_texture
	sprite.centered = false
	sprite.offset = -anchor
	if footprint != Vector2.ZERO:
		var shape := RectangleShape2D.new()
		shape.size = footprint
		$Collision.shape = shape


func can_interact() -> bool:
	return visible             # a hidden flag prop (the reef map, once taken) cannot be used


func prompt() -> String:
	for p in Data.npcs[station_npc].get("prompt", []):      # [conditions, text]: first match wins (the bed, once it is yours)
		if State.check(p[0]):
			return p[1]
	return "%s: %s" % [verb, Data.npcs[station_npc].name]


func interact(_player: Node) -> void:
	get_tree().get_first_node_in_group("ui").start_dialogue(station_npc, entry)
