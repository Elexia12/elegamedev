class_name Flood
extends Node3D
## Water in a box-shaped part of the world: the lake, the pit, the vault. The surface is this
## node's height plus `level`. Inside the station it stays level while the station leans, so
## it climbs the low wall.

@export var size := Vector2(10, 10)
## Lowest and highest the surface goes (world y).
@export var bottom := -4.0
@export var top := 0.0
@export var start := -4.0
## Metres a second it rises on its own.
@export var inflow := 0.0
## Rises as the station gives up: multiplies inflow by 1 + this × instability.
@export var worsens := 2.0
## Instability at which it starts coming in.
@export var starts_at := 0.0
@export var tilts := true
## Boxes inside it that stay dry (the station, for the lake).
@export var dry: Array[AABB] = []

var level := 0.0
## m/s taken out by the drain.
var drain := 0.0
var burst := false
var mission: Mission

@onready var surface: Node3D = $Surface
@onready var rush: LoopSound = $Rush


func _enter_tree() -> void:
	mission = Mission.of(self)
	level = start


func surface_at(p: Vector3) -> float:
	var at := p - global_position
	if absf(at.x) > size.x * 0.5 or absf(at.z) > size.y * 0.5 or level <= bottom + 0.02:
		return -INF
	for b in dry:
		if b.has_point(p):
			return -INF
	return level + _slope(at)


func _slope(at: Vector3) -> float:
	if not tilts:
		return 0.0
	var n := mission.station.lean_up()
	return -(n.x * at.x + n.z * at.z) / n.y


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		var st := mission.station.instability
		var rate := inflow * (1.0 + worsens * st) * (2.2 if burst else 1.0) if st >= starts_at else 0.0
		level = clampf(level + (rate - drain) * delta, bottom, top)
		rush.level = clampf(rate * 40.0, 0.0, 1.0)


func _process(_delta: float) -> void:
	surface.visible = level > bottom + 0.02
	surface.global_position = Vector3(global_position.x, level, global_position.z)
	if tilts:
		surface.quaternion = Quaternion(Vector3.UP, mission.station.lean_up())


func net_get() -> Variant:
	return snappedf(level, 0.01)


func net_set(s: Variant) -> void:
	level = s
