class_name Truck
extends AnimatableBody3D
## The way out, and the crew's base: the tools ride here. What counts is what's in the bed
## when it stops, so load it properly: it drives off with everything loose. Hold the horn to
## call time; it leaves a few seconds later with or without you.

signal gone

## The bed, in the truck's space.
@export var bed := AABB(Vector3(-1.4, 0.7, -2.9), Vector3(2.8, 2.6, 4.2))
@export var countdown := 10.0
@export var top_speed := 9.0
@export var drive_time := 6.0

var leaving := -1.0
var driving := 0.0
var _speed := 0.0
var _horn := 0.0
var _home := Vector3.ZERO
var _net_z := 0.0
var mission: Mission

@onready var engine: LoopSound = $Engine
@onready var lights: Node3D = $Lights


func _enter_tree() -> void:
	mission = Mission.of(self)


func _ready() -> void:
	sync_to_physics = false
	_home = position


func in_bed(p: Vector3) -> bool:
	return bed.has_point(to_local(p))


## In the bed or the cab.
func aboard(c: Crew) -> bool:
	return bed.grow(0.6).has_point(to_local(c.torso.global_position))


func cargo() -> Array[Prop]:
	var out: Array[Prop] = []
	for p in mission.synced:
		if p.value > 0 and in_bed(p.global_position):
			out.append(p)
	return out


func work(_by: Crew, _dir: int, _just: bool, delta: float, _hit: Dictionary) -> void:
	if leaving >= 0.0:
		return
	_horn += delta
	if _horn > 1.0:
		leaving = countdown
		mission.sound("horn", global_position + Vector3.UP)


func work_prompt(_by: Crew, _hit: Dictionary) -> String:
	return "Leaving in %d" % ceili(leaving) if leaving > 0.0 else "" if leaving == 0.0 else "Hold [E]  honk and leave"


## The water wins: whoever's driving isn't waiting.
func hurry(seconds: float) -> void:
	if leaving < 0.0 or leaving > seconds:
		leaving = seconds


func _physics_process(delta: float) -> void:
	if mission == null:
		return
	if not multiplayer.is_server():
		position.z = lerpf(position.z, _home.z + _net_z, 0.3)
		return
	if leaving > 0.0:
		leaving = maxf(leaving - delta, 0.0)
	if leaving == 0.0:
		driving += delta
		_speed = move_toward(_speed, top_speed, delta * 2.4)
		var step := Vector3(0, 0, _speed * delta)
		position += step
		if driving > drive_time:
			leaving = -2.0
			gone.emit()


func _process(_delta: float) -> void:
	engine.level = 0.0 if leaving == -1.0 else 0.5 if leaving > 0.0 else 1.0
	lights.visible = leaving > 0.0 and fmod(leaving, 0.8) < 0.4 or leaving == 0.0


func net_get() -> Variant:
	return [snappedf(leaving, 0.1), snappedf(position.z - _home.z, 0.01)]


func net_set(s: Variant) -> void:
	leaving = s[0]
	_net_z = s[1]
