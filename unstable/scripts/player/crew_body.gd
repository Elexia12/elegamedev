class_name CrewBody
extends Node3D
## A crew member's body. You don't see your own (its layer is hidden from every
## camera); everyone else does. The vest takes the crew member's colour, so a team
## can tell each other apart.
##
## It animates itself from what the crew member is doing: the same replicated
## position and state on every peer, so nothing extra goes over the network.
## Legs and arms swing to how fast it's actually moving, a step per Footsteps
## stride; it tucks its legs in the air, holds its arms out in deep water, goes
## limp when it passes out (CrewRagdoll) and blends back up. Arms reach for what it
## holds, elbows bending.

## On this layer, the player cameras don't draw it.
const HIDDEN_LAYER := 2
## Shoulder to elbow, and elbow to the middle of the palm (m).
const UPPER_ARM := 0.3
const FOREARM := 0.33
## Elbow to the wrist, when the hand is posed separately (m).
const FOREARM_TO_WRIST := 0.27

## How quickly the arms get to where they're going (1/s).
@export var arm_response := 12.0
## How quickly a pose blends in: moving, in the air, wading (1/s).
@export var pose_response := 9.0
@export_group("Walking")
## Leg swing (radians) at walking and at running speed, by the speed (m/s) of each.
@export var walk_swing := 0.38
@export var run_swing := 0.62
@export var walk_speed := 4.5
@export var run_speed := 7.0
## How far the knee of the leg swinging forward bends, at full swing (radians).
@export var knee_bend := 1.3
## How far the arms swing, as a share of the legs.
@export_range(0.0, 1.0) var arm_swing := 0.7
## Leaning into it at full speed (radians).
@export var run_lean := 0.2
## How far the hips drop each step at full speed (m).
@export var hip_bob := 0.035
## How far the legs kick treading water (radians).
@export var tread_swing := 0.3
@export_group("Passing out")
## Seconds to get back up from wherever the limp body lay.
@export var rise_time := 0.8
## Further than this from its feet when it gets up (m), it just stands there: it
## was respawned, not helped up.
@export var respawn_distance := 3.0

@export var hips: Node3D
@export var head: Node3D
@export var arm_l: Node3D
@export var arm_r: Node3D

var _rest_l := Quaternion.IDENTITY
var _rest_r := Quaternion.IDENTITY
var _hips_y := 0.0
var _phase := 0.0
var _last_position := Vector3.ZERO
var _has_position := false
## Smoothed: how fast it's going (0..1 of a run, and which way along its length).
var _gait := 0.0
var _side := 0.0
var _air := 0.0
var _wade := 0.0
var _tread := 0.0
## Getting up: each pivot's pose when the limp body ended, blending out to the
## walking pose as this falls from 1 to 0.
var _rise := 0.0
var _rise_from := {}
var _pivots: Array[Node3D] = []
## Where each pivot sits on the body: the limp body can leave them anywhere.
var _pivot_homes := {}
## How far the head looks up or down (radians), from the crew member's aim.
var look_pitch := 0.0
## What each arm is reaching for, this frame.
var _reach_l := false
var _reach_r := false
var _at_l := Vector3.ZERO
var _at_r := Vector3.ZERO
## How each hand lies, if it's on something (null: straight on from the arm).
var _hand_l: Variant = null
var _hand_r: Variant = null
var _elbow_l := 0.15
var _elbow_r := 0.15

@onready var spine: Node3D = $Hips/Spine
@onready var hip_l: Node3D = $Hips/HipL
@onready var hip_r: Node3D = $Hips/HipR
@onready var knee_l: Node3D = $Hips/HipL/Knee
@onready var knee_r: Node3D = $Hips/HipR/Knee
@onready var ankle_l: Node3D = $Hips/HipL/Knee/Ankle
@onready var ankle_r: Node3D = $Hips/HipR/Knee/Ankle
@onready var forearm_l: Node3D = $Hips/Spine/ShoulderL/Elbow
@onready var forearm_r: Node3D = $Hips/Spine/ShoulderR/Elbow
@onready var wrist_l: Node3D = $Hips/Spine/ShoulderL/Elbow/Wrist
@onready var wrist_r: Node3D = $Hips/Spine/ShoulderR/Elbow/Wrist
@onready var hand_l: CrewHand = $Hips/Spine/ShoulderL/Elbow/Wrist/HandL
@onready var hand_r: CrewHand = $Hips/Spine/ShoulderR/Elbow/Wrist/HandR
@onready var ragdoll: CrewRagdoll = $Ragdoll


func _ready() -> void:
	_rest_l = arm_l.quaternion
	_rest_r = arm_r.quaternion
	_hips_y = hips.position.y
	_pivots = [hips, spine, head, arm_l, forearm_l, arm_r, forearm_r, hip_l, knee_l, hip_r, knee_r]
	for pivot in _pivots:
		_pivot_homes[pivot] = pivot.position
	ragdoll.bind(self)


## Where the middle of a hand is (world), for putting something in it.
func palm(right: bool) -> Vector3:
	return (wrist_r if right else wrist_l).to_global(Vector3.DOWN * Hands.PALM)


## Set who this body is: their vest colour, and whether it's your own.
func setup(colour: Color, mine: bool) -> void:
	var vest := StandardMaterial3D.new()
	vest.albedo_color = colour
	vest.roughness = 0.8
	_setup_meshes(self, vest, mine)


func _setup_meshes(n: Node, vest: Material, mine: bool) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			c.layers = HIDDEN_LAYER if mine else 1
			if c.name.begins_with("Vest"):
				c.material_override = vest
		_setup_meshes(c, vest, mine)


## Which arms reach for what (world), from what the crew member holds. With a `hand`
## turn, `at` is the wrist and the hand lies as told; without, `at` is the palm.
func reach(right: bool, reaching: bool, at: Vector3, hand: Variant = null) -> void:
	if right:
		_reach_r = reaching
		_at_r = at
		_hand_r = hand
	else:
		_reach_l = reaching
		_at_l = at
		_hand_l = hand


## Every physics step, on every peer. `stride` is how far one step goes at a speed
## (the Footsteps' stride), so the feet keep time with the sound.
func animate(delta: float, on_ground: bool, depth: float, knocked: bool, stride_base: float, stride_per_speed: float) -> void:
	var owner_body := get_parent() as Node3D
	var now := owner_body.global_position
	var move := (now - _last_position) / delta if _has_position else Vector3.ZERO
	# A respawn or a teleport isn't walking.
	if move.length() > 12.0:
		move = Vector3.ZERO
	_last_position = now
	_has_position = true
	var flat := move * Vector3(1, 0, 1)
	var along := flat.dot(-owner_body.global_basis.z)
	var across := flat.dot(owner_body.global_basis.x)
	var speed := flat.length()
	var blend := 1.0 - exp(-pose_response * delta)
	_gait = lerpf(_gait, clampf(speed / run_speed, 0.0, 1.0), blend)
	_side = lerpf(_side, across / speed if speed > 0.2 else 0.0, blend)
	_air = lerpf(_air, 0.0 if on_ground or depth > 1.2 else 1.0, blend)
	_wade = lerpf(_wade, clampf((depth - 0.4) / 0.8, 0.0, 1.0), blend)
	_tread = lerpf(_tread, 1.0 if depth > 1.2 else 0.0, blend)
	# Two steps a cycle. Walking backwards runs the cycle backwards.
	var stride := stride_base + stride_per_speed * speed
	_phase = wrapf(_phase + signf(along if absf(along) > 0.1 else 1.0) * speed / stride * PI * delta, 0.0, TAU)
	# Treading water: a slow kick even when still.
	_phase = wrapf(_phase + 3.0 * _tread * delta, 0.0, TAU)
	if knocked:
		ragdoll.start(move)
		ragdoll.drive_pivots()
		return
	if ragdoll.active:
		_end_ragdoll(now)
	_pose_legs()
	_pose_torso()
	_pose_arm(arm_l, forearm_l, false, delta)
	_pose_arm(arm_r, forearm_r, true, delta)
	_blend_rise(delta)


func _swing() -> float:
	var full := lerpf(walk_swing, run_swing, clampf((_gait * run_speed - walk_speed) / (run_speed - walk_speed), 0.0, 1.0))
	return maxf(full * clampf(_gait * run_speed / walk_speed, 0.0, 1.0), tread_swing * _tread)


func _pose_legs() -> void:
	var swing := _swing()
	for i in 2:
		var hip := hip_l if i == 0 else hip_r
		var knee := knee_l if i == 0 else knee_r
		var ankle := ankle_l if i == 0 else ankle_r
		var at := _phase + (0.0 if i == 0 else PI)
		var forward := sin(at)
		# The leg coming forward lifts its foot: the knee bends, then straightens to land.
		var lift := maxf(0.0, cos(at))
		var hip_x := forward * swing
		var knee_x := -lift * knee_bend * swing / run_swing
		hip_x = lerpf(hip_x, 0.5, _air)
		knee_x = lerpf(knee_x, -0.9, _air)
		# Wading, the legs push slowly through it.
		hip_x *= lerpf(1.0, 0.7, _wade)
		hip.rotation = Vector3(hip_x, 0.0, -forward * 0.12 * _side)
		knee.rotation = Vector3(knee_x, 0.0, 0.0)
		# Keep the foot about flat through the step.
		ankle.rotation.x = -(hip_x + knee_x) * 0.6


func _pose_torso() -> void:
	# Lean; twist against the legs; the hips dip twice a cycle.
	spine.rotation = Vector3(-run_lean * _gait * _gait - 0.15 * _wade, sin(_phase) * 0.12 * _swing(), 0.0)
	hips.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, _hips_y - absf(cos(_phase)) * hip_bob * _gait - 0.05 * _air, 0.0))
	head.rotation = Vector3(look_pitch, 0.0, 0.0)


func _pose_arm(arm: Node3D, elbow: Node3D, right: bool, delta: float) -> void:
	var reaching := _reach_r if right else _reach_l
	var at := _at_r if right else _at_l
	var want := _rest_r if right else _rest_l
	var bend := 0.15
	if reaching:
		var solved := _solve_arm(arm, at, right, FOREARM_TO_WRIST if (_hand_r if right else _hand_l) != null else FOREARM)
		want = solved[0]
		bend = solved[1]
	else:
		var opposite := _phase + (0.0 if right else PI)
		var sgn := 1.0 if right else -1.0
		# Swinging against the leg on that side; out to the sides to balance in water.
		var swing := sin(opposite) * _swing() * arm_swing
		var out := sgn * (0.1 + 0.25 * _air + 0.75 * _wade)
		want = Quaternion(Vector3.BACK, out) * Quaternion(Vector3.RIGHT, swing)
		bend = 0.2 + 0.7 * _gait + 0.5 * _wade
	var t := 1.0 - exp(-arm_response * delta)
	arm.quaternion = arm.quaternion.slerp(want, t)
	if right:
		_elbow_r = lerpf(_elbow_r, bend, t)
		elbow.rotation = Vector3(_elbow_r, 0.0, 0.0)
	else:
		_elbow_l = lerpf(_elbow_l, bend, t)
		elbow.rotation = Vector3(_elbow_l, 0.0, 0.0)
	var wrist := wrist_r if right else wrist_l
	var hand: Variant = _hand_r if right else _hand_l
	if reaching and hand != null:
		wrist.global_basis = hand
	else:
		# Hanging or swinging: palms toward the legs, thumbs forward.
		wrist.basis = Basis(Vector3.UP, PI / 2.0 if right else -PI / 2.0)


## Two joints reaching a point: the shoulder's turn and the elbow's bend. The elbow
## drops down, back and a little outward.
func _solve_arm(arm: Node3D, at: Vector3, right: bool, forearm: float) -> Array:
	var to: Vector3 = (arm.get_parent() as Node3D).to_local(at) - arm.position
	var dist := clampf(to.length(), absf(UPPER_ARM - forearm) + 0.02, UPPER_ARM + forearm - 0.005)
	var dir := to.normalized()
	var pole := Vector3(0.45 if right else -0.45, -1.0, 0.4)
	var back := (pole - dir * pole.dot(dir)).normalized()
	var axis_y := -dir
	var axis_x := axis_y.cross(back).normalized()
	var aimed := Basis(axis_x, axis_y, back).orthonormalized()
	var at_shoulder := acos(clampf((UPPER_ARM * UPPER_ARM + dist * dist - forearm * forearm) / (2.0 * UPPER_ARM * dist), -1.0, 1.0))
	var at_elbow := acos(clampf((UPPER_ARM * UPPER_ARM + forearm * forearm - dist * dist) / (2.0 * UPPER_ARM * forearm), -1.0, 1.0))
	return [(aimed * Basis(Vector3.RIGHT, -at_shoulder)).get_rotation_quaternion(), PI - at_elbow]


## The limp body is done: remember how it lay, to get up from there. Unless it was
## moved away (a respawn), when there's nothing to get up from.
func _end_ragdoll(feet: Vector3) -> void:
	ragdoll.stop()
	_rise_from.clear()
	var respawned := hips.global_position.distance_to(feet) > respawn_distance
	for pivot in _pivots:
		_rise_from[pivot] = pivot.transform
		# The walking pose only turns the joints: put each back where it belongs.
		pivot.position = _pivot_homes[pivot]
	_rise = 0.0 if respawned else 1.0


## Getting up: from how it lay to whatever the walking pose is by now.
func _blend_rise(delta: float) -> void:
	if _rise <= 0.0:
		return
	_rise = maxf(0.0, _rise - delta / rise_time)
	var t := 1.0 - _rise
	t = t * t * (3.0 - 2.0 * t)
	for pivot in _pivots:
		var pose := pivot.transform
		# (The walking pose only turns the joints: their place is fixed. The hips move.)
		if pivot != hips:
			pose.origin = _pivot_homes[pivot]
		pivot.transform = (_rise_from[pivot] as Transform3D).interpolate_with(pose, t)
