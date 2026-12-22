class_name Bot
## Drives a crew member in tests, through the same input a player sends.

var c: Crew


func _init(crew: Crew) -> void:
	c = crew
	c.bot = true


func at() -> Vector3:
	return c.torso.global_position


## Look at a point.
func look(p: Vector3) -> void:
	for i in 3:
		var d := (p - c.eye(c.up, c.in_yaw)).normalized()
		c.in_yaw = atan2(-d.x, -d.z)
		c.in_pitch = asin(clampf(d.y, -1.0, 1.0))
	c.look_yaw = c.in_yaw
	c.look_pitch = c.in_pitch


func press(bits: int) -> void:
	c.in_buttons |= bits


func let_go(bits: int) -> void:
	c.in_buttons &= ~bits


## Walk toward a point without turning the view. True when there.
func walk(p: Vector3, near := 0.35) -> bool:
	var d := (p - at()) * Vector3(1, 0, 1)
	if d.length() < near:
		c.in_move = Vector2.ZERO
		return true
	var local := Basis(Vector3.UP, c.in_yaw).inverse() * d.normalized()
	c.in_move = Vector2(local.x, local.z)
	return false


func stop() -> void:
	c.in_move = Vector2.ZERO
	c.in_buttons = 0
