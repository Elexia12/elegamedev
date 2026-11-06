class_name Hands
extends Node
## Hands-on physics. Owner side:
##   [E]       grab or let go of the aimed Prop (at the exact point you aimed)
##   RMB       throw what you're carrying
##   [R]       turn it: free → upright → flat (stand a brace post up, lay a beam down)
## Host side: a capped spring pulls the grab point toward a spot in front of
## your face. Light props get carried. Heavy props only get dragged, unless
## enough crew have their hands on it: lifting strength adds up (`lift_share`
## of grab_force each), and if a teammate lets go and you can't hold it alone,
## it comes down. Grab a long object by its end and it swings.
##
## What you carry alone sits in your hands, moving with you: small things in
## your right hand, anything bigger than `one_hand_size` in both. Carrying
## anything, you can't use a tool. Heavy things you drag, and things you carry
## with others, stay at arm's length. The Head's ArmL / ArmR meshes reach for
## whatever you hold, on every peer (`held_path`).

enum Align { FREE, UPRIGHT, FLAT }
## From the wrist to the middle of the palm, and the forearm's length (m): as on
## the body's arm.
const PALM := 0.075
## A valve wheel's rim: how far round from the centre, and how thick its tube is (valve.tscn).
const VALVE_RIM_RADIUS := 0.25
const VALVE_RIM_TUBE := 0.05
const FOREARM := 0.27
## Half a palm's thickness: how far the middle of the hand sits off a surface (m).
const PALM_THICKNESS := 0.014
## How far outside something the search for its surface starts (m).
const REACH_IN := 0.25
## From the middle of the palm to the fingertips (m).
const PALM_TO_FINGERTIP := 0.12
## How closed the fingers are: empty, on a flat face, hooked over an edge, around the
## trolley's bar, around a tool's handle. And the angle (radians) that's a full curl
## over the two knuckles' worth of following a surface.
const RELAXED_CURL := 0.3
const FLAT_CURL := 0.06
const HOOK_CURL := 0.7
const BAR_CURL := 0.72
const TOOL_CURL := 0.8
const HALF_PI_CURL := 1.3
## Which way the hand runs on a tool's handle, from your eyes: forward and a little
## down, so the fingers wrap under it and the thumb lands on top, like holding a sword.
const TOOL_FINGERS := Vector3(0.0, -0.36, -0.93)
## Which way the back of the hand faces on a tool, from your eyes: up and to the right.
const TOOL_HAND_BACK := Vector3(0.7, 0.7, 0.0)
## Fastest the hands' own movement is passed on (m/s): a respawn isn't a movement.
const FOLLOW_LIMIT := 15.0
const ALIGN_NAMES := ["free", "upright", "flat"]

## Longest side (m) of what fits in one hand. Anything bigger takes both.
@export var one_hand_size := 0.35
## Max distance to start a grab.
@export var reach := 4.0
## Max force one crew member applies (N).
@export var grab_force := 950.0
## Share of grab_force one crew member can hold up (58 kg each: four people lift
## 232 kg, so a 180 kg beam but never the 450 kg motor).
@export_range(0.0, 1.0) var lift_share := 0.6
@export var stiffness := 60.0
@export var damping := 12.0
@export_group("In your hands")
## How tightly what you carry alone follows your hands.
@export var hold_stiffness := 220.0
@export var hold_damping := 30.0
## Where a one-handed item sits, from your eyes (right, up, back: m): high enough
## that you see your hand under it.
@export var one_hand_spot := Vector3(0.25, -0.16, -0.6)
## Where a two-handed item sits, plus however deep it is from here, so it clears
## your face.
@export var two_hand_spot := Vector3(0.0, -0.5, -0.4)
## Looking down you reach out and lower it this far from your eyes (m): that's
## how you set something down gently.
@export var set_down_reach := 1.3
@export_group("Taking a tool out")
## How quickly a tool comes up and goes away (1/s). Lower is slower.
@export var draw_response := 13.0
## How much it settles as it arrives: 1 stops dead, lower swings past and back.
@export_range(0.4, 1.0) var draw_damping := 0.7
## Where a tool is when it's away, from where you hold it (right, up, back: m).
## Off the bottom of your screen.
@export var tool_away_offset := Vector3(0.12, -0.55, 0.3)
## How it's turned when away (radians): head of the tool down and in.
@export var tool_away_tilt := Vector3(-1.2, 0.0, -0.35)
## Where other players see your hand go for it, from your feet: the tool belt.
@export var belt_spot := Vector3(0.32, 0.95, 0.0)
@export_group("Holding a tool")
## Standing still, the tool moves gently with your breathing: how much it turns
## (radians) and rises (m), breaths per second.
@export var idle_sway := Vector3(0.025, 0.012, 0.02)
@export var idle_rise := 0.006
@export var idle_rate := 0.3
## Walking, it bobs with your steps: side to side and up and down (m) per step,
## and how far a whole step cycle takes you (m), so it keeps time with your feet.
@export var walk_bob := Vector3(0.012, 0.016, 0.0)
@export var walk_stride := 1.6
## Badly hurt (breathing hard), the sway grows this many times, and quicker:
## hurt hands aren't steady.
@export var tired_sway := 3.0
@export_group("Cranking a valve")
## Where on the wheel's rim the hands take hold, either side of its top (radians).
@export var crank_grip_spread := 0.85
## How far a hand travels round with the rim before it lets go and takes a new
## grip (radians), and how quickly it reaches back (radians per second).
@export var crank_travel := 1.05
@export var crank_regrip_speed := 7.0
## How far a hand lifts off the rim while it reaches back for a new grip (m).
@export var crank_lift := 0.05
@export_group("Against walls")
## Your own tool and hand are drawn in front of you, not simulated, so up against a
## wall or a crate they'd go into it. Instead they draw back and down, out of the
## way, like an arm lowering a tool (straight back, it would loom at your face):
## this way (from your eyes: right, up, back), as far as needed, up to
## `wall_pull_max` m.
@export var wall_pull := Vector3(0.0, -0.7, 0.7)
@export var wall_pull_max := 0.75
## How far past the tool's head it keeps clear (m).
@export var wall_margin := 0.05
## The tool's far end, from where you hold it (m): the part that would hit first.
@export var tool_tip := Vector3(0.0, 0.15, -0.3)
## Drawn back all the way, the tool's head tips up this far (radians).
@export var wall_tilt := 0.6
@export_group("")
## Grab breaks when the prop is this far from where the player holds it.
@export var break_distance := 3.0
## Lifting with others, the load sits between you, not in your hands: get further
## than this from where your hands are on it (m, out from your body, at any height)
## and it slips out of them. Stay close and talk, or one of you loses it.
@export var grip_reach := 1.4
## How long you can be over that reach before you lose it (s): a stumble is fine.
@export var overreach_time := 0.4
## Taking hold from a step away, how long you have to step in before it counts (s).
@export var take_hold_time := 1.0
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
## How far your own arms can stretch, drawn, from the shoulder (m). A bit longer
## than real, since they start off screen; past it, the hand stops short of what
## it's reaching for.
@export var arm_reach := 1.2
## Where other players see a tool held, from the eyes (right, up, back: m). Your
## own view holds it further out than a real arm reaches.
@export var body_tool_spot := Vector3(0.2, -0.5, -0.36)

## Owner: what we asked the host to hold, and how we want it turned.
var holding: Prop = null:
	set(p):
		if is_instance_valid(holding):
			holding.has_local_hold = false
		holding = p
		held_path = crew.path_to(p) if p else ""
## Replicated from the owner: what this crew member holds, so every peer can
## pose their arms.
var held_path := ""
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
## Host: how long a shared load has been out of your reach (s), and whether it has
## been within it since you took hold.
var _overreach := 0.0
var _had_in_reach := false
var _held_for := 0.0
## Host: where the hands were last step, and the held item's turn relative to you.
var _last_spot := Vector3.ZERO
var _was_in_hand := false
var _held_basis := Basis.IDENTITY
## Host: which way round it stands relative to you, once you've turned it upright
## in your hands (needs working out again when false).
var _upright_basis := Basis.IDENTITY
var _upright_known := false
var _last_yaw := 0.0

## Which tool the hand actually has (-1: none), and how far it's come up, 0 to 1.
## `CrewMember.tool` changes at once; this catches up, one tool down before the next
## comes up. Worked out on each peer from replicated state, so it costs no traffic.
var _tool_in_hand := -1
var _draw := 0.0
## Working the tool: how much (eases in and out), and where in the stroke.
var _work := 0.0
var _work_phase := 0.0
## Where the working part (a ratchet's lever) rests.
var _part_rest := {}
## Cranking a valve: the wheel, each hand's place round its rim (radians, in the
## wheel's plane), whether each is reaching back for a new grip, and the spin we saw last.
var _crank_valve: Valve = null
var _crank_angle: Array[float] = [0.0, 0.0]
var _crank_regrip: Array[bool] = [false, false]
var _crank_spin := 0.0
## Your own tool drawn back from a wall: how far it needs to be (found each physics
## step), and how far it is (eased).
var _wall_needed := 0.0
var _wall_back := 0.0
## Idle: time breathing, distance walked (for the step bob), and where we were.
var _idle_time := 0.0
var _walked := 0.0
var _last_feet := Vector3.ZERO
var _walking := 0.0
var _draw_speed := 0.0
var _tool_home := Vector3.ZERO

## Where each hand lies on what's held ("at", "normal" in the item's space; empty
## without one).
var _grip_l := {}
var _grip_r := {}
var _hand_rest_l := Basis.IDENTITY
var _hand_rest_r := Basis.IDENTITY

@onready var arm_l: Node3D = $"../Head/Camera3D/ArmL"
@onready var arm_r: Node3D = $"../Head/Camera3D/ArmR"


func _ready() -> void:
	crew = get_parent() as CrewMember
	_hand_rest_l = (arm_l.get_node("Hand") as Node3D).basis
	_hand_rest_r = (arm_r.get_node("Hand") as Node3D).basis
	_tool_home = (crew.get_node("Head/Camera3D/ToolModel") as Node3D).position


## Can this player, with whoever else has hold of it, lift `p` off the ground,
## or only drag it?
func can_lift(p: Prop) -> bool:
	return strain(p) <= 1.0


## Can this player alone lift (and so throw) `p`?
func can_lift_alone(p: Prop) -> bool:
	return p.mass * 9.8 <= grab_force * lift_share


## Does `p` take both hands? Too big for one, or too heavy to lift alone and
## you're straining at it with everything you have.
func both_hands(p: Prop) -> bool:
	return p.longest_side() > one_hand_size or not can_lift_alone(p)


## `p`'s weight as a share of what everyone on it (counting us) can hold up.
func strain(p: Prop) -> float:
	var n := p.carriers if holding == p or _prop == p else p.carriers + 1
	return p.mass * 9.8 / (grab_force * lift_share * maxi(n, 1))


## Owner: grab `p` at world point `at`, `dist` metres from the camera.
func grab(p: Prop, at: Vector3, dist: float) -> void:
	if not p.is_grabbable() or dist > reach:
		return
	crew.cancel_hold()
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


## Owner: the host dropped our grab.
func on_dropped(msg: String) -> void:
	holding = null
	if msg != "":
		crew.toast(msg)


func prompt() -> String:
	var t := "[E] let go of %s · [R] turn (%s)" % [holding.display_name, ALIGN_NAMES[align]]
	if can_lift_alone(holding):
		t += " · RMB throw"
	if holding.fragility > 0.0:
		t += "\nFragile: look down before letting go to set it down gently"
	return t


func host_start(path: String, offset: Vector3, distance: float) -> void:
	_hold_prop(crew.mission.get_node_or_null(path) as Prop)
	_offset = offset
	_distance = distance
	_align = Align.FREE
	_was_in_hand = false
	_upright_known = false


func host_stop() -> void:
	_hold_prop(null)


## Host: every change of what we hold goes through here, to keep the count.
func _hold_prop(p: Prop) -> void:
	_had_in_reach = false
	_overreach = 0.0
	_held_for = 0.0
	if is_instance_valid(_prop):
		_prop.carriers -= 1
	_prop = p
	if p:
		p.carriers += 1


func _exit_tree() -> void:
	_hold_prop(null)


func host_align(mode: int) -> void:
	_align = mode
	_upright_known = false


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
	_find_grips()
	_wall_needed = _tool_clearance() if crew.is_multiplayer_authority() and _tool_in_hand >= 0 else 0.0
	if _prop == null:
		return
	if not is_instance_valid(_prop) or _prop.freeze:
		_drop("")
		return
	var in_hand := _in_hand()
	var target := _hand_spot() if in_hand else crew.head.global_position - crew.head.global_basis.z * _distance
	# The hands move: what's in them follows, instead of trailing behind.
	var hands_v := Vector3.ZERO
	var yaw := crew.head.global_rotation.y
	if in_hand and _was_in_hand:
		hands_v = ((target - _last_spot) / delta).limit_length(FOLLOW_LIMIT)
	elif in_hand:
		_held_basis = Basis(Vector3.UP, yaw).inverse() * _prop.global_basis.orthonormalized()
		_last_yaw = yaw
	_was_in_hand = in_hand
	_last_spot = target
	# With the object turned, or in your hands, hold it by its centre so it doesn't swing around.
	var gp := _prop.to_global(_offset if _align == Align.FREE and not in_hand else Vector3.ZERO)
	if gp.distance_to(target) > break_distance + (1.0 if _align != Align.FREE else 0.0):
		_drop("Lost your grip on %s" % _prop.display_name)
		return
	# (Taking hold from a step away, you get a moment to step in.)
	_held_for += delta
	var shared := _prop.carriers > 1 and can_lift(_prop)
	var out_of_reach := grip_distance() > grip_reach
	_had_in_reach = _had_in_reach or (shared and not out_of_reach)
	var counts := _had_in_reach or _held_for > take_hold_time
	_overreach = _overreach + delta if shared and counts and out_of_reach else 0.0
	if _overreach > overreach_time:
		_overreach = 0.0
		_drop("Lost your grip on %s" % _prop.display_name)
		return
	# Everyone on it shares the work (their pulls add up to one spring).
	var share := _prop.mass / maxi(_prop.carriers, 1)
	var pull := hold_stiffness if in_hand else stiffness
	var damp := hold_damping if in_hand else damping
	var force := ((target - gp) * pull - (_prop.point_velocity(gp) - hands_v) * damp) * share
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
	if in_hand and _align != Align.FLAT:
		# It turns with you: the way you picked it up, or standing upright.
		var relative := _held_basis
		if _align == Align.UPRIGHT:
			if not _upright_known:
				_upright_basis = Basis(Vector3.UP, yaw).inverse() * _standing_basis(_prop.global_basis)
				_upright_known = true
			relative = _upright_basis
		var want_q := (Basis(Vector3.UP, yaw) * relative).get_rotation_quaternion()
		var q := want_q * _prop.global_basis.orthonormalized().get_rotation_quaternion().inverse()
		if q.w < 0.0:
			q = -q
		var yaw_rate := angle_difference(_last_yaw, yaw) / delta
		var turn := Vector3(q.x, q.y, q.z) * 2.0 * 100.0 + (Vector3.UP * yaw_rate - _prop.angular_velocity) * 20.0
		_prop.apply_torque((inertia * turn).limit_length(grab_force * 1.5))
	elif _align == Align.FREE:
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
	_last_yaw = yaw


## `b` stood up: its Y axis straight up, facing as near as it can to how it faces now.
func _standing_basis(b: Basis) -> Basis:
	var front := b.orthonormalized().z.slide(Vector3.UP)
	if front.length() < 0.2:
		front = b.orthonormalized().x.slide(Vector3.UP)
	var z := front.normalized()
	return Basis(Vector3.UP.cross(z), Vector3.UP, z)


## Host: are we carrying it by ourselves? (Dragged, or shared, it stays out there.)
func _in_hand() -> bool:
	return _prop.carriers == 1 and can_lift_alone(_prop)


## Host: how far out from your body the nearest place your hands are on what you
## hold is (m), measured from the line between your knees and your eyes, so a load
## low by your feet is as close as one at your chest. Until the hands know what they
## hold (the owner tells everyone), its centre.
func grip_distance() -> float:
	if _prop == null:
		return 0.0
	var points: Array[Vector3] = []
	if _shown_prop() == _prop:
		for g: Dictionary in [_grip_l, _grip_r]:
			if not g.is_empty():
				points.append(_prop.to_global(g.at))
	if points.is_empty():
		points.append(_prop.global_position)
	var low := crew.global_position + Vector3.UP * 0.4
	var high := crew.head.global_position
	var nearest := INF
	for at in points:
		nearest = minf(nearest, at.distance_to(Geometry3D.get_closest_point_to_segment(at, low, high)))
	return nearest


## Host: where our hands hold it right now.
func _hand_spot() -> Vector3:
	return hand_spot_for(_prop)


## Where our hands would hold `p` right now.
func hand_spot_for(p: Prop) -> Vector3:
	var spot := one_hand_spot
	if both_hands(p):
		# As far out as it's deep from here: a tall thin thing comes in close.
		spot = two_hand_spot + Vector3.FORWARD * p.half_width_along(crew.head.global_basis.z)
	var down := clampf((-crew.head.rotation.x - 0.5) / 0.95, 0.0, 1.0)
	spot.z = lerpf(spot.z, minf(spot.z, -set_down_reach), down)
	return crew.head.global_transform * spot


## Every peer: the arms reach for what this crew member holds. With nothing to
## hold, the right hand has the tool, if it's out; a free hand is out of sight.
func _process(delta: float) -> void:
	# Your own hands don't wait for the network (dragged or shared, it's out there).
	if is_instance_valid(holding) and not multiplayer.is_server():
		holding.has_local_hold = holding.carriers == 1 and can_lift_alone(holding)
		holding.local_hold = hand_spot_for(holding)
	var held := _shown_prop()
	var pushed := crew.pushing() if crew.mission else null
	var valve := crew.cranked_valve() if not held and not pushed else null
	var both := pushed != null or valve != null or (held != null and both_hands(held))
	_update_draw(delta, held != null or pushed != null or valve != null)
	crew.tool_model.visible = _tool_in_hand >= 0
	var awake := not crew.knocked()
	# Nothing in it, the right hand is out of sight too.
	var right := awake and (_tool_in_hand >= 0 or held != null or pushed != null or valve != null)
	var left := awake and both
	var mine := crew.is_multiplayer_authority()
	arm_r.visible = right and mine
	arm_l.visible = left and mine
	var away := 1.0 - _draw
	var tilt := Basis.from_euler(tool_away_tilt * away)
	# Working it: back and forth around its pivot (a wrench around the bolt).
	var stroke := _work_stroke(delta)
	var t := shown_tool()
	var work_turn := Basis.from_euler(t.work_swing * stroke)
	var work_shift := t.work_pivot - work_turn * t.work_pivot + t.work_push * stroke
	tilt = tilt * work_turn
	# Held, not worked: it breathes with you, and bobs as you walk.
	var idle := _idle(delta)
	var held_still := _draw * (1.0 - _work)
	tilt = tilt * Basis.from_euler((idle[0] as Vector3) * held_still)
	work_shift += (idle[1] as Vector3) * held_still
	# Up against something, it draws back toward you, its head tipping up.
	_wall_back = lerpf(_wall_back, _wall_needed if mine else 0.0, 1.0 - exp(-18.0 * delta))
	var wall_back := wall_pull.normalized() * _wall_back
	tilt = tilt * Basis(Vector3.RIGHT, wall_tilt * _wall_back / maxf(wall_pull_max, 0.01))
	# Scaled up out of the hand as it leaves the belt, where another player can see it.
	crew.tool_model.basis = tilt.scaled(Vector3.ONE * clampf(_draw / 0.25, 0.01, 1.0))
	if mine:
		crew.tool_model.position = _tool_home + tool_away_offset * away + work_shift + wall_back
	# Physics moves things 60 times a second, but your arms ride your view, which is
	# drawn every frame. So your own hands go where things are drawn this frame: the
	# trolley or what you carry between physics steps, your tool on the camera.
	# Otherwise they sit still for a few frames, then jump, and look blurred.
	var item: Node3D = pushed if pushed else held
	var item_xf := Transform3D()
	if item:
		item_xf = item.get_global_transform_interpolated() if mine else item.global_transform
	var view_basis := crew.camera.global_basis if mine else crew.head.global_basis
	var tool_at := crew.camera.global_transform * crew.tool_model.position if mine else crew.tool_model.global_position
	var at_r := tool_at
	var body_at_r := crew.head.global_transform * body_tool_spot
	var at_l := Vector3.ZERO
	var hand_r: Variant = null
	var hand_l: Variant = null
	var body_hand_r: Variant = null
	var curl_r := RELAXED_CURL
	var curl_l := RELAXED_CURL
	var head_basis := crew.head.global_basis
	if valve:
		# Both hands on the rim, travelling round with it, hand over hand.
		var poses := _crank_hands(valve, delta)
		at_l = poses[0][0]
		hand_l = poses[0][1]
		at_r = poses[1][0]
		hand_r = poses[1][1]
		body_at_r = at_r
		body_hand_r = hand_r
		curl_l = BAR_CURL
		curl_r = BAR_CURL
	elif pushed:
		# Palms down on the bar.
		var grip: Vector3 = item_xf * (pushed.global_transform.affine_inverse() * pushed.grip_for(crew))
		var up: Vector3 = item_xf.basis.y
		var top: Vector3 = grip + up * (pushed.handle_bar_radius as float)
		var pose_l := _palm_on(top - head_basis.x * 0.22, up, -head_basis.z)
		var pose_r := _palm_on(top + head_basis.x * 0.22, up, -head_basis.z)
		at_l = pose_l[0]
		hand_l = pose_l[1]
		at_r = pose_r[0]
		hand_r = pose_r[1]
		body_at_r = at_r
		body_hand_r = hand_r
		curl_l = BAR_CURL
		curl_r = BAR_CURL
	elif held and both:
		# Flat on its sides, fingers forward.
		if not _grip_l.is_empty():
			var pose_l := _palm_on(item_xf * _grip_l.at, item_xf.basis.orthonormalized() * _grip_l.normal, -head_basis.z)
			at_l = pose_l[0]
			hand_l = pose_l[1]
			curl_l = _grip_l.curl
		if not _grip_r.is_empty():
			var pose_r := _palm_on(item_xf * _grip_r.at, item_xf.basis.orthonormalized() * _grip_r.normal, -head_basis.z)
			at_r = pose_r[0]
			hand_r = pose_r[1]
			curl_r = _grip_r.curl
		body_at_r = at_r
		body_hand_r = hand_r
	elif held and not _grip_r.is_empty():
		# Under it, palm up, fingers forward: it rests on your hand.
		var pose_r := _palm_on(item_xf * _grip_r.at, item_xf.basis.orthonormalized() * _grip_r.normal, -head_basis.z)
		at_r = pose_r[0]
		hand_r = pose_r[1]
		curl_r = _grip_r.curl
		body_at_r = at_r
		body_hand_r = hand_r
	elif _tool_in_hand >= 0:
		# A fist around the handle: the back of the hand up and out, where you can see
		# it, fingers wrapping down its right side and under.
		var radius := shown_tool().grip_radius
		var across := view_basis * tilt * TOOL_FINGERS
		var back_of_hand := (view_basis * tilt * TOOL_HAND_BACK).normalized()
		body_at_r = (crew.global_transform * belt_spot).lerp(body_at_r + crew.head.global_basis * work_shift, _draw)
		var pose_r := _palm_on(tool_at + back_of_hand * radius, back_of_hand, across)
		at_r = pose_r[0]
		hand_r = pose_r[1]
		var body_pose := _palm_on(body_at_r + back_of_hand * radius, back_of_hand, across)
		body_at_r = body_pose[0]
		body_hand_r = body_pose[1]
		curl_r = TOOL_CURL
	if arm_r.visible:
		_pose_arm(arm_r, at_r, hand_r, false)
	if arm_l.visible:
		_pose_arm(arm_l, at_l, hand_l, true)
	# What everyone else sees: the body's own arms.
	crew.body.reach(true, right, body_at_r, body_hand_r)
	crew.body.reach(false, left, at_l, hand_l)
	(arm_r.get_node("Hand") as CrewHand).curl = curl_r
	(arm_l.get_node("Hand") as CrewHand).curl = curl_l
	crew.body.hand_r.curl = curl_r
	crew.body.hand_l.curl = curl_l
	# On another player, the tool is in their body's hand.
	if not mine and crew.tool_model.visible:
		# Where their hand is drawn this frame, between physics steps.
		var wrist := crew.body.wrist_r.get_global_transform_interpolated()
		var into_palm := wrist.basis.z.normalized()
		crew.tool_model.global_position = wrist * (Vector3.DOWN * PALM) - into_palm * (PALM_THICKNESS + shown_tool().grip_radius)


## Every frame, cranking: where each hand is on the wheel, [[left at, turn], [right at, turn]].
## Each grip goes round with the rim as it turns; past `crank_travel` it lets go and
## reaches back to where it took hold, lifted off the rim, then grips again. The hands
## start half a stroke apart, so they never let go together.
func _crank_hands(valve: Valve, delta: float) -> Array:
	var wheel := valve.wheel.get_parent() as Node3D
	var spin := valve.wheel.rotation.y
	var to_me := crew.head.global_position - wheel.global_position
	# The wheel faces you: which way is "out" of it, and where its top and your left are.
	var axis := wheel.global_basis.y.normalized()
	if axis.dot(to_me) < 0.0:
		axis = -axis
	var local_up := wheel.global_basis.inverse() * Vector3.UP
	var top := atan2(local_up.z, local_up.x)
	var left_first := (wheel.global_transform * _rim(top + crank_grip_spread) - wheel.global_position).dot(crew.head.global_basis.x) < 0.0
	var side := 1.0 if left_first else -1.0
	var rest: Array[float] = [top + crank_grip_spread * side, top - crank_grip_spread * side]
	if _crank_valve != valve:
		_crank_valve = valve
		_crank_spin = spin
		_crank_angle.assign([rest[0], rest[1] - crank_travel * 0.5 * signf(rest[1] - rest[0])])
		_crank_regrip.assign([false, false])
	var turned := angle_difference(_crank_spin, spin)
	_crank_spin = spin
	var out: Array = []
	for i in 2:
		if _crank_regrip[i]:
			_crank_angle[i] = move_toward(_crank_angle[i], rest[i], crank_regrip_speed * delta)
			if is_equal_approx(_crank_angle[i], rest[i]):
				_crank_regrip[i] = false
		else:
			_crank_angle[i] -= turned
			if absf(angle_difference(rest[i], _crank_angle[i])) > crank_travel:
				_crank_regrip[i] = true
		var rim := wheel.global_transform * _rim(_crank_angle[i])
		var outward := (rim - wheel.global_position).normalized()
		var lift := crank_lift if _crank_regrip[i] else 0.0
		# Palm on the front of the rim, fingers over its outside edge.
		out.append(_palm_on(rim + axis * (VALVE_RIM_TUBE + lift), axis, outward))
	return out


## A point on the wheel's rim at this angle, in the (unspinning) wheel's space.
func _rim(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle)) * VALVE_RIM_RADIUS


## Every frame: how the held tool turns and moves for breathing and walking
## ([turn, shift] in ToolModel's space).
func _idle(delta: float) -> Array:
	var feet := crew.global_position
	var step := (feet - _last_feet) * Vector3(1, 0, 1)
	_last_feet = feet
	if step.length() > 1.0:
		step = Vector3.ZERO
	var on_ground := crew.is_on_floor() or not crew.is_multiplayer_authority()
	_walking = lerpf(_walking, clampf(step.length() / maxf(delta, 0.0001) / 4.5, 0.0, 1.5) if on_ground else 0.0, 1.0 - exp(-8.0 * delta))
	_walked += step.length()
	var tired := 1.0 + (tired_sway - 1.0) * crew.vitals.heavy
	_idle_time += delta * tired
	var b := _idle_time * idle_rate * TAU
	var turn := Vector3(sin(b) * idle_sway.x, sin(b * 0.5 + 1.3) * idle_sway.y, sin(b * 0.7 + 2.1) * idle_sway.z) * tired
	var shift := Vector3(0.0, sin(b) * idle_rise * tired, 0.0)
	var w := _walked / maxf(walk_stride, 0.01) * TAU
	shift += Vector3(sin(w) * walk_bob.x, -absf(sin(w)) * walk_bob.y, 0.0) * _walking
	turn += Vector3(0.0, 0.0, sin(w) * walk_bob.x * 2.0) * _walking
	return [turn, shift]


## Every frame: where in a stroke the tool is, -1 to 1, scaled by how much it's
## working (easing in and out, so it doesn't snap into the motion). Also turns the
## working part, like the ratchet's lever.
func _work_stroke(delta: float) -> float:
	var t := shown_tool()
	var on := crew.working and _tool_in_hand == crew.tool and _draw > 0.8
	_work = move_toward(_work, 1.0 if on else 0.0, delta * 5.0)
	if _work > 0.0:
		_work_phase = fmod(_work_phase + delta * t.work_rate, 1.0)
	else:
		_work_phase = 0.0
	var stroke := sin(_work_phase * TAU) * _work
	if t.work_part:
		if not _part_rest.has(t):
			_part_rest[t] = t.work_part.basis
		t.work_part.basis = (_part_rest[t] as Basis) * Basis.from_euler(t.work_part_swing * stroke)
	return stroke


## Owner, each physics step: how far your tool must draw back (along `wall_pull`) so
## that neither its far end nor your hand is inside a wall or a prop (m). Tries a few
## depths, nearest first, with rays from your eyes.
func _tool_clearance() -> float:
	var steps := 6
	for i in steps + 1:
		var back := wall_pull_max * i / steps
		if _tool_clear(wall_pull.normalized() * back):
			return back
	return wall_pull_max


func _tool_clear(shift: Vector3) -> bool:
	var head := crew.head.global_transform
	var space := crew.get_world_3d().direct_space_state
	for spot: Vector3 in [_tool_home + tool_tip + shift, _tool_home + shift]:
		var to := head * spot
		var along := (to - head.origin).normalized()
		var query := PhysicsRayQueryParameters3D.create(head.origin, to + along * wall_margin, 1 | 4)
		query.exclude = [crew.get_rid()]
		if not space.intersect_ray(query).is_empty():
			return false
	return true


## The tool whose model is showing: during a change, the old one until it's down.
func shown_tool() -> CrewTool:
	return crew.tools[_tool_in_hand] if _tool_in_hand >= 0 else crew.current_tool()


## Every frame: bring the hand's tool toward the one wanted, on a spring, so changing
## your mind halfway never makes it jump. Only looks: the tool itself works at once.
func _update_draw(delta: float, hands_full: bool) -> void:
	if hands_full:
		# The hand has already gone to what you grabbed.
		_tool_in_hand = -1
		_draw = 0.0
		_draw_speed = 0.0
		return
	var wanted := mini(crew.tool, crew.tools.size() - 1) if crew.tool_out else -1
	if _tool_in_hand != wanted and _draw <= 0.03:
		_tool_in_hand = wanted
		_draw = 0.0
		_draw_speed = 0.0
	var target := 1.0 if wanted >= 0 and _tool_in_hand == wanted else 0.0
	var step := minf(delta, 1.0 / 30.0)
	_draw_speed += (draw_response * draw_response * (target - _draw) - 2.0 * draw_damping * draw_response * _draw_speed) * step
	_draw = maxf(_draw + _draw_speed * step, 0.0)


## What these hands hold, on every peer.
func _shown_prop() -> Prop:
	return crew.mission.get_node_or_null(held_path) as Prop if crew.mission and held_path != "" else null


## A hand lying flat on a surface: where its wrist goes, and how it's turned (a
## right hand; fingers down -Y, palm facing -Z). `fingers` is roughly the way they point.
func _palm_on(at: Vector3, normal: Vector3, fingers: Vector3) -> Array:
	var along := fingers.slide(normal)
	if along.length() < 0.01:
		along = Vector3.FORWARD.slide(normal)
	along = along.normalized()
	var turned := Basis(-along.cross(normal), -along, normal)
	return [at + normal * PALM_THICKNESS - along * PALM, turned]


## Every physics step: find the real surface under each hand on what's held (the
## collision shapes, so a hand closes on a jack's shaft, not its bounding box). Kept
## in the item's own space, so the hands stay on it between steps.
func _find_grips() -> void:
	_grip_l = {}
	_grip_r = {}
	var held := _shown_prop()
	if held == null or crew.mission == null:
		return
	var head_basis := crew.head.global_basis
	if both_hands(held):
		# High on the sides, a little towards you: lower down the hands would be
		# below your view, and right on the near corners they fill the screen.
		var height := head_basis.y * held.half_width_along(head_basis.y) * 0.6
		var toward := head_basis.z * held.half_width_along(head_basis.z) * 0.25
		var half := held.half_width_along(head_basis.x) + REACH_IN
		var mid := held.global_position + height + toward
		_grip_l = _surface(held, mid - head_basis.x * half, mid, -head_basis.z)
		_grip_r = _surface(held, mid + head_basis.x * half, mid, -head_basis.z)
	else:
		# Underneath it, so it rests on your palm, fingers forward.
		var below := held.half_width_along(Vector3.UP) + REACH_IN
		_grip_r = _surface(held, held.global_position + Vector3.DOWN * below, held.global_position, -head_basis.z)


## The first point of `p` on the way `from` -> `to`, in `p`'s space, and how far
## fingers pointing along `fingers` from there close to follow it. Something else in
## the way, or nothing there: its bounding box stands in.
func _surface(p: Prop, from: Vector3, to: Vector3, fingers: Vector3) -> Dictionary:
	var hit := _ray(p, from, to)
	var world_at := from + (to - from).normalized() * REACH_IN
	var world_normal := (from - to).normalized()
	if not hit.is_empty() and hit.collider == p:
		world_at = hit.position
		world_normal = hit.normal
	return {
		"at": p.to_local(world_at),
		"normal": p.global_basis.orthonormalized().inverse() * world_normal,
		"curl": _curl_around(p, world_at, world_normal, fingers),
	}


func _ray(p: Prop, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, p.collision_layer)
	query.exclude = [crew.get_rid()]
	return crew.get_world_3d().direct_space_state.intersect_ray(query)


## How far fingers close on `p`: feel for it where the fingertips would be. On a flat
## face they lie nearly straight; on something curving away they follow it; past
## an edge there's nothing there, so they hook over it.
func _curl_around(p: Prop, at: Vector3, normal: Vector3, fingers: Vector3) -> float:
	var along := fingers.slide(normal)
	if along.length() < 0.01:
		return RELAXED_CURL
	var tip := at + along.normalized() * PALM_TO_FINGERTIP
	var hit := _ray(p, tip + normal * 0.03, tip - normal * 0.12)
	if hit.is_empty() or hit.collider != p:
		return HOOK_CURL
	var drop: float = (at - hit.position).dot(normal)
	return clampf(atan2(drop, PALM_TO_FINGERTIP) / HALF_PI_CURL, FLAT_CURL, HOOK_CURL)


## Your own view of an arm: from its shoulder to `at`, as far as the arm reaches.
## With a `hand` turn, `at` is the wrist and the hand lies as told. Without, the hand
## just carries on along the arm, and `at` is its palm (around a tool).
## `at` and `hand` are where they're drawn this frame: the arm rides the camera.
func _pose_arm(arm: Node3D, at: Vector3, hand: Variant, left: bool) -> void:
	var to := (arm.get_parent() as Node3D).to_local(at) - arm.position
	var length := minf(to.length(), arm_reach)
	if length < 0.01:
		return
	arm.basis = Basis.looking_at(to)
	var wrist := length if hand != null else length - PALM
	var hand_node := arm.get_node("Hand") as Node3D
	hand_node.position = Vector3(0, 0, -wrist)
	if hand != null:
		var turned: Basis = hand
		# A left hand is the right one mirrored (see crew_hand.tscn).
		hand_node.global_basis = Basis(-turned.x, turned.y, turned.z) if left else turned
	else:
		hand_node.basis = _hand_rest_l if left else _hand_rest_r
	(arm.get_node("Forearm") as Node3D).position.z = -(wrist - FOREARM * 0.5)
	var upper := maxf(wrist - FOREARM, 0.01)
	var sleeve := arm.get_node("Sleeve") as Node3D
	sleeve.position.z = -upper * 0.5
	sleeve.scale.z = upper


## The prop's inertia tensor in world space (kg·m²).
func _world_inertia(p: RigidBody3D) -> Basis:
	var inv := PhysicsServer3D.body_get_direct_state(p.get_rid()).inverse_inertia_tensor
	return inv.inverse() if inv.determinant() > 0.000001 else Basis.IDENTITY * p.mass * 0.1


func _drop(msg: String) -> void:
	_hold_prop(null)
	crew.mission.incident_log.release_grab(crew.get_multiplayer_authority(), msg)
