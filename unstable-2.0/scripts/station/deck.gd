class_name Deck
extends RigidBody3D
## A weak piece of floor. It feels the weight of everything standing on it: stable, strained
## (it sags), critical (it shudders and cracks), failed (it drops, and is loose from then on).
## A Jack jammed under it carries part of the load.

enum {STABLE, STRAINED, CRITICAL, FAILED}
## Load it takes for good (kg).
@export var limit := 330.0
## Seconds it lasts at twice the limit.
@export var patience := 3.0

var state := STABLE
## Load over limit.
var strain := 0.0
var _worn := 0.0
var _home := Vector3.ZERO
var _sag := 0.0
var _creaked := 0.0
var net_pos := Vector3.ZERO
var net_rot := Quaternion.IDENTITY
var mission: Mission

@onready var shape: CollisionShape3D = $Shape
@onready var creak: LoopSound = $Creak
@onready var cracks: Node3D = $Cracks


func _enter_tree() -> void:
	mission = Mission.of(self)


func _ready() -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	_home = position
	net_pos = global_position
	net_rot = quaternion


## Standing on it doesn't push it about while it holds.
func tug(_f: Vector3, _p: Vector3) -> bool:
	return state != FAILED


func load_on() -> float:
	var size := (shape.shape as BoxShape3D).size
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 1.3, size.z)
	q.shape = box
	q.transform = global_transform.translated_local(Vector3.UP * (size.y * 0.5 + 0.62))
	q.collision_mask = Phys.PROPS | Phys.CREW
	var kg := 0.0
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 32):
		var b := hit.collider as RigidBody3D
		if b == null or b == self or (b.freeze and not b is Winch):
			continue
		# Straddling two decks shares the weight: count what's mostly over this one.
		var at := to_local(b.global_position)
		if absf(at.x) > size.x * 0.5 or absf(at.z) > size.z * 0.5:
			continue
		if b.get_parent() is Crew:
			kg += (b.get_parent() as Crew)._mass if b.name == "Torso" else 0.0
		else:
			kg += b.mass
	return kg


func _physics_process(delta: float) -> void:
	if mission == null:
		return
	if multiplayer.is_server() and state != FAILED:
		_carry(delta)
	creak.level = clampf(strain - 0.45, 0.0, 1.0) if state != FAILED else 0.0


func _carry(delta: float) -> void:
	var kg := load_on()
	var jacks: Array[Jack] = []
	for p in mission.synced:
		if p is Jack and p.braced and p.holding == self:
			jacks.append(p)
	var held := 0.0
	for j in jacks:
		held += j.capacity
		if kg > (limit + j.capacity * jacks.size()) * 1.35:
			j.pop()
	strain = kg / (limit + held)
	if strain > 1.0:
		_worn += delta * (strain - 1.0) + delta * 0.15
	else:
		_worn = maxf(_worn - delta * 0.1, 0.0)
	var was := state
	state = STABLE if strain < 0.55 and _worn <= 0.0 else STRAINED if _worn < patience * 0.35 else CRITICAL
	if state > was:
		mission.sound("crack", global_position, 0.5 + 0.25 * state)
	_sag = lerpf(_sag, clampf(strain, 0.0, 1.6) * 0.018 * (0.3 if held > 0.0 else 1.0), 1.0 - exp(-5.0 * delta))
	var tremble := randf_range(-0.008, 0.008) if state == CRITICAL else 0.0
	position = _home + Vector3.DOWN * (_sag + tremble)
	if _worn > patience:
		fail()


func fail() -> void:
	if state == FAILED:
		return
	state = FAILED
	freeze = false
	apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * mass)
	mission.sound("collapse", global_position)
	mission.incident("A deck gave way")
	mission.station.jolt(2500.0)


func _process(delta: float) -> void:
	if mission == null:
		return
	if not multiplayer.is_server():
		var t := 1.0 - exp(-22.0 * delta)
		global_position = global_position.lerp(net_pos, t)
		quaternion = quaternion.slerp(net_rot, t).normalized()
	cracks.visible = state >= STRAINED
	cracks.scale = Vector3.ONE * (0.6 if state == STRAINED else 1.0)


func net_get() -> Variant:
	return [state, snappedf(strain, 0.05)]


func net_set(s: Variant) -> void:
	state = s[0]
	strain = s[1]
