class_name Hook
extends Prop
## The end of a cable. Carry it to something and press [E]: it bites where you're looking,
## or on whatever it's touching. [E] on it again lets go. While it's on, it rides along and
## the cable pulls at that spot.

var latched: Node3D
var _local := Transform3D()
## Replicated: it's biting something.
var on := false


func work(by: Crew, _dir: int, just: bool, _delta: float, hit: Dictionary) -> void:
	if not just:
		return
	if latched:
		unlatch()
		return
	var target := hit.get("collider") as Node3D
	if target == self or target == null:
		return
	by.release(Crew.LEFT)
	by.release(Crew.RIGHT)
	latch(target, hit.position)


func work_prompt(_by: Crew, hit: Dictionary) -> String:
	if on:
		return "[E]  unhook"
	var t := hit.get("collider") as Node3D
	return "[E]  hook it on" if t and t != self else "Hook: aim at what you want to pull"


func latch(target: Node3D, at: Vector3) -> void:
	freeze = true
	latched = target
	on = true
	global_position = at
	_local = target.global_transform.affine_inverse() * global_transform
	collision_layer = Phys.MACHINES  # still there to aim at, but it doesn't bump into anything
	collision_mask = 0
	mission.sound("hook", at)


func unlatch() -> void:
	latched = null
	on = false
	freeze = false
	_calm = 0.4
	collision_layer = Phys.PROPS
	collision_mask = Phys.SOLID
	mission.sound("hook", global_position)


func on_grabbed(by: Crew) -> void:
	super(by)


func _physics_process(delta: float) -> void:
	super(delta)
	if on and multiplayer.is_server():
		if is_instance_valid(latched):
			global_transform = latched.global_transform * _local
		else:
			unlatch()


func net_get() -> Variant:
	return super() + [on]


func net_set(s: Variant) -> void:
	super(s)
	on = s[3]
	collision_layer = Phys.MACHINES if on else Phys.PROPS
