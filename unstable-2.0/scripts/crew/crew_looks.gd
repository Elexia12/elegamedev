class_name CrewLooks
extends Node3D
## How a crew member is drawn, on every peer, from the pose of their body parts: noodle arms
## and legs strung through the joints (they stretch to whatever the hand is holding), googly
## eyes that lag behind the head, and a mouth that opens when they talk, fall or go limp.
## The design is the owner's girlfriend's: hard hat, ringed goggle eyes, a small round mouth,
## vest, tool belt, gloves and boots.

## Your own head is on this render layer, which your first-person camera doesn't draw.
const OWN_HEAD := 1 << 1

@export var arm_thickness := 0.062
@export var leg_thickness := 0.085

var crew: Crew
var _pupil: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _pupil_vel: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _head_was := Vector3.ZERO
var _head_vel := Vector3.ZERO
var _head_rot := Basis()
var _mouth := 0.3
var _stride := 0.0
var _torso_was := Vector3.ZERO
var _blink := 2.0
var _rng := RandomNumberGenerator.new()

@onready var arms: Array[MeshInstance3D] = [$ArmL, $ArmR]
@onready var legs: Array[MeshInstance3D] = [$LegL, $LegR]
@onready var hands: Array[Node3D] = [$HandL, $HandR]
@onready var steps: AudioStreamPlayer3D = $Steps
@onready var tag: Label3D = $Tag


func setup(c: Crew) -> void:
	crew = c
	var color: Color = Crew.COLORS[c.number]
	for m: MeshInstance3D in find_children("*", "MeshInstance3D"):
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for n in [c.get_node("Torso/Vest"), c.get_node("Head/Hat/Dome"), c.get_node("Head/Hat/Brim")]:
		var m := n as MeshInstance3D
		var mat := m.material_override.duplicate() as ShaderMaterial
		mat.set_shader_parameter("albedo", color)
		m.material_override = mat
	for a in arms:
		var sleeve := a.material_override.duplicate() as ShaderMaterial
		sleeve.set_shader_parameter("albedo", color.darkened(0.12))
		a.material_override = sleeve
	tag.text = c.title()
	tag.modulate = color
	tag.visible = not c.is_local()
	if c.is_local():
		for m: VisualInstance3D in c.head.find_children("*", "VisualInstance3D"):
			m.layers = OWN_HEAD
	_torso_was = c.torso.global_position


func show_head(on: bool) -> void:
	crew.camera.cull_mask = 0xFFFFF if on else 0xFFFFF & ~OWN_HEAD


func draw(delta: float) -> void:
	var torso := crew.torso.get_global_transform_interpolated()
	for side in 2:
		var s := -1.0 if side == Crew.LEFT else 1.0
		var arm := crew.parts[2 + side * 2].get_global_transform_interpolated()
		var fore := crew.parts[3 + side * 2].get_global_transform_interpolated()
		var shoulder := torso * Vector3(s * 0.23, 0.2, 0)
		var elbow := fore * Vector3(0, 0.15, 0)
		var wrist := fore * Vector3(0, -0.17, 0)
		var turn := fore.basis
		if crew.gripping[side]:
			var at := _grip_drawn(side)
			var dir := (at - shoulder)
			wrist = at - dir.normalized() * 0.09
			elbow = shoulder.lerp(wrist, 0.5) - torso.basis.y * clampf(0.75 - dir.length(), 0.0, 0.35) * 0.6 + torso.basis.x * s * 0.05
			turn = crew._limb_basis(dir.normalized(), torso.basis)
		_noodle(arms[side], shoulder, elbow, wrist, arm_thickness)
		hands[side].global_transform = Transform3D(turn, wrist)
		var thigh := crew.parts[6 + side * 2].get_global_transform_interpolated()
		var shin := crew.parts[7 + side * 2].get_global_transform_interpolated()
		_noodle(legs[side], thigh * Vector3(0, 0.16, 0), shin * Vector3(0, 0.15, 0), shin * Vector3(0, -0.1, 0), leg_thickness)
	_face(delta)
	_footsteps(delta)
	tag.global_position = torso.origin + Vector3.UP * 1.1


## Where the gripped spot is drawn this frame (between physics steps, or a client's smoothed copy).
func _grip_drawn(side: int) -> Vector3:
	if crew.multiplayer.is_server() and crew._grips[side] and is_instance_valid(crew._grips[side].body):
		return (crew._grips[side].body as Node3D).get_global_transform_interpolated() * (crew._grips[side].local as Vector3)
	return crew.grip_point[side]


func _noodle(m: MeshInstance3D, a: Vector3, b: Vector3, c: Vector3, r: float) -> void:
	m.global_transform = Transform3D(Basis(), a)
	m.set_instance_shader_parameter("p1", b * 2.0 - (a + c) * 0.5 - a)
	m.set_instance_shader_parameter("p2", c - a)
	m.set_instance_shader_parameter("thick", r)


func _face(delta: float) -> void:
	var h := crew.head.get_global_transform_interpolated()
	var vel := (h.origin - _head_was) / maxf(delta, 0.001)
	var push := h.basis.inverse() * (vel - _head_vel)
	var turned := Phys.turn_between(_head_rot, h.basis.orthonormalized())
	var spin := h.basis.inverse() * turned
	_head_rot = h.basis.orthonormalized()
	_head_was = h.origin
	_head_vel = vel
	var limp := crew.limp
	for i in 2:
		# Pupils roll about in the goggles: thrown by the head's motion, sprung back to the middle.
		var kick := Vector2(-push.x, -push.y) * 0.012 + Vector2(spin.y, -spin.x) * 0.5
		_pupil_vel[i] += kick.limit_length(0.8) * (1.0 + 0.3 * i)
		_pupil_vel[i] -= (_pupil[i] * (12.0 if limp else 130.0) + _pupil_vel[i] * (1.5 if limp else 9.0)) * delta
		if limp:
			_pupil_vel[i].y -= 1.2 * delta
		_pupil[i] = (_pupil[i] + _pupil_vel[i] * delta).limit_length(0.042)
		var eye := crew.head.get_node("Face/Eye%s" % ["L", "R"][i]) as Node3D
		(eye.get_node("Pupil") as Node3D).position = Vector3(_pupil[i].x, _pupil[i].y, -0.05)
		_blink -= delta * 0.5
		var shut := crew.down or _blink < 0.0
		(eye.get_node("Lid") as Node3D).visible = shut
	if _blink < -0.1:
		_blink = _rng.randf_range(1.5, 5.0)
	var fear := clampf(vel.length() / 9.0, 0.0, 1.0) if not crew.grounded else 0.0
	var want := maxf(maxf(crew.voice.loudness, fear), 0.8 if limp and not crew.down else 0.22)
	_mouth = lerpf(_mouth, want, 1.0 - exp(-18.0 * delta))
	(crew.head.get_node("Face/Mouth") as Node3D).scale = Vector3(0.7 + _mouth * 0.7, 0.5 + _mouth * 1.7, 1.0)


## Steps from how far the body really moved, so everyone hears everyone.
func _footsteps(delta: float) -> void:
	var at := crew.torso.global_position
	var moved := (at - _torso_was) * Vector3(1, 0, 1)
	_torso_was = at
	if not crew.grounded or crew.limp or moved.length() > 2.0:
		return
	_stride += moved.length()
	if _stride > 1.25:
		_stride = 0.0
		var wet: float = crew.mission.depth_at(at - Vector3.UP * 0.85)
		steps.stream = preload("res://audio/sfx/wade_step.tres") if wet > 0.3 else preload("res://audio/sfx/footstep_wet.tres") if wet > 0.0 \
			else preload("res://audio/sfx/footstep_concrete.tres")
		steps.pitch_scale = _rng.randf_range(0.95, 1.2)
		steps.global_position = at
		steps.play()
