class_name Station
extends Node3D
## The building itself: it is sinking, and it leans. `instability` climbs with time and with
## every heavy thing dropped in it. At each stage the station lurches: gravity inside it tips
## a few degrees, so carts roll, loads swing, water climbs one wall and people slide. At 1 it
## goes down.

## Seconds from arrival to going down, left alone.
@export var minutes := 14.0
## Lean at each stage (degrees).
@export var leans: Array[float] = [0.0, 2.5, 5.0, 7.5, 13.0]
@export var stages: Array[float] = [0.0, 0.22, 0.5, 0.75, 1.0]
## The space that leans (the inside of the building).
@export var inside: Area3D
@export var tremor_every := Vector2(28.0, 55.0)

var instability := 0.0
var stage := 0
var shake := 0.0
## Lean as a slope: x and z of the up direction.
var lean := Vector2.ZERO
var _lean_to := Vector2.ZERO
var _next := 40.0
var _box := AABB()

@onready var mission: Mission = Mission.of(self)
@onready var rumble: LoopSound = $Rumble
@onready var alarm: Node3D = $Alarm


func _ready() -> void:
	var c := inside.get_child(0) as CollisionShape3D
	var s := (c.shape as BoxShape3D).size
	_box = AABB(c.global_position - s * 0.5, s)


func lean_up() -> Vector3:
	return Vector3(lean.x, 1.0, lean.y).normalized()


func up_at(p: Vector3) -> Vector3:
	return lean_up() if _box.has_point(p) else Vector3.UP


## Something heavy hit something: `energy` is mass × speed (kg·m/s).
func jolt(energy: float) -> void:
	if energy < 150.0:
		return
	add_trouble(energy / 300000.0)
	shake = maxf(shake, clampf(energy / 5000.0, 0.0, 0.8))


func add_trouble(amount: float) -> void:
	instability = clampf(instability + amount, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not mission.running():
		return
	if mission.started:
		add_trouble(delta / (minutes * 60.0))
		_next -= delta
	if _next <= 0.0:
		_next = randf_range(tremor_every.x, tremor_every.y) * (1.2 - instability)
		tremor(0.4 + instability * 0.6)
	var now := 0
	for i in stages.size():
		if instability >= stages[i]:
			now = i
	if now > stage:
		stage = now
		lurch()
	shake = move_toward(shake, 0.0, delta * 0.45)
	var before := lean
	lean = lean.lerp(_lean_to, 1.0 - exp(-0.9 * delta))
	if before.distance_to(lean) > 0.0002:
		inside.gravity_direction = -lean_up()
		for p in mission.synced:
			p.sleeping = false


## The whole place tips over a new way.
func lurch() -> void:
	var way := Vector2.from_angle(randf() * TAU) if _lean_to == Vector2.ZERO else _lean_to.rotated(randf_range(1.2, 5.0)).normalized()
	_lean_to = way * tan(deg_to_rad(leans[stage]))
	tremor(1.0)
	mission.sound("groan", global_position + Vector3.UP * 3.0)
	if stage == stages.size() - 1:
		mission.incident("Blackwater Station went down")
		mission.sink()


## A shake: everything hops, and loose bits of ceiling come down.
func tremor(strength: float) -> void:
	shake = maxf(shake, strength)
	mission.sound("tremor", global_position + Vector3.UP * 2.0, strength)
	for p in mission.synced:
		if p.freeze or not _box.has_point(p.global_position):
			continue
		p.sleeping = false
		p.apply_central_impulse(Vector3(randf_range(-1, 1), randf_range(0.2, 1.0), randf_range(-1, 1)) * p.mass * strength * 0.9)
	for c in mission.members():
		if _box.has_point(c.torso.global_position):
			c.torso.apply_central_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 90.0 * strength)
			if strength > 0.95 and randf() < 0.35:
				c.knock(0.7)
	for r in get_tree().get_nodes_in_group("rubble"):
		if mission.is_ancestor_of(r) and r.freeze and randf() < strength * 0.4:
			r.freeze = false


func _process(_delta: float) -> void:
	rumble.level = clampf(shake * 1.4, 0.0, 1.0)
	alarm.visible = stage >= 3
	alarm.rotation.y += _delta * 5.0


func net_get() -> Variant:
	return [snappedf(instability, 0.01), stage, snappedf(shake, 0.05), lean.snapped(Vector2.ONE * 0.001)]


func net_set(s: Variant) -> void:
	instability = s[0]
	stage = s[1]
	shake = s[2]
	lean = s[3]
