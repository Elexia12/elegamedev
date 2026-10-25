class_name Footsteps
extends AudioStreamPlayer3D
## A crew member's footsteps. It listens to how far its body moves, not to
## input, so a remote player (who only arrives here as a replicated position)
## steps exactly like the local one, and everyone hears the same feet.
## A step plays every stride (longer the faster you go) while the feet are on something
## (FloorRay hits), with the sound picked by how deep the water is there.
## Landing from a jump or a fall plays one, a little louder.

## Concrete floors.
@export var dry_steps: AudioStream
## Ankle-deep water.
@export var wet_steps: AudioStream
## Wading (water above the knees, where you slow down).
@export var wade_steps: AudioStream
## Water deeper than this (m) splashes.
@export var wet_depth := 0.03
## Water deeper than this (m) is wading. Matches where CrewMember slows down.
@export var wade_depth := 0.4
## Water deeper than this (m) lifts you off your feet: no steps.
@export var swim_depth := 1.2
## Stride (m) = stride_base + stride_per_speed * speed: short steps when
## shuffling a heavy trolley along, long ones when running. At walking speed
## (4.5 m/s) that's 1.7 m, about 2.6 steps a second.
@export var stride_base := 0.5
@export var stride_per_speed := 0.27
## Above this speed (m/s) you're running: louder steps.
@export var run_speed := 5.5
## Extra loudness when running and when landing (dB).
@export var run_boost_db := 3.0
## Pitch varies by this much either way, so repeats don't sound like a loop.
@export var pitch_jitter := 0.08
## Airborne for longer than this (s) and touching down plays a landing step.
@export var landing_air_time := 0.3

## Steps played so far (tests count them).
var steps := 0

var _base_db := 0.0
var _last := Vector3.ZERO
var _travel := 0.0
var _speed := 0.0
var _air := 0.0
## Its own dice: cosmetic randomness mustn't shift the game's shared random sequence.
var _rng := RandomNumberGenerator.new()

@onready var crew := get_parent() as CrewMember
@onready var floor_ray := $FloorRay as RayCast3D


func _ready() -> void:
	_base_db = volume_db
	_last = crew.global_position


func _physics_process(delta: float) -> void:
	var pos := crew.global_position
	var flat := (pos - _last) * Vector3(1, 0, 1)
	_last = pos
	if flat.length() > 2.0:  # a respawn or a teleport, not a step
		_travel = 0.0
		return
	_speed = lerpf(_speed, flat.length() / delta, 1.0 - exp(-10.0 * delta))
	if crew.mission == null or crew.knocked():
		_travel = 0.0
		return
	var depth := crew.mission.water_surface_at(pos + Vector3.UP * 0.1) - pos.y
	if not floor_ray.is_colliding() or depth > swim_depth:
		_air += delta
		return
	if _air > landing_air_time:
		_step(depth, run_boost_db)
		_travel = 0.0
	_air = 0.0
	_travel += flat.length()
	if _travel >= stride_base + stride_per_speed * _speed:
		_travel = 0.0
		_step(depth, run_boost_db if _speed > run_speed else 0.0)


func _step(depth: float, boost_db: float) -> void:
	var s := wade_steps if depth > wade_depth else wet_steps if depth > wet_depth else dry_steps
	if s == null:
		return
	if stream != s:
		stream = s
	volume_db = _base_db + boost_db
	pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	play()
	steps += 1
