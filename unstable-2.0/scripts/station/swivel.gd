class_name Swivel
extends AnimatableBody3D
## A machine part that turns about one axis and nothing else: a crane's boom, a valve wheel.
## Hands, cables and jets push it like anything else; it has weight, friction and stops.
## Simulated by hand rather than on a hinge joint, so a quarter-tonne on the end of a
## five-metre boom can't tear or wobble it.

## The axis it turns about, in its own space.
@export var axis := Vector3.UP
## How hard it is to get turning (kg·m²).
@export var inertia := 60.0
@export var friction := 40.0
@export var drag := 60.0
@export var min_angle := -1000.0
@export var max_angle := 1000.0

var angle := 0.0
var spin := 0.0
var _torque := 0.0
var _rest := Basis()
var _net_angle := 0.0
var mission: Mission


func _enter_tree() -> void:
	mission = Mission.of(self)


func _ready() -> void:
	sync_to_physics = false
	_rest = basis


func world_axis() -> Vector3:
	return (get_parent_node_3d().global_basis * _rest * axis).normalized()


func tug(f: Vector3, p: Vector3) -> bool:
	_torque += (p - global_position).cross(f).dot(world_axis())
	return true


func point_velocity(p: Vector3) -> Vector3:
	return world_axis().cross(p - global_position) * spin


func inv_mass(p: Vector3, n: Vector3) -> float:
	var arm := (p - global_position).cross(n).dot(world_axis())
	return arm * arm / inertia


func _physics_process(delta: float) -> void:
	if mission == null:
		return
	if multiplayer.is_server():
		spin += _torque / inertia * delta
		spin -= spin * minf(drag / inertia * delta, 0.9)
		spin = move_toward(spin, 0.0, friction / inertia * delta)
		_torque = 0.0
		var next := clampf(angle + spin * delta, min_angle, max_angle)
		if next == min_angle or next == max_angle:
			spin = 0.0
		if is_equal_approx(next, angle):
			return
		angle = next
	else:
		angle = lerpf(angle, _net_angle, 0.3)
	basis = _rest * Basis(axis, angle)


func net_get() -> Variant:
	return snappedf(angle, 0.005)


func net_set(s: Variant) -> void:
	_net_angle = s
