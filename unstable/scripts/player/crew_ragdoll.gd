class_name CrewRagdoll
extends Node3D
## The limp body of a passed-out crew member: light physics bodies joined at the
## CrewBody's joints, which follow them while it's down. It's only for show. Every
## peer simulates its own, so they can land a little differently, nothing goes over
## the network, and the crew member's real collision capsule doesn't change: where
## you are, whether you can be revived and what blocks others stay as they were.
##
## It collides with the world and props, on a layer nothing else looks at, and it
## weighs so little that a prop shoves it and barely feels it: it can't start a
## physics blow-up the way a load forced into a crew member can (Prop._undo_launch).

## Fastest a limb may go (m/s): squeezed in a pile, it stays put rather than flying.
@export var max_speed := 12.0
## A shove at the moment of collapse (m/s), so it doesn't fold straight down.
@export var collapse_shove := 0.6
## Which layers it collides with: the world (1), props (4), the jack and cables (16).
@export_flags_3d_physics var collides_with := 21

## Physics bodies that make up the body, each with the pivot it drives.
var active := false
var _pairs: Array = []
var _bound := false

@onready var pelvis: RigidBody3D = $Pelvis
@onready var torso: RigidBody3D = $Torso


func _ready() -> void:
	top_level = true
	_set_awake(false)


## Which pivot of `body` each physics part drives, parents first.
func bind(body: CrewBody) -> void:
	_pairs = [
		[$Pelvis, body.hips], [$Torso, body.spine], [$HeadPart, body.head],
		[$UpperArmL, body.arm_l], [$ForearmL, body.forearm_l],
		[$UpperArmR, body.arm_r], [$ForearmR, body.forearm_r],
		[$ThighL, body.hip_l], [$ShinL, body.knee_l],
		[$ThighR, body.hip_r], [$ShinR, body.knee_r],
	]
	_bound = true


## Go limp from the pose the body is in, moving as it was.
func start(velocity: Vector3) -> void:
	if active or not _bound:
		return
	active = true
	global_transform = Transform3D.IDENTITY
	for pair: Array in _pairs:
		var part: RigidBody3D = pair[0]
		part.global_transform = (pair[1] as Node3D).global_transform
		part.linear_velocity = velocity
		part.angular_velocity = Vector3.ZERO
	_connect_joints()
	_set_awake(true)
	# A nudge off balance, at the shoulders.
	var shove := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * collapse_shove
	torso.apply_central_impulse(shove * torso.mass)


## Back under the body's own control.
func stop() -> void:
	if not active:
		return
	active = false
	_set_awake(false)
	for j in $Joints.get_children():
		(j as Joint3D).node_a = NodePath()
		(j as Joint3D).node_b = NodePath()


## Every step while down: the body's pivots follow the parts.
func drive_pivots() -> void:
	for pair: Array in _pairs:
		var part: RigidBody3D = pair[0]
		if part.linear_velocity.length() > max_speed:
			part.linear_velocity = part.linear_velocity.limit_length(max_speed)
		(pair[1] as Node3D).global_transform = part.global_transform


func _set_awake(on: bool) -> void:
	for pair_part in get_children():
		if pair_part is RigidBody3D:
			pair_part.freeze = not on
			pair_part.collision_layer = 32 if on else 0
			pair_part.collision_mask = collides_with if on else 0


## Joints anchor where they are when they're connected: at each child's joint, in the
## pose it's in now. A cone joint's axis (X) runs down the limb; a hinge's (Z) is
## the joint's own X.
func _connect_joints() -> void:
	for j in $Joints.get_children():
		var joint := j as Joint3D
		var parent_part := get_node(String(joint.get_meta("parent"))) as RigidBody3D
		var child_part := get_node(String(joint.get_meta("child"))) as RigidBody3D
		var b := child_part.global_basis
		if joint is HingeJoint3D:
			joint.global_transform = Transform3D(Basis(b.y, b.z, b.x).orthonormalized(), child_part.global_position)
		else:
			var along: Vector3 = b.y * float(joint.get_meta("along"))
			joint.global_transform = Transform3D(Basis(along, b.z.cross(along), b.z).orthonormalized(), child_part.global_position)
		joint.node_a = joint.get_path_to(parent_part)
		joint.node_b = joint.get_path_to(child_part)
