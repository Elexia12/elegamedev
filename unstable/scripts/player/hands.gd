class_name Hands
extends Node
## Hands-on physics. Owner side:
##   [E]       grab or let go of the aimed Prop (at the exact point you aimed)
##   LMB       throw what you're carrying
##   [R]       turn it: free → upright → flat (stand a brace post up, lay a beam down)
## Host side: a capped spring pulls the grab point toward a spot in front of
## your face. Light props get carried. Heavy props only get dragged, unless
## enough crew have their hands on it: lifting strength adds up (`lift_share`
## of grab_force each), and if a teammate lets go and you can't hold it alone,
## it comes down. Grab a long object by its end and it swings.

enum Align { FREE, UPRIGHT, FLAT }
const ALIGN_NAMES := ["free", "upright", "flat"]

## Max distance to start a grab.
@export var reach := 4.0
## Max force one crew member applies (N).
@export var grab_force := 950.0
## Share of grab_force one crew member can hold up (58 kg each: four people lift
## 232 kg, so a 180 kg beam but never the 450 kg motor).
@export_range(0.0, 1.0) var lift_share := 0.6
@export var stiffness := 60.0
@export var damping := 12.0
## Grab breaks when the prop is this far from where the player holds it.
@export var break_distance := 3.0
## Max throw speed (m/s); heavier things fly slower.
@export var throw_speed := 10.0
## Impulse budget for a throw (N·s), shared by speed and mass.
@export var throw_impulse := 380.0
## Torque strength used to turn held objects upright or flat.
@export var align_strength := 40.0
## After a throw, the thing you threw keeps ignoring your body for up to this
## long (s), or until it's `throw_clear` m away. Thrown while looking down, it
## leaves from your feet: colliding again at once, you'd be standing on it as
## it flies off, and it carried you along (up to 11 m/s).
@export var throw_grace := 0.6
@export var throw_clear := 1.2

## Owner: what we asked the host to hold, and how we want it turned.
var holding: Prop = null
var align: int = Align.FREE
var crew: CrewMember
# Host-side grab state.
var _prop: Prop = null
var _offset := Vector3.ZERO
var _distance := 2.0
var _align: int = Align.FREE
## The prop currently excluded from colliding with this crew member.
var _ignored: Prop = null
## What we just threw, and how much longer it ignores us (host and owner).
var _thrown: Prop = null
var _thrown_time := 0.0


func _ready() -> void:
	crew = get_parent() as CrewMember


## Can this player, with whoever else has hold of it, lift `p` off the ground,
## or only drag it?
func can_lift(p: Prop) -> bool:
	return strain(p) <= 1.0


## Can this player alone lift (and so throw) `p`?
func can_lift_alone(p: Prop) -> bool:
	return p.mass * 9.8 <= grab_force * lift_share


## `p`'s weight as a share of what everyone on it (counting us) can hold up.
func strain(p: Prop) -> float:
	var n := p.carriers if holding == p or _prop == p else p.carriers + 1
	return p.mass * 9.8 / (grab_force * lift_share * maxi(n, 1))


## Owner: grab `p` at world point `at`, `dist` metres from the camera.
func grab(p: Prop, at: Vector3, dist: float) -> void:
	if not p.is_grabbable() or dist > reach:
		return
	holding = p
	align = Align.FREE
	crew.mission.send("hold", "grab", crew.path_to(p), p.to_local(at), clampf(dist, 1.3, 3.0))


## Owner: let go.
func release() -> void:
	holding = null
	crew.mission.send("hold", "")


## Owner: throw what we're carrying (light things only).
func throw() -> void:
	if holding == null:
		return
	if not can_lift_alone(holding):
		crew.toast("Too heavy to throw")
		return
	_just_threw(holding)
	holding = null
	crew.mission.send("throw")


## Owner: cycle free → upright → flat.
func cycle_align() -> void:
	align = (align + 1) % 3
	crew.mission.send("align", "", "", Vector3.ZERO, align)
	crew.toast("Holding it %s" % ALIGN_NAMES[align])


## Owner: the host dropped our grab.
func on_dropped(msg: String) -> void:
	holding = null
	if msg != "":
		crew.toast(msg)


func prompt() -> String:
	var t := "[E] let go of %s · [R] turn (%s)" % [holding.display_name, ALIGN_NAMES[align]]
	if can_lift_alone(holding):
		t += " · LMB throw"
	if holding.fragility > 0.0:
		t += "\nFragile: look down before letting go to set it down gently"
	return t


func host_start(path: String, offset: Vector3, distance: float) -> void:
	_hold_prop(crew.mission.get_node_or_null(path) as Prop)
	_offset = offset
	_distance = distance
	_align = Align.FREE


func host_stop() -> void:
	_hold_prop(null)


## Host: every change of what we hold goes through here, to keep the count.
func _hold_prop(p: Prop) -> void:
	if is_instance_valid(_prop):
		_prop.carriers -= 1
	_prop = p
	if p:
		p.carriers += 1


func _exit_tree() -> void:
	_hold_prop(null)


func host_align(mode: int) -> void:
	_align = mode


## Host: fling the held prop along the player's aim.
func host_throw() -> void:
	if _prop == null or not can_lift_alone(_prop):
		return
	var p := _prop
	host_stop()
	_just_threw(p)
	var dir := -crew.head.global_basis.z
	var speed := minf(throw_speed, throw_impulse / p.mass)
	p.sleeping = false
	p.linear_velocity = crew.velocity * 0.5 + (dir + Vector3.UP * 0.15).normalized() * speed


func _just_threw(p: Prop) -> void:
	_thrown = p
	_thrown_time = throw_grace


## Whatever you hold doesn't collide with your own body (no jitter against
## yourself), nor does what you just threw until it's clear of you. Kept in
## sync every frame, on the host and on your own machine.
func _sync_collision_exception() -> void:
	var want: Prop = _prop if is_instance_valid(_prop) else (holding if is_instance_valid(holding) else null)
	if want == null and _thrown_time > 0.0 and is_instance_valid(_thrown):
		want = _thrown
	if want == _ignored:
		return
	if is_instance_valid(_ignored):
		crew.remove_collision_exception_with(_ignored)
		_ignored.remove_collision_exception_with(crew)
	_ignored = want
	if want:
		crew.add_collision_exception_with(want)
		want.add_collision_exception_with(crew)


func _physics_process(delta: float) -> void:
	if _thrown_time > 0.0:
		_thrown_time -= delta
		if not is_instance_valid(_thrown) or _thrown.global_position.distance_to(crew.global_position + Vector3.UP * 0.9) > throw_clear:
			_thrown_time = 0.0
	_sync_collision_exception()
	if _prop == null:
		return
	if not is_instance_valid(_prop) or _prop.freeze:
		_drop("")
		return
	var target := crew.head.global_position - crew.head.global_basis.z * _distance
	# With the object turned, hold it by its centre so it doesn't swing around.
	var gp := _prop.to_global(_offset if _align == Align.FREE else Vector3.ZERO)
	if gp.distance_to(target) > break_distance + (1.0 if _align != Align.FREE else 0.0):
		_drop("Lost your grip on %s" % _prop.display_name)
		return
	# Everyone on it shares the work (their pulls add up to one spring).
	var share := _prop.mass / maxi(_prop.carriers, 1)
	var force := ((target - gp) * stiffness - _prop.point_velocity(gp) * damping) * share
	if can_lift(_prop):
		force += Vector3.UP * share * 9.8
	else:
		force.y = minf(force.y, 0.0)
	force = force.limit_length(grab_force)
	_prop.sleeping = false
	_prop.apply_force(force, gp - _prop.global_position)
	# Turning is done as an angular acceleration times the prop's real inertia
	# (from the physics engine). Scaling torques by mass instead over-drives
	# slim things like the jack's cylinder about their long axis, and they spin.
	var inertia := _world_inertia(_prop)
	var spin_damp := -_prop.angular_velocity * 3.0
	if _align == Align.FREE:
		_prop.apply_torque(inertia * spin_damp)
	else:
		var want := Vector3.UP if _align == Align.UPRIGHT else crew.head.global_basis.x
		var up := _prop.global_basis.y
		# Pick whichever end is closer so "flat" doesn't flip it end over end.
		if _align == Align.FLAT and up.dot(want) < 0.0:
			want = -want
		# Critically damped toward the wanted orientation.
		var k := sqrt(align_strength)
		var turn := up.cross(want) * k * k - _prop.angular_velocity * 2.0 * k
		_prop.apply_torque((inertia * turn).limit_length(grab_force * 1.5))


## The prop's inertia tensor in world space (kg·m²).
func _world_inertia(p: RigidBody3D) -> Basis:
	var inv := PhysicsServer3D.body_get_direct_state(p.get_rid()).inverse_inertia_tensor
	return inv.inverse() if inv.determinant() > 0.000001 else Basis.IDENTITY * p.mass * 0.1


func _drop(msg: String) -> void:
	_hold_prop(null)
	crew.mission.incident_log.release_grab(crew.get_multiplayer_authority(), msg)
