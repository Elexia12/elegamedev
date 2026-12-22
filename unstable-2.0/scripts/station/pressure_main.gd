class_name PressureMain
extends Node3D
## One pump, three valves: the gate, the pit drain and the relief vent. There's only so much
## pressure, shared between whatever's open, so the gate and the drain can't both have it all.
## Shut everything and it builds until a pipe bursts, which floods the pit for good.

@export var gate_valve: Valve
@export var drain_valve: Valve
@export var vent_valve: Valve
@export var gate: Gate
@export var pit: Flood
@export var vent: Jet
@export var burst_pipe: Jet
## Metres a second the drain takes out of the pit at full pressure.
@export var drain_rate := 0.03
## Seconds of everything shut before it bursts.
@export var patience := 35.0

## 0..1, how close to bursting.
var strain := 0.0
var burst := false

@onready var mission: Mission = Mission.of(self)
@onready var needle: Node3D = $Gauge/Needle
@onready var groan: LoopSound = $Groan


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var open := gate_valve.opening + drain_valve.opening + vent_valve.opening
	var supply := (0.6 if burst else 1.0) / maxf(open, 1.0)
	gate.pressure = gate_valve.opening * supply
	pit.drain = drain_valve.opening * supply * drain_rate
	vent.power = vent_valve.opening * supply
	if burst:
		strain = 0.0
		return
	strain = clampf(strain + delta * (1.0 / patience if open < 0.35 else -1.0 / 15.0), 0.0, 1.0)
	if strain >= 1.0:
		burst = true
		burst_pipe.power = 1.0
		pit.burst = true
		mission.sound("burst", burst_pipe.global_position)
		mission.incident("The water main burst")
		mission.station.add_trouble(0.08)


func _process(delta: float) -> void:
	needle.rotation.z = lerp_angle(needle.rotation.z, lerpf(2.2, -2.2, 0.15 if burst else 0.3 + strain * 0.7) + randf_range(-0.1, 0.1) * strain, minf(delta * 6.0, 1.0))
	groan.level = clampf(strain * 1.6 - 0.5, 0.0, 1.0)


func net_get() -> Variant:
	return [snappedf(strain, 0.05), burst, snappedf(vent.power, 0.05), burst_pipe.power]


func net_set(s: Variant) -> void:
	strain = s[0]
	burst = s[1]
	vent.power = s[2]
	burst_pipe.power = s[3]
