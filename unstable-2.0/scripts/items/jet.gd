class_name Jet
extends Node3D
## A blast of steam or air along -Z: pushes whatever's in it, weaker further out.
## Used by the Blaster, the relief vent and burst pipes.

@export var length := 4.5
@export var force := 700.0
## Health lost per second to somebody in it (steam).
@export var scald := 0.0

## 0..1, set by whatever owns it (replicated by the owner).
var power := 0.0
var skip: Crew
var mission: Mission

@onready var puffs: GPUParticles3D = $Puffs
@onready var hiss: LoopSound = $Hiss


func _enter_tree() -> void:
	mission = Mission.of(self)


func _process(_delta: float) -> void:
	puffs.emitting = power > 0.05
	hiss.level = power


func _physics_process(delta: float) -> void:
	if power < 0.05 or mission == null or not multiplayer.is_server():
		return
	var way := -global_basis.z.normalized()
	var q := PhysicsShapeQueryParameters3D.new()
	var tube := CapsuleShape3D.new()
	tube.radius = 0.45
	tube.height = length
	q.shape = tube
	q.transform = Transform3D(global_basis.orthonormalized() * Basis(Vector3.RIGHT, PI / 2.0), global_position + way * length * 0.5)
	q.collision_mask = Phys.CREW | Phys.PROPS
	var hurt := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 24):
		var b := hit.collider as RigidBody3D
		if b == null or b == get_parent() or b.freeze:
			continue
		var mate := b.get_parent() as Crew
		if mate and mate == skip:
			continue
		var fade := 1.0 - clampf((b.global_position - global_position).dot(way) / length, 0.0, 0.85)
		b.sleeping = false
		b.apply_central_force(way * minf(force * power * fade * (2.6 if mate else 1.0), b.mass * 60.0))
		if mate and scald > 0.0 and not hurt.has(mate):
			hurt[mate] = true
			mate.hurt(scald * power * fade * delta)
