class_name Dirs
extends RefCounted
## Helpers for 4-direction sprites.

## Facing name ("down", "up", "left", "right") for a movement vector.
static func dir_name(v: Vector2, current: String = "down") -> String:
	if v == Vector2.ZERO:
		return current
	if absf(absf(v.x) - absf(v.y)) < 0.1:
		# diagonal: keep the current facing if it is one of the two directions
		var h := "right" if v.x > 0 else "left"
		var vv := "down" if v.y > 0 else "up"
		if current == h or current == vv:
			return current
	if absf(v.x) > absf(v.y):
		return "right" if v.x > 0 else "left"
	return "down" if v.y > 0 else "up"


static func dir_vector(facing: String) -> Vector2:
	match facing:
		"up": return Vector2.UP
		"left": return Vector2.LEFT
		"right": return Vector2.RIGHT
	return Vector2.DOWN
