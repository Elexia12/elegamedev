class_name Jack
extends Prop
## The structural brace: a post with a ram. Stand it up and press [E]: the ram runs up until
## it jams under whatever's above, and then it carries that (a weak deck, the gate). Too much
## weight and it pops out. With somebody or something loose above, the ram punches it up.

@export var max_reach := 3.3
## Most it holds (kg).
@export var capacity := 420.0
@export var kick := 420.0

## How far the ram is out (m, above the body's top).
var ext := 0.0
var braced := false
## What it holds up (host).
var holding: Node3D
var _want := 0.0

@onready var ram: Node3D = $Ram
@onready var ram_head: Node3D = $RamHead
@onready var ram_shape: CollisionShape3D = $RamShape


func work(by: Crew, _dir: int, just: bool, _delta: float, _hit: Dictionary) -> void:
	if not just:
		return
	if ext > 0.05 or braced:
		retract()
		return
	by.release(Crew.LEFT)
	by.release(Crew.RIGHT)
	_extend()


func work_prompt(_by: Crew, _hit: Dictionary) -> String:
	return "[E]  release the jack" if ext > 0.05 else "[E]  stand and extend the jack"


func on_grabbed(by: Crew) -> void:
	super(by)
	if braced:
		retract()


func _extend() -> void:
	# It snaps upright where it stands: fiddling a post vertical isn't the fun part.
	var up := mission.up_at(global_position)
	var space := get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(global_position, global_position - up * 1.6, Phys.WORLD | Phys.PROPS, [get_rid()])
	var foot := space.intersect_ray(down)
	if foot.is_empty():
		return
	var base: Vector3 = foot.position
	global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), base + up * (half.y + 0.01))
	reset_physics_interpolation()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	var top := global_position + up * half.y
	var ray := PhysicsRayQueryParameters3D.create(top, top + up * (max_reach - half.y * 2.0), Phys.SOLID | Phys.MACHINES, [get_rid()])
	var hit := space.intersect_ray(ray)
	mission.sound("jack", global_position)
	if hit.is_empty():
		_want = 0.9
		return
	_want = top.distance_to(hit.position)
	var above := hit.collider as Node3D
	var loose := above as RigidBody3D
	if loose and not loose.freeze and not above is Deck:
		# Nothing to jam against: it punches.
		var mate := loose.get_parent() as Crew
		if mate:
			mate.knock(0.8)
			mate.torso.apply_central_impulse(up * kick)
		else:
			loose.apply_impulse(up * minf(kick, loose.mass * 7.0), (hit.position as Vector3) - loose.global_position)
		return
	braced = true
	freeze = true
	holding = above


func retract() -> void:
	_want = 0.0
	ext = 0.0
	braced = false
	holding = null
	freeze = false
	sleeping = false
	mission.sound("jack", global_position)


## The load is too much: out it pops.
func pop() -> void:
	retract()
	_calm = 0.5
	apply_central_impulse(Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 1)).normalized() * mass * 7.0)
	mission.incident("A jack popped out")


func _physics_process(delta: float) -> void:
	super(delta)
	if multiplayer.is_server():
		ext = move_toward(ext, _want, delta * 7.0)
	ram_shape.position.y = half.y + ext * 0.5 - 0.05
	(ram_shape.shape as CylinderShape3D).height = maxf(ext, 0.05)
	ram_shape.disabled = ext < 0.1 or braced


func _process(delta: float) -> void:
	super(delta)
	ram.scale.y = maxf(ext, 0.02)
	ram.position.y = half.y
	ram_head.position.y = half.y + ext


func net_get() -> Variant:
	return super() + [snappedf(ext, 0.02), braced]


func net_set(s: Variant) -> void:
	super(s)
	ext = s[3]
	braced = s[4]
