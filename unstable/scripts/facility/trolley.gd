class_name Trolley
extends Prop
## Platform trolley that handles like a shopping cart. [E] takes the handle
## (up to two crew), [E] again lets go. While you hold it, it's held rigidly
## in front of you: walk and it goes where you walk, turn and it turns with
## you. Your hands only have so much in them (`push_force`, `push_torque`):
## an empty trolley follows at once, a loaded one is slow to get going, slow to
## turn and slow to stop, and it holds you back (CrewMember._tether_to). You
## lose the handle if it gets away from you: too far ahead or aside
## (`release_distance`), off a ledge, or you off one (`release_height`), or
## it tips over (`tip_angle`). On its side it's a heavy prop: grab it and turn
## it upright ([R]) to get it back on its wheels.
##
## A rolling approximation rather than simulated wheels:
##   - the body rests on frictionless wheel spheres
##   - the fixed wheels at the handle end (FixedAxle) grip sideways, up to
##     `skid_friction`, so a hard turn with a heavy load skids
##   - the casters at the far end swivel freely, so it pivots near your hands
##   - rolling resistance is low and constant: let go and it rolls on a little
## Cargo resting on the deck (CargoArea) sticks to it (static friction: a
## joint, so the two move as one with no contact jitter). Ram it, stop it dead
## with two pushers or shove it up a steep ramp, and friction can't hold it
## (`deck_friction`): it comes unstuck and slides (`slide_friction`), and
## sticks again once it settles, unless the slope keeps it going. The hoist or
## a crew member lifting it unsticks it. Strapped down (the STRAPS tool), it
## never slides: it stays on through rams, ramps and tips, and lifting it
## lifts the trolley too, until the straps come off. The wheels spin and the
## casters swivel to match (visual, every peer).

## A one-step change in the deck's speed this sharp (m/s²) is a crash: it counts
## at once instead of smoothed (3 × 0.85 g, what a door ram gives).
const JOLT := 25.0

@export_group("Pushing")
## Most force (N) and twisting torque (N·m) one crew member's hands can apply.
@export var push_force := 1100.0
## Most force (N) one crew member's hands pull it sideways with, stepping aside
## (A/D). Separate from pushing, so a sideways tug never weakens a push. The fixed
## wheels' grip fights it: an empty trolley slides across, a loaded one barely moves.
@export var side_force := 600.0
## How far out of line (m) you must step before it's pulled sideways.
@export var side_dead_zone := 0.12
@export var push_torque := 1400.0
## How stiffly the trolley is held in your hands (1/s): position and turning.
@export var hold_stiffness := 12.0
@export var turn_stiffness := 14.0
## Where the handle sits in front of the pusher (m), and how far the trolley
## can get from where you're holding it before you lose it.
@export var handle_reach := 0.8
@export var release_distance := 1.6
## The handle can't move further than this (m) up or down from where it sat in
## your hands when you took it: you lose it when the trolley drops off a ledge,
## or you do.
@export var release_height := 0.7
## Tilted further than this (°) the trolley is on its side: the handle comes out
## of your hands and cargo comes unstuck. Then it's grabbed like any heavy prop
## and stood back up ([R] upright) before anyone can push it again.
@export var tip_angle := 45.0
@export var max_pushers := 2
## With two pushers, how far either side of the handle's middle each one
## holds it (m). Bodies are 0.7 m wide, so the grips are 0.8 m apart.
@export var grip_spread := 0.4
@export_group("Wheels")
## Sideways grip of the fixed axle (1/s) and the skid limit (× load on it).
@export var axle_grip := 20.0
@export var skid_friction := 0.9
## Casters swivel, but resist a sudden sideways shove a little until they do
## (1/s, and the limit × load on them).
@export var caster_grip := 4.0
@export var caster_friction := 0.25
## Rolling resistance (× weight) and air/bearing drag (1/s).
@export var rolling_resistance := 0.06
@export var drag := 0.1
@export var wheel_radius := 0.12
@export_group("Cargo")
## Static friction between the deck and cargo at rest on it. Above what
## normal handling needs (walking, stopping, spinning it on the spot: up to
## ~0.33 with the motor on), below a push up the tunnel's 17° ramp (~0.43).
@export var deck_friction := 0.36
## Friction once cargo slides (lower than at rest, as for real). Below the
## tunnel ramp's slope (tan 17° = 0.31): cargo that breaks loose there slides
## down and off. Unstrapped, the motor doesn't survive the tunnel.
@export var slide_friction := 0.25
@export_group("Straps")
## Seconds of ratcheting (STRAPS tool, LMB held) to strap the load down, or to
## undo the straps. Two crew ratcheting at once take half as long.
@export var strap_time := 1.0
## Width of the strap bands (m).
@export var strap_width := 0.05

## Peer ids holding the handle (replicated).
var pushers: Array = []
var _pusher_last := {}
## Host: per pusher, the handle's height above their feet when they took it (m).
var _grip_height := {}
## Peer id -> the force (N) the handle puts on that pusher's hands: the reverse
## of what their hands put on the trolley (replicated).
var pulls := {}
var _spin := 0.0
var _caster_yaw := 0.0
var _last_pos := Vector3.ZERO
## Host: cargo stuck to the deck -> its joint; the deck's velocity last step.
var _joints := {}
var _deck_last_v := Vector3.ZERO
## Host: stuck cargo's velocity last step (what it would keep if it broke
## loose), and the deck's smoothed acceleration and velocity under it.
var _cargo_last_v := {}
var _cargo_accel := {}
var _cargo_point_v := {}
## Host: the most grip (friction coefficient) any stuck cargo needed this step,
## to compare with deck_friction (tests and tuning).
var grip_need := 0.0
## Cargo strapped to the deck: it never slides, and leaves the deck only with
## the trolley (hoisted, dragged, tipped) until the straps come off (replicated).
var strapped: Array[Prop] = []
## Ratcheting toward strapping (or unstrapping) so far (s; replicated: sound).
var strap_work := 0.0
## Host: total mass on the deck; clients get it replicated (their props are
## frozen copies, which cargo() can't see).
var _load_mass := 0.0
var _worked_frame := -1
var _shown_strapped: Array[Prop] = []

@onready var cargo_area: Area3D = $CargoArea
@onready var deck: CollisionShape3D = $Deck
@onready var fixed_axle: Marker3D = $FixedAxle
@onready var handle_point: Marker3D = $HandlePoint
@onready var handle_bar: Node3D = $HandleBar
@onready var fixed_wheels: Array[Node3D] = [$Wheels/FixedLeft, $Wheels/FixedRight]
@onready var casters: Array[Node3D] = [$Wheels/CasterLeft, $Wheels/CasterRight]
@onready var roll_sound: LoopSound = $RollSound
@onready var straps: Node3D = $Straps
@onready var strap_sound: LoopSound = $StrapSound


func _ready() -> void:
	super._ready()
	add_to_group("pushables")
	_last_pos = global_position
	# Four wheels on the floor plus whatever sits on the deck.
	max_contacts_reported = 16


func cargo() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for b in cargo_area.get_overlapping_bodies():
		if b is RigidBody3D and b != self and not b.freeze:
			out.append(b)
	return out


## Mass on the deck (kg), on every peer.
func cargo_mass() -> float:
	if not multiplayer.is_server():
		return _load_mass
	var m := 0.0
	for b in cargo():
		m += b.mass
	return m


## Is `n` sitting on this deck? (Geometry, so it works on every peer.)
func carries(n: Node3D) -> bool:
	var at := to_local(n.global_position)
	var half := (deck.shape as BoxShape3D).size / 2.0
	return n != self and absf(at.x) < half.x and absf(at.z) < half.z and at.y > deck.position.y and at.y < 1.6


func has_load() -> bool:
	return cargo_mass() > 0.0


## Host: one step of ratcheting (StrapTool). True when it's done: the load is
## strapped down, or (if it was) the straps came off.
func work_straps(delta: float) -> bool:
	_worked_frame = Engine.get_physics_frames()
	strap_work += delta
	if strap_work < strap_time:
		return false
	strap_work = 0.0
	if strapped.is_empty():
		var resting := _resting_on_deck()
		for b in cargo():
			if b is Prop and (_joints.has(b) or b in resting) and not _lifted(b):
				if not _joints.has(b):
					_stick(b)
				strapped.append(b)
	else:
		strapped.clear()
	return true


## You push it by the handle, you don't pick it up. On its side, though, you
## grab it to stand it back up.
func is_grabbable() -> bool:
	return not is_upright() and not is_locked()


## Standing on its wheels (not tipped past tip_angle).
func is_upright() -> bool:
	return global_basis.y.dot(Vector3.UP) > cos(deg_to_rad(tip_angle))


func is_pushed_by(crew: CrewMember) -> bool:
	return crew.get_multiplayer_authority() in pushers


## The force (N) the handle puts on this pusher: holding back a trolley that
## rolls away pulls you after it (CrewMember._tether_to), harder the more it
## and its stuck cargo weigh, up to your grip (push_force).
func pull_on(crew: CrewMember) -> Vector3:
	return pulls.get(crew.get_multiplayer_authority(), Vector3.ZERO)


## Owner: how much a crew member slows down while pushing (walk 4.5 m/s ->
## ~2.2 m/s empty, ~1.6 m/s with the motor on).
func push_speed_factor() -> float:
	return 0.5 if cargo_mass() < 50.0 else 0.35


## The point on the handle this crew member holds (two pushers share it).
## Half the bar's thickness (m): palms rest on top of it.
@export var handle_bar_radius := 0.03

## Where this crew member's hands go on the bar you can see (handle_for is at the
## height the push acts).
func grip_for(crew: CrewMember) -> Vector3:
	return handle_for(crew) + global_basis.y * (handle_bar.position.y - handle_point.position.y)


func handle_for(crew: CrewMember) -> Vector3:
	var i := pushers.find(crew.get_multiplayer_authority())
	var spread := 0.0 if pushers.size() < 2 else grip_spread
	return handle_point.global_position + global_basis.z * (spread if i <= 0 else -spread)


func use_prompt(crew: CrewMember) -> String:
	if is_pushed_by(crew):
		return "[E] let go of the trolley"
	if not is_upright():
		return ""
	if pushers.size() >= max_pushers:
		return "Two people are already pushing the trolley"
	return "[E] push the trolley"


## Aiming at the Grip point (the generous aim zone around the thin handle).
## The tool in hand (the STRAPS) can work on the trolley from here too.
func prompt_for(crew: CrewMember, _target: Node) -> String:
	var use := use_prompt(crew)
	var tool_line := crew.current_tool().prop_prompt(self) if crew.tool_out else ""
	if tool_line == "":
		return use
	return tool_line if use == "" else use + "   ·   " + tool_line


## [E]: take the handle, or let go of it.
func use(player: CrewMember, _target: Node) -> String:
	var id := player.get_multiplayer_authority()
	if id in pushers:
		pushers.erase(id)
	elif pushers.size() < max_pushers and is_upright():
		pushers.append(id)
		_pusher_last[id] = [player.global_position, player.global_rotation.y]
		_grip_height[id] = handle_point.global_position.y - player.global_position.y
	return ""


## Host: this crew member's hands come off the handle (a hard hit knocked
## them off). Unlike use(), never takes the handle.
func release_pusher(player: CrewMember) -> void:
	pushers.erase(player.get_multiplayer_authority())


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if mission == null or not multiplayer.is_server() or freeze:
		return
	if _worked_frame < Engine.get_physics_frames() - 1:
		strap_work = 0.0
	_cargo(delta)
	_load_mass = cargo_mass()
	var total := mass + _load_mass
	_push(delta)
	_wheels(total)


## Host: cargo on the deck either STICKS (static friction) or SLIDES.
## Stuck cargo is locked to the trolley with a joint: they move and turn as
## one rigid body, with no contact jitter between them. It comes unstuck when
## friction couldn't hold it any more, or when something lifts it (the hoist,
## someone's hands). Friction holds it while the grip it needs to ride along
## (its acceleration with the deck, plus gravity pulling it down a tilted deck)
## is at most `deck_friction` × how hard it's pressed onto the deck. So a ram,
## a dead stop, a steep ramp or a bump that unweights it breaks it loose.
## Sliding cargo gets the weaker `slide_friction` from the deck until it
## settles and sticks again (if the slope lets it).
func _cargo(delta: float) -> void:
	# The deck's horizontal acceleration this step: a crash is not noise, a
	# huge one-frame change counts at once.
	var accel := (linear_velocity - _deck_last_v) / delta * Vector3(1, 0, 1)
	_deck_last_v = linear_velocity
	var jolt := accel.length() > JOLT
	grip_need = 0.0
	var bodies := cargo()
	var upright := is_upright()
	for b in _joints.keys():
		if not is_instance_valid(b) or b.freeze:
			release_cargo(b)
		elif b in strapped:
			continue  # strapped: it goes wherever the trolley goes
		elif not upright or not b in bodies or _lifted(b):
			release_cargo(b)
	# On its side: nothing rides on the deck, it all falls off (but what's strapped).
	if not upright:
		return
	var n := global_basis.y
	var deck_top := deck.global_position + n * 0.05
	# Gravity alone, on this slope: the grip a load at rest needs (tan of the tilt).
	var slope_need := Vector3.UP.slide(n).length() / maxf(Vector3.UP.dot(n), 0.01)
	var resting := _resting_on_deck()
	for b in bodies:
		if b in strapped:
			continue
		# Held or hoisted: it's in someone's hands, not resting on the deck.
		if _lifted(b):
			continue
		# Only what sits on top of the deck rides on it. Something the
		# trolley bumped into or rolled onto (a motor that fell off the
		# front) isn't cargo, even inside the CargoArea.
		if not _joints.has(b) and not b in resting:
			continue
		var on_deck := b.global_position - n * (b.global_position - deck_top).dot(n)
		if _joints.has(b):
			var need := _grip_needed(b, delta, jolt, n)
			grip_need = maxf(grip_need, need)
			if need <= deck_friction:
				_cargo_last_v[b] = b.linear_velocity
				continue
			release_cargo(b)
			# The joint already dragged it along with the trolley this step;
			# friction could only have taken `hold` × delta off its speed, so
			# give it back the rest of its momentum: it slides on.
			var hold := slide_friction * 9.8
			var before: Vector3 = _cargo_last_v.get(b, b.linear_velocity)
			var change := (b.linear_velocity - before).slide(n)
			b.linear_velocity -= change - change.limit_length(hold * delta)
		var rel := (b.linear_velocity - point_velocity(on_deck)).slide(n)
		var spin := b.angular_velocity.dot(n) - angular_velocity.dot(n)
		# (Cargo that just came unstuck has no contact yet: it slides first.
		# On a slope steeper than sliding friction, it never settles: it slides off.)
		if rel.length() < 0.12 and absf(spin) < 0.3 and b in resting and slope_need < slide_friction:
			_stick(b)
			continue
		# Sliding: kinetic friction along the deck, measured and applied where
		# it meets the deck, as strong as how hard the load presses on it.
		var reduced := b.mass * mass / (b.mass + mass)
		var f := (-rel * reduced * 20.0).limit_length(slide_friction * b.mass * 9.8 * maxf(n.y, 0.0))
		b.apply_force(f, on_deck - b.global_position)
		apply_force(-f, on_deck - global_position)


## Host: the friction coefficient stuck cargo needs right now to keep riding
## along: the part of (its acceleration − gravity) along the deck, over the part
## pressing it into the deck. Its acceleration is the deck's, at the spot under
## its centre (measured on the trolley body: the jointed cargo's own velocity
## jitters). Smoothed over ~0.1 s (one-step spikes are contact noise) unless
## `jolt` (a crash).
func _grip_needed(b: Prop, delta: float, jolt: bool, n: Vector3) -> float:
	var v := point_velocity(b.global_position)
	var a: Vector3 = (v - _cargo_point_v.get(b, v)) / delta
	_cargo_point_v[b] = v
	var smooth: Vector3 = _cargo_accel.get(b, Vector3.ZERO).lerp(a, 0.15)
	_cargo_accel[b] = smooth
	var load := (a if jolt else smooth) + Vector3.UP * 9.8
	var pressing := load.dot(n)
	if pressing < 0.5:
		return INF  # thrown up off the deck: nothing holds it
	return load.slide(n).length() / pressing


## Bodies touching the top of the deck from above this step, centred over it
## (stuck cargo has no contacts: its joint turns them off).
func _resting_on_deck() -> Array:
	var out := []
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	var half := (deck.shape as BoxShape3D).size / 2.0
	for i in state.get_contact_count():
		var b := state.get_contact_collider_object(i) as RigidBody3D
		if b == null or b in out or shape_owner_get_owner(shape_find_owner(state.get_contact_local_shape(i))) != deck:
			continue
		var local := deck.to_local(b.global_position)
		if absf(local.x) > half.x or absf(local.z) > half.z or local.y < 0.0:
			continue
		# The normal on our side points into us: down, for a load on top.
		if state.get_contact_local_normal(i).dot(-global_basis.y) > 0.7:
			out.append(b)
	return out


## Is something lifting this cargo off the deck (the hoist, a crew member)?
func _lifted(b: Prop) -> bool:
	for h in mission.machines():
		if h is OverheadHoist and h.load_prop() == b and h.tension > b.mass * 9.8 * 0.15:
			return true
	for c in mission.crew.members():
		if c.hands._prop == b:
			return true
	return false


func _stick(b: Prop) -> void:
	var j := Generic6DOFJoint3D.new()
	j.name = "Grip_%s" % b.name
	add_child(j)
	j.global_position = b.global_position
	# Every axis is locked by default (limits on, zero range), and the two
	# bodies stop colliding with each other while joined.
	j.node_a = j.get_path_to(self)
	j.node_b = j.get_path_to(b)
	_joints[b] = j


## Host: let go of a piece of cargo (it slides, it's lifted, it's handed over).
func release_cargo(b: Node) -> void:
	var j: Node = _joints.get(b)
	_joints.erase(b)
	_cargo_last_v.erase(b)
	_cargo_accel.erase(b)
	strapped.erase(b)
	_cargo_point_v.erase(b)
	if is_instance_valid(j):
		j.free()


## Host: the load stays behind, wherever the trolley fell from.
func _fell_off_map() -> void:
	for b in _joints.keys():
		release_cargo(b)
	super._fell_off_map()


## Mass and yaw inertia of the trolley plus everything stuck to it: what the
## pushers and the wheels actually move (kg, kg·m²).
func _rigid_mass() -> float:
	var m := mass
	for b: Node in _joints:
		if is_instance_valid(b):
			m += (b as Prop).mass
	return m


func _rigid_yaw_inertia() -> float:
	var inertia := _own_yaw_inertia()
	for node: Node in _joints:
		if not is_instance_valid(node):
			continue
		var b := node as Prop
		var inv := PhysicsServer3D.body_get_direct_state(b.get_rid()).inverse_inertia
		var r := (b.global_position - global_position) * Vector3(1, 0, 1)
		inertia += (1.0 / inv.y if inv.y > 0.0 else 0.0) + b.mass * r.length_squared()
	return inertia


## Host: hold the trolley where (and how) the pushers hold it: handle just in
## front of them, pointing the way they face. A capped spring-damper on its
## position and on its heading, matched to how they're moving.
func _push(delta: float) -> void:
	pulls.clear()
	if pushers.is_empty():
		return
	var n := float(pushers.size())
	# Gains are sized for what actually moves: the trolley plus any cargo stuck
	# to it (a heavy load answers more slowly; the hands' strength is capped by
	# push_force / push_torque).
	var rigid_mass := _rigid_mass()
	var rigid_inertia := _rigid_yaw_inertia()
	for i in range(pushers.size() - 1, -1, -1):
		var id: int = pushers[i]
		var c := mission.crew.member(id)
		if c == null or c.knocked():
			pushers.remove_at(i)
			continue
		var yaw := c.global_rotation.y + PI / 2.0
		var fwd := Vector3(cos(yaw), 0.0, -sin(yaw))
		# Where this trolley's origin should be for the handle to sit in this
		# pusher's hands, facing their way.
		var held := Basis(Vector3.UP, yaw)
		var grip_offset := handle_point.position + Vector3(0, 0, 0.0 if n < 2 else (grip_spread if i == 0 else -grip_spread))
		var want := c.global_position + fwd * handle_reach - held * Vector3(grip_offset.x, 0.0, grip_offset.z)
		var err := (want - global_position) * Vector3(1, 0, 1)
		var drop: float = handle_point.global_position.y - c.global_position.y - _grip_height.get(id, 0.0)
		if err.length() > release_distance or absf(drop) > release_height or not is_upright():
			pushers.remove_at(i)
			mission.incident_log.tell(id, "You lost hold of the trolley")
			continue
		var last: Array = _pusher_last.get(id, [c.global_position, c.global_rotation.y])
		var pusher_v: Vector3 = (c.global_position - last[0]) / delta * Vector3(1, 0, 1)
		var pusher_w := angle_difference(last[1], c.global_rotation.y) / delta
		_pusher_last[id] = [c.global_position, c.global_rotation.y]
		# Position: critically damped, as accelerations, capped by the hands. Along its
		# length you push it; sideways (stepping aside) you pull it over, and the fixed
		# wheels' grip fights that: an empty one slides across, a loaded one barely.
		var k := hold_stiffness
		var v_flat := linear_velocity * Vector3(1, 0, 1)
		var along := global_basis.x
		var aside := global_basis.z
		var push := (err * k * k + (pusher_v - v_flat) * 2.0 * k).dot(along)
		# Sideways it only follows when you've stepped out of line (A/D): pushing and
		# turning keep you within `side_dead_zone` of it, so nothing tugs it sideways then.
		var lateral := err.dot(aside)
		var step := 0.0
		if absf(lateral) > side_dead_zone:
			# (No damping here: the fixed wheels' sideways grip already does that.)
			step = (lateral - signf(lateral) * side_dead_zone) * k * k
		var f := along * clampf(push * rigid_mass / n, -push_force, push_force) 			+ aside * clampf(step * rigid_mass / n, -side_force, side_force)
		# Heading: same on the yaw.
		var heading := heading()
		var yaw_err := angle_difference(heading, yaw)
		var kt := turn_stiffness
		var turn := (yaw_err * kt * kt + (pusher_w - angular_velocity.y) * 2.0 * kt) * rigid_inertia / n
		sleeping = false
		apply_central_force(f)
		pulls[id] = -f
		apply_torque(Vector3.UP * clampf(turn, -push_torque, push_torque))


## The way the trolley points (its +X axis), as a yaw angle.
func heading() -> float:
	return atan2(-global_basis.x.z, global_basis.x.x)


## Yaw inertia of the trolley body (kg·m²), from the physics engine.
func _own_yaw_inertia() -> float:
	var inv := PhysicsServer3D.body_get_direct_state(get_rid()).inverse_inertia
	return 1.0 / inv.y if inv.y > 0.0 else mass * (1.8 * 1.8 + 1.1 * 1.1) / 12.0


## Is any wheel touching something this step?
func _on_wheels() -> bool:
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	for i in state.get_contact_count():
		if str(shape_owner_get_owner(shape_find_owner(state.get_contact_local_shape(i))).name).begins_with("Wheel"):
			return true
	return false


## Host: fixed-axle grip, caster drag, rolling resistance.
## Their gains use what actually moves with the trolley (its body plus cargo
## stuck to it, not cargo sliding loose on top), or they overshoot every
## physics step and the wheels jitter instead of gripping. How much grip
## there is (the clamp) scales with the whole load.
func _wheels(total: float) -> void:
	# Wheels only grip and roll when they're on something (not while it hangs
	# from a hoist or tumbles).
	if not _on_wheels():
		return
	var weight := total * 9.8
	var rigid := _rigid_mass()
	var axle := fixed_axle.global_position
	var axle_at := Vector3(axle.x, global_position.y, axle.z)
	var side := global_basis.z
	var slip := point_velocity(axle_at).dot(side)
	var grip := clampf(-slip * rigid * axle_grip, -skid_friction * weight * 0.5, skid_friction * weight * 0.5)
	apply_force(side * grip, axle_at - global_position)
	# On the centreline at the caster end.
	var caster_at := global_position + global_basis.x * casters[0].position.x
	var caster_slip := point_velocity(caster_at).dot(side)
	# Swivel casters barely resist turning: sized by the trolley alone.
	var caster_force := clampf(-caster_slip * mass * caster_grip, -caster_friction * weight * 0.5, caster_friction * weight * 0.5)
	apply_force(side * caster_force, caster_at - global_position)
	# Rolling resistance as Coulomb friction: one continuous force, stiff near a
	# standstill (so it stops, and stays stopped) but never more than
	# `rolling_resistance` × weight. No on/off threshold to rock around. The
	# stiffness is sized by the trolley body (stuck cargo follows through its
	# joint), which keeps it stable.
	var ticks := float(Engine.physics_ticks_per_second)
	var v := linear_velocity * Vector3(1, 0, 1)
	apply_central_force((-v * mass * 0.5 * ticks).limit_length(rolling_resistance * weight))
	apply_central_force(-v * total * drag)
	if pushers.is_empty():
		# Left alone, it doesn't keep slowly turning either.
		var limit := rolling_resistance * weight * 0.6
		apply_torque(Vector3.UP * clampf(-angular_velocity.y * _own_yaw_inertia() * 0.5 * ticks, -limit, limit))


func _process(delta: float) -> void:
	super._process(delta)
	# On its side, the aim prompt says how to right it (after "[E] drag Trolley").
	note = "" if is_upright() else "then [R] to stand it up"
	strap_sound.level = 1.0 if strap_work > 0.0 else 0.0
	if strapped != _shown_strapped:
		_shown_strapped = strapped.duplicate()
		_fit_straps()
	# Wheels spin with the rolling speed; the casters swing to trail the motion.
	var v := linear_velocity if multiplayer.is_server() else (global_position - _last_pos) / maxf(delta, 0.0001)
	_last_pos = global_position
	# The wheels rumble with speed (louder and deeper with a load on).
	roll_sound.level = clampf(Vector2(v.x, v.z).length() / 1.8, 0.0, 1.0)
	_spin += v.dot(global_basis.x) * delta / wheel_radius
	for w in fixed_wheels:
		w.rotation.z = -_spin
	var at := casters[0].global_position
	var point_v := v + angular_velocity.cross(at - global_position) if multiplayer.is_server() else v
	var local_v := global_basis.inverse() * point_v
	var flat := Vector2(local_v.x, local_v.z)
	if flat.length() > 0.15:
		_caster_yaw = lerp_angle(_caster_yaw, atan2(-flat.y, flat.x), 1.0 - exp(-8.0 * delta))
	for c in casters:
		c.rotation.y = _caster_yaw
		c.get_child(0).rotation.z = -_spin


func net_get() -> Array:
	var paths := PackedStringArray()
	for b in strapped:
		if is_instance_valid(b):
			paths.append(str(mission.get_path_to(b)))
	return super.net_get() + [pushers, pulls, paths, strap_work, _load_mass]


func net_set(s: Array) -> void:
	super.net_set(s)
	var n := s.size()
	pushers = s[n - 5]
	pulls = s[n - 4]
	strapped.clear()
	for path: String in s[n - 3]:
		var b := mission.get_node_or_null(path) as Prop
		if b:
			strapped.append(b)
	strap_work = s[n - 2]
	_load_mass = s[n - 1]


## Every peer: lay the two strap bands across the deck over what's strapped
## down (or hide them). Each runs from one deck edge, tight over the load,
## to the other: the outline of the load's collision shapes in the band's
## cross-section (rays all around it), pulled taut (its convex hull).
func _fit_straps() -> void:
	straps.visible = not strapped.is_empty()
	if strapped.is_empty():
		return
	# Where the load is, from its meshes (in trolley space).
	var box := AABB()
	var first := true
	var to_here := global_transform.affine_inverse()
	for b in strapped:
		if not is_instance_valid(b):
			continue
		for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
			if mi.is_visible_in_tree():
				var bb := (to_here * mi.global_transform) * mi.get_aabb()
				box = bb if first else box.merge(bb)
				first = false
	var bands := straps.get_children()
	for i in bands.size():
		var x := box.get_center().x + box.size.x * (0.3 if i == 0 else -0.3)
		var band := bands[i] as MeshInstance3D
		band.position = Vector3(x, 0.0, 0.0)
		band.mesh = _ribbon(_strap_path(x, box))


## The strap's path across the deck at trolley-space `x`, as (z, y) points
## from one deck edge to the other.
func _strap_path(x: float, box: AABB) -> PackedVector2Array:
	var deck_top := deck.position.y + (deck.shape as BoxShape3D).size.y / 2.0 + 0.005
	var edge := (deck.shape as BoxShape3D).size.z / 2.0
	var centre := Vector2(box.get_center().z, maxf(box.get_center().y, deck_top + 0.05))
	var reach := box.size.length() + 0.5
	var space := get_world_3d().direct_space_state
	var points: Array[Vector2] = [Vector2(-edge, deck_top), Vector2(edge, deck_top)]
	for k in 25:
		# All the way round, from below one side to below the other.
		var angle := lerpf(-0.6, PI + 0.6, k / 24.0)
		var out := Vector2(cos(angle), sin(angle))
		var from := centre + out * reach
		var q := PhysicsRayQueryParameters3D.create(to_global(Vector3(x, from.y, from.x)), to_global(Vector3(x, centre.y, centre.x)), collision_layer)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not hit.collider in strapped:
			continue
		var at := to_local(hit.position)
		if at.y > deck_top:
			points.append(Vector2(at.z, at.y) + out * 0.012)
	# Pulled taut: the upper convex hull, left edge to right edge.
	points.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var hull := PackedVector2Array()
	for pt in points:
		while hull.size() >= 2 and (hull[-1] - hull[-2]).cross(pt - hull[-2]) >= 0.0:
			hull.remove_at(hull.size() - 1)
		hull.append(pt)
	return hull


## A flat band strap_width wide along `path` (z, y), in the plane x = 0.
func _ribbon(path: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := strap_width / 2.0
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var d := (b - a).normalized()
		var normal := Vector3(0, d.x, -d.y)  # away from the load
		var corners := [Vector3(-w, a.y, a.x), Vector3(w, a.y, a.x), Vector3(w, b.y, b.x), Vector3(-w, b.y, b.x)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(normal)
			st.add_vertex(corners[idx])
	return st.commit()
