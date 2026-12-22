class_name Cable
extends Node3D
## A cable from this point (the drum) to a Hook: slack until it's taut, then a stiff spring.
## It pulls both ends equally: whatever the hook is on, and whatever the drum sits on. Pull
## too hard and it snaps off the hook, and the end whips.

@export var hook: Hook
## The body the drum is on; it takes the reaction.
@export var base: Node3D
@export var max_length := 14.0
@export var reel_speed := 0.9
## The motor stalls and the cable gives at this pull (N).
@export var strength := 5200.0

var length := 1.0
## How hard it's pulling, 0..1 (drawn as colour and sag, and heard as a creak).
var tension := 0.0
var _over := 0.0
var _reeling := 0.0

@onready var mission: Mission = Mission.of(self)
@onready var line: MeshInstance3D = $Line
@onready var creak: LoopSound = $Creak
@onready var motor: LoopSound = $Motor


func _ready() -> void:
	line.top_level = true
	line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	length = global_position.distance_to(hook.global_position) + 0.3


## Host: wind in (1) or pay out (-1).
func reel(dir: int, delta: float) -> void:
	_reeling = 0.12
	if dir > 0:
		# It can't wind in slack that isn't there: it stalls once it's pulling its hardest.
		if tension < 0.95:
			length = maxf(length - reel_speed * delta, 0.4)
			length = minf(length, global_position.distance_to(hook.global_position) + 0.1)
	else:
		length = minf(length + reel_speed * 1.4 * delta, max_length)


func _physics_process(delta: float) -> void:
	if mission == null or not multiplayer.is_server():
		return
	_reeling = maxf(_reeling - delta, 0.0)
	var span := hook.global_position - global_position
	var dist := span.length()
	if hook.holders > 0 and not hook.on:
		length = clampf(dist + 0.3, 0.4, max_length)  # it unwinds freely while you carry the hook off
	var stretch := dist - length
	if stretch <= 0.0:
		tension = move_toward(tension, 0.0, delta * 4.0)
		return
	var dir := span / dist
	var end: Node3D = hook.latched if hook.on and is_instance_valid(hook.latched) else hook
	var inv := Phys.inv_mass_at(end, hook.global_position, dir) + Phys.inv_mass_at(base, global_position, dir)
	var want := strength if inv <= 0.0 else 0.0
	if inv > 0.0:
		var closing := (Phys.velocity_at(end, hook.global_position) - Phys.velocity_at(base, global_position)).dot(dir)
		want = maxf((stretch * 180.0 + closing * 18.0) / inv, 0.0)
	var pull := minf(want, strength)
	if end is Prop and end.mounted:
		pull = minf(stretch * 12000.0, strength)
	tension = lerpf(tension, pull / strength, 0.3)
	Phys.push(end, -dir * pull, hook.global_position)
	Phys.push(base, dir * pull, global_position)
	_over = _over + delta if stretch > 0.9 else 0.0
	if _over > 0.6:
		_snap(dir)


func _snap(dir: Vector3) -> void:
	_over = 0.0
	if hook.on:
		hook.unlatch()
	length = minf(global_position.distance_to(hook.global_position) + 1.0, max_length)
	hook.apply_central_impulse(-dir * hook.mass * 14.0 + Vector3.UP * hook.mass * 4.0)
	mission.sound("snap", hook.global_position)
	mission.incident("A cable snapped")


func _process(_delta: float) -> void:
	var a := get_global_transform_interpolated().origin
	var b := hook.get_global_transform_interpolated().origin
	var sag := maxf(length - a.distance_to(b), 0.0) * 0.45 * (1.0 - tension)
	line.global_transform = Transform3D(Basis(), a)
	line.set_instance_shader_parameter("p1", (b - a) * 0.5 + Vector3.DOWN * minf(sag * 2.0, 3.0))
	line.set_instance_shader_parameter("p2", b - a)
	line.set_instance_shader_parameter("thick", 0.022)
	creak.level = clampf((tension - 0.25) * 1.4, 0.0, 1.0)
	motor.level = 1.0 if _reeling > 0.0 else 0.0


func net_get() -> Variant:
	return [snappedf(length, 0.05), snappedf(tension, 0.05), _reeling > 0.0]


func net_set(s: Variant) -> void:
	length = s[0]
	tension = s[1]
	_reeling = 0.2 if s[2] else 0.0
