class_name Valve
extends Swivel
## A valve wheel. Grab the rim and haul, or hold [E] / [R] to crank it. `opening` 0..1.

@export var crank_speed := 3.2
@export var label := ""
@export_range(0.0, 1.0) var start_open := 0.0

var opening: float:
	get: return clampf(inverse_lerp(min_angle, max_angle, angle), 0.0, 1.0)

@onready var squeak: LoopSound = $Squeak


func _ready() -> void:
	super()
	angle = lerpf(min_angle, max_angle, start_open)
	_net_angle = angle
	basis = _rest * Basis(axis, angle)


func work(_by: Crew, dir: int, _just: bool, delta: float, _hit: Dictionary) -> void:
	spin = move_toward(spin, crank_speed * dir, delta * 14.0)


func work_prompt(_by: Crew, _hit: Dictionary) -> String:
	return "%s  %d%%      Hold [E]  open      Hold [R]  close" % [label, roundi(opening * 100.0)]


var _heard := 0.0
func _process(delta: float) -> void:
	squeak.level = clampf(absf(angle - _heard) / maxf(delta, 0.001) * 0.35, 0.0, 1.0)
	_heard = angle
