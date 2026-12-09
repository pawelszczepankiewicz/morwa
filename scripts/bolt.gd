class_name Bolt
extends Node2D
## A crossbow bolt. Can be blocked from the front, dodged, or left to hit a wall.

const SPEED := 230.0

var dir := Vector2.RIGHT
var damage := 10
var _life := 1.3


static func shoot(parent: Node, from: Vector2, to: Vector2, dmg: int) -> void:
	var b := Bolt.new()
	b.position = from
	b.dir = (to - from).normalized()
	b.damage = dmg
	b.z_index = 30
	parent.add_child(b)
	Audio.sfx("swing", 0.3, -4.0)


func _draw() -> void:
	draw_line(-dir * 6.0 + Vector2(0, -16), dir * 5.0 + Vector2(0, -16), Color("3a2a20"), 3.0)
	draw_line(-dir * 5.0 + Vector2(0, -16), dir * 4.0 + Vector2(0, -16), Color("c9b48a"), 1.0)


func _physics_process(delta: float) -> void:
	_life -= delta
	var to := global_position + dir * SPEED * delta
	var q := PhysicsRayQueryParameters2D.create(global_position, to, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	global_position = to
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(global_position) < 11.0:
		player.take_hit(damage, dir)
		queue_free()
	elif _life <= 0.0 or (not hit.is_empty() and hit.collider is not CharacterBody2D):
		queue_free()
