class_name Gate
extends AnimatableBody3D
## A heavy shutter in a frame. Water pressure lifts it; without enough it comes down. It can
## also be lifted by hand (two people), winched, jacked, or wedged with whatever fits: it
## rests on anything solid under it.

@export var weight := 1500.0
## Lift at full pressure (N).
@export var hydraulics := 3600.0
@export var travel := 2.7

var height := 0.0
var speed := 0.0
## 0..1 from the PressureMain.
var pressure := 0.0
var _tugged := 0.0
var _rest := Vector3.ZERO
var _net := 0.0
var mission: Mission

@onready var grind: LoopSound = $Grind


func _enter_tree() -> void:
	mission = Mission.of(self)


func _ready() -> void:
	sync_to_physics = false
	_rest = position


func tug(f: Vector3, _p: Vector3) -> bool:
	_tugged += f.y
	return true


func point_velocity(_p: Vector3) -> Vector3:
	return Vector3.UP * speed


func inv_mass(_p: Vector3, n: Vector3) -> float:
	return n.y * n.y / 150.0


func _physics_process(delta: float) -> void:
	if mission == null:
		return
	if not multiplayer.is_server():
		_net = clampf(_net, 0.0, travel)
		var before := height
		height = lerpf(height, _net, 0.3)
		grind.level = clampf(absf(height - before) * 40.0, 0.0, 1.0)
		position = _rest + Vector3.UP * height
		return
	var push := hydraulics * pressure + _tugged - weight
	_tugged = 0.0
	speed += push / 150.0 * delta
	speed -= speed * minf(4.0 * delta, 1.0)
	speed = clampf(speed, -2.2, 0.9)
	var step := clampf(height + speed * delta, 0.0, travel) - height
	if step < 0.0 and _blocked(step):
		if speed < -1.0:
			mission.sound("heavy_metal", global_position, 0.8)
		step = 0.0
		speed = 0.0
	if step == 0.0 and (height <= 0.0 or height >= travel):
		if speed < -1.0:
			mission.sound("heavy_metal", global_position, 1.0)
			mission.station.jolt(900.0)
		speed = 0.0
	height += step
	grind.level = clampf(absf(step) / delta * 1.5, 0.0, 1.0)
	position = _rest + Vector3.UP * height


## Whatever's in the way holds it up. People too, though they don't enjoy it.
func _blocked(step: float) -> bool:
	var shape := $Shape as CollisionShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	var size := (shape.shape as BoxShape3D).size
	box.size = Vector3(size.x * 0.9, 0.06, size.z * 0.9)
	q.shape = box
	q.transform = global_transform.translated_local(shape.position + Vector3.DOWN * (size.y * 0.5 - 0.02 - step))
	q.collision_mask = Phys.PROPS | Phys.CREW
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 6):
		var mate := (hit.collider as Node).get_parent() as Crew
		if mate:
			mate.knock(1.0)
		return true
	return false


func net_get() -> Variant:
	return snappedf(height, 0.01)


func net_set(s: Variant) -> void:
	_net = s
