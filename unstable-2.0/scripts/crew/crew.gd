class_name Crew
extends Node3D
## One crew member: an active ragdoll. Ten rigid bodies on joints, with "muscles" (springs)
## that hold them in a pose. The host simulates every crew member from the input their
## player sends; clients only draw the poses that come back.
##
## - Legs are a spring from the torso to whatever is under it. It pushes back on what you
##   stand on, so decks and rafts feel your weight.
## - Hands pull with real force, and what they pull pulls back. Grab a wall and you pull
##   yourself; grab something heavy and it holds you.
## - A hard knock switches the muscles off for a moment: that's the ragdoll. They come back
##   gradually, which is getting up.

enum {LEFT, RIGHT}
const PARTS := ["Torso", "Head", "ArmL", "ForeL", "ArmR", "ForeR", "ThighL", "ShinL", "ThighR", "ShinR"]
const COLORS := [Color("ff8a2a"), Color("35c4b5"), Color("f2d13c"), Color("e8588c")]
## Input bits.
const JUMP := 1
const SPRINT := 2
const GRAB_L := 4
const GRAB_R := 8
const USE := 16
const BACK := 32
const SHOVE := 64
const LIMP := 128

@export_group("Legs")
@export var stand_height := 0.95
@export var walk_speed := 3.7
@export var run_speed := 6.0
@export var jump_speed := 4.9
## Hardest the feet can push along the ground (m/s² on your own weight). What you haul has to fit in this.
@export var traction := 15.0
@export_group("Hands")
@export var reach := 2.4
## Pull of one hand (N): about 48 kg off the ground. Two hands, twice that; friends add up.
@export var hand_force := 480.0
@export var throw_speed := 8.0
@export var shove_impulse := 210.0
@export_group("Getting knocked about")
## A sudden change of speed (m/s) above this makes you go limp; above `hurt_at` it hurts.
@export var stumble_at := 3.4
@export var hurt_at := 5.5
@export var hurt_per_speed := 8.0
@export var heal_rate := 3.0
## Seconds under water before it starts to hurt.
@export var breath := 10.0

var mission: Mission
var peer_id := 1
var number := 0
var parts: Array[RigidBody3D] = []

# Input (from the owner, or a test's `bot`).
var in_move := Vector2.ZERO
var in_yaw := 0.0
var in_pitch := 0.0
var in_buttons := 0
var _prev_buttons := 0

# Replicated state.
var health := 100.0
var down := false
var limp := false
var grounded := false
## What each hand holds: null or a body. `grip_point` is where, in the world.
var grip_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var gripping: Array[bool] = [false, false]
## Mission.synced index of the prop in each hand, or -1.
var held_index: Array[int] = [-1, -1]

# Host only.
var _grips: Array = [null, null]
var _regrab: Array[float] = [0.0, 0.0]
var muscle := 1.0
var stun := 0.0
var up := Vector3.UP
var _jump_wait := 0.0
var _prev_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _no_hurt := 1.0
var _since_hurt := 0.0
var _under := 0.0
var _phase := 0.0
var _down_time := 0.0
var _revive := 0.0
var _ghosts: Array[Prop] = []
var _mass := 0.0
var _gait := 0.0

# Client only: where each part is headed.
var _net_pos: Array[Vector3] = []
var _net_rot: Array[Quaternion] = []

# The owner's view.
var look_yaw := 0.0
var look_pitch := 0.0
var third_person := false
var _cam_up := Vector3.UP
var _cam_pos := Vector3.INF

@onready var torso: RigidBody3D = $Torso
@onready var head: RigidBody3D = $Head
@onready var camera: Camera3D = $Camera
@onready var voice: CrewVoice = $Voice
@onready var looks: CrewLooks = $Looks


func _enter_tree() -> void:
	peer_id = name.to_int()
	mission = Mission.of(self)
	$Voice.set_multiplayer_authority(peer_id)


func _ready() -> void:
	for n in PARTS:
		parts.append(get_node(n) as RigidBody3D)
	for p in parts:
		_mass += p.mass
		_net_pos.append(p.global_position)
		_net_rot.append(p.quaternion)
		for q in parts:
			if q != p:
				p.add_collision_exception_with(q)
	if not multiplayer.is_server():
		$Joints.queue_free()
		for p in parts:
			p.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			p.freeze = true
			p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	number = mission.crew_root.get_children().find(self) % COLORS.size()
	camera.current = is_local()
	looks.setup(self)
	look_yaw = in_yaw


func is_local() -> bool:
	return peer_id == multiplayer.get_unique_id()


## Straight ahead along the ground, and where they're looking.
func look_basis(yaw: float, pitch: float, u: Vector3) -> Basis:
	var stand := Basis(Quaternion(Vector3.UP, u)) if u.dot(Vector3.UP) < 0.99999 else Basis()
	return stand * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)


func eye(u: Vector3, yaw: float) -> Vector3:
	return torso.global_position + u * 0.55 - look_basis(yaw, 0.0, u).z * 0.14


func pressed(bit: int) -> bool:
	return in_buttons & bit != 0


func just(bit: int) -> bool:
	return in_buttons & bit != 0 and _prev_buttons & bit == 0


# --- The owner: input and view ----------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not is_local():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := 0.0024 * GameSettings.current.mouse_sensitivity
		look_yaw = wrapf(look_yaw - event.relative.x * s, -PI, PI)
		look_pitch = clampf(look_pitch - event.relative.y * s * (-1.0 if GameSettings.current.invert_y else 1.0), -1.45, 1.45)
	elif event.is_action_pressed("camera"):
		third_person = not third_person


func _read_input() -> void:
	in_yaw = look_yaw
	in_pitch = look_pitch
	in_move = Vector2.ZERO
	in_buttons = 0
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	in_move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	for pair in [["jump", JUMP], ["sprint", SPRINT], ["grab_left", GRAB_L], ["grab_right", GRAB_R],
			["use", USE], ["use_back", BACK], ["shove", SHOVE], ["limp", LIMP]]:
		if Input.is_action_pressed(pair[0]):
			in_buttons |= pair[1]


## A test drives this crew member: its input isn't read from the keyboard.
var bot := false


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _send_input(move: Vector2, yaw: float, pitch: float, buttons: int) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == peer_id:
		in_move = move.limit_length(1.0)
		in_yaw = yaw
		in_pitch = clampf(pitch, -1.45, 1.45)
		in_buttons = buttons


func _physics_process(delta: float) -> void:
	if is_local() and not bot:
		_read_input()
	if is_local() and not multiplayer.is_server():
		_send_input.rpc_id(1, in_move, in_yaw, in_pitch, in_buttons)
	if multiplayer.is_server():
		_simulate(delta)
		_prev_buttons = in_buttons


# --- Host: the body ---------------------------------------------------------------------

func _simulate(delta: float) -> void:
	up = up.lerp(mission.up_at(torso.global_position), 1.0 - exp(-4.0 * delta)).normalized()
	_feel_knocks(delta)
	_look_after_health(delta)
	stun = maxf(stun - delta, 0.0)
	limp = down or stun > 0.0 or pressed(LIMP)
	muscle = move_toward(muscle, 0.0 if limp else 1.0, delta * (10.0 if limp else 1.7))
	var loose := muscle < 0.4
	for i in range(2, parts.size()):
		parts[i].collision_mask = Phys.SOLID if loose else 0
	var wet := _float()
	_stand(delta, wet)
	_pose(delta, wet)
	_hands(delta)
	if just(SHOVE) and not limp:
		_shove()
	_work(delta)
	if torso.global_position.y < -20.0:
		mission.incident("%s fell out of the world" % title())
		place(mission.spawn_point(number))


func title() -> String:
	return "Crew %d" % (number + 1)


## Put them somewhere, standing (spawning, or fished out).
func place(at: Vector3) -> void:
	release(LEFT)
	release(RIGHT)
	var by := at + Vector3.UP * stand_height - torso.global_position
	for p in parts:
		p.global_position += by
		p.linear_velocity = Vector3.ZERO
		p.angular_velocity = Vector3.ZERO
		p.reset_physics_interpolation()
	_no_hurt = 1.0


## A sudden change of speed is a knock, whatever caused it: a wall, a motor, the floor.
func _feel_knocks(delta: float) -> void:
	_no_hurt = maxf(_no_hurt - delta, 0.0)
	var worst := 0.0
	for i in 2:
		var v := parts[i].linear_velocity
		worst = maxf(worst, (v - _prev_vel[i]).length() * (1.0 if i == 0 else 0.6))
		_prev_vel[i] = v
	if _no_hurt > 0.0 or worst < stumble_at:
		return
	knock(minf(0.5 + (worst - stumble_at) * 0.35, 3.5))
	if worst > hurt_at:
		hurt((worst - hurt_at) * hurt_per_speed)


func knock(seconds: float) -> void:
	stun = maxf(stun, seconds)


func hurt(amount: float) -> void:
	if down or _no_hurt > 0.9:
		return
	health = maxf(health - amount, 0.0)
	_since_hurt = 0.0
	if amount >= 3.0:
		mission.sound("hurt", torso.global_position)
	if health <= 0.0:
		down = true
		_down_time = 0.0
		mission.incident("%s was knocked out" % title())


func _look_after_health(delta: float) -> void:
	_since_hurt += delta
	if down:
		_down_time += delta
		# Alone, nobody's coming: you come round by yourself. Lost in the water, back at the truck.
		if mission.members().size() == 1 and _down_time > 6.0:
			if mission.depth_at(head.global_position) > 0.0:
				place(mission.spawn_point(number))
			get_up()
		return
	if _since_hurt > 6.0:
		health = minf(health + heal_rate * delta, 100.0)
	if mission.depth_at(head.global_position) > 0.0:
		_under += delta
		if _under > breath:
			hurt(7.0 * delta)
	else:
		_under = maxf(_under - delta * 4.0, 0.0)


func get_up() -> void:
	down = false
	health = 50.0
	stun = 0.4
	_under = 0.0


## Water holds up every part of you. Returns how deep in it your torso is, 0..1.
func _float() -> float:
	var surface := mission.water_at(torso.global_position)
	if surface == -INF:
		return 0.0
	for p in parts:
		var sub := clampf((surface - p.global_position.y + 0.2) / 0.4, 0.0, 1.0)
		if sub > 0.0:
			p.apply_central_force(Vector3.UP * p.mass * 9.8 * 1.12 * sub - p.linear_velocity * p.mass * 1.6 * sub)
	return clampf((surface - torso.global_position.y + 0.3) / 0.6, 0.0, 1.0)


## The legs: a spring under the torso, and feet that push along the ground.
func _stand(delta: float, wet: float) -> void:
	_jump_wait = maxf(_jump_wait - delta, 0.0)
	grounded = false
	var floor_vel := Vector3.ZERO
	var under: Node3D = null
	var contact := Vector3.ZERO
	if muscle > 0.05 and _jump_wait <= 0.0:
		var cast := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.16
		cast.shape = ball
		cast.transform.origin = torso.global_position
		cast.motion = -up * (stand_height + 0.25)
		cast.collision_mask = Phys.SOLID
		cast.exclude = _own_rids(true)
		var space := get_world_3d().direct_space_state
		var frac := space.cast_motion(cast)
		if frac[1] < 1.0:
			cast.transform.origin += cast.motion * frac[1]
			var hit := space.get_rest_info(cast)
			var gap := (stand_height + 0.25) * frac[1] + ball.radius
			if gap < stand_height + 0.2:
				grounded = true
				if not hit.is_empty():
					under = instance_from_id(hit.collider_id) as Node3D
					contact = hit.point
					floor_vel = Phys.velocity_at(under, contact) if under else Vector3.ZERO
				var rel := (torso.linear_velocity - floor_vel).dot(up)
				var lift := clampf(9.8 + 130.0 * (stand_height - gap) - 16.0 * rel, 0.0, 34.0) * _mass * muscle
				torso.apply_central_force(up * lift)
				if under:
					Phys.push(under, -up * minf(lift, 1500.0), contact)
	if limp:
		return
	var face := look_basis(in_yaw, 0.0, up)
	var speed := run_speed if pressed(SPRINT) and in_move.y < 0.0 else walk_speed
	speed *= lerpf(1.0, 0.55, wet)
	var wish := (face.x * in_move.x + face.z * in_move.y) * speed
	var v := torso.linear_velocity - floor_vel
	if grounded:
		var flat := v - up * v.dot(up)
		var acc := ((wish - flat) * 11.0).limit_length(traction) * muscle
		torso.apply_central_force(acc * _mass)
		if under and under is RigidBody3D:
			Phys.push(under, -(acc * _mass).limit_length(700.0), contact)
		if just(JUMP):
			for p in parts:
				p.apply_central_impulse(up * p.mass * jump_speed)
			_jump_wait = 0.3
			_no_hurt = maxf(_no_hurt, 0.05)
	elif wet > 0.4:
		var swim := look_basis(in_yaw, in_pitch, up)
		var go := (swim.x * in_move.x + swim.z * in_move.y) * 2.6
		if pressed(JUMP):
			go.y = 2.2
		torso.apply_central_force(((go - v) * 4.0).limit_length(9.0) * _mass)
	else:
		torso.apply_central_force((wish - (v - up * v.dot(up))).limit_length(1.0) * 2.5 * _mass)


## The muscles: every part is turned toward the pose, and carried so arms don't just hang.
func _pose(delta: float, wet: float) -> void:
	if muscle < 0.05:
		return
	var v := torso.linear_velocity
	var flat := v - up * v.dot(up)
	var face := look_basis(in_yaw, 0.0, up)
	_gait = lerpf(_gait, clampf(flat.length() / run_speed, 0.0, 1.2), 1.0 - exp(-8.0 * delta))
	_phase += flat.length() * delta * 2.5
	var lean := (up + (flat * 0.045).limit_length(0.3)).normalized()
	var upright := look_basis(in_yaw, 0.0, lean)
	var twist := 0.22 * sin(_phase) * _gait
	_turn(torso, upright * Basis(Vector3.UP, twist), null, 14.0, 1.0)
	_turn(head, look_basis(in_yaw, in_pitch * 0.8, up), torso, 18.0, 1.0)
	for i in range(1, parts.size()):
		var f := up * parts[i].mass * 9.8 * muscle * (1.0 - wet)
		parts[i].apply_central_force(f)
		torso.apply_central_force(-f)
	var flail := not grounded and wet < 0.4 and v.dot(up) < -4.0
	for side in 2:
		var s := -1.0 if side == LEFT else 1.0
		var ph := _phase + (0.0 if side == LEFT else PI)
		var hip := sin(ph) * 0.95 * _gait
		var knee := maxf(0.0, cos(ph)) * 1.5 * _gait + 0.06
		if not grounded:
			hip = 0.5 + 0.35 * sin(Time.get_ticks_msec() * 0.012 + side * PI)
			knee = 0.9
		var thigh := face * Basis.from_euler(Vector3(hip, 0, s * 0.07))
		_turn(parts[6 + side * 2], thigh, torso, 22.0, 1.0)
		_turn(parts[7 + side * 2], thigh * Basis(Vector3.RIGHT, -knee), parts[6 + side * 2], 24.0, 1.0)
		var arm := parts[2 + side * 2]
		var fore := parts[3 + side * 2]
		var reaching := gripping[side] or pressed(GRAB_L if side == LEFT else GRAB_R)
		if reaching:
			var to := grip_point[side] if gripping[side] else eye(up, in_yaw) - look_basis(in_yaw, in_pitch, up).z * 1.2 + face.x * s * 0.25
			var shoulder := torso.to_global(Vector3(s * 0.27, 0.2, 0))
			var along := _limb_basis((to - shoulder).normalized(), face)
			_turn(arm, along, torso, 20.0, 1.0)
			_turn(fore, along, arm, 22.0, 1.0)
		else:
			var swing := -sin(ph) * 0.9 * _gait
			var bend := 0.35 + 0.9 * _gait
			var splay := s * (0.16 + 0.35 * maxf(_gait - 0.7, 0.0))
			if flail:
				swing = Time.get_ticks_msec() * 0.016 * s
				splay = s * 1.2
				bend = 0.2
			var ua := upright * Basis.from_euler(Vector3(swing, 0, splay))
			_turn(arm, ua, torso, 16.0, 1.0)
			_turn(fore, ua * Basis(Vector3.RIGHT, bend), arm, 16.0, 1.0)


## A basis whose -Y runs along `dir`: how limbs are built.
func _limb_basis(dir: Vector3, face: Basis) -> Basis:
	var y := -dir
	var x := y.cross(face.z + face.y * 0.01)
	x = face.x if x.length() < 0.05 else x.normalized()
	return Basis(x, y, x.cross(y))


## Turn a part toward `target`, at `w` rad/s stiffness, off its parent. Every part has the
## same inertia about every axis (set in the scene), so no limb spins up about its thin axis.
func _turn(p: RigidBody3D, target: Basis, parent: RigidBody3D, w: float, share: float) -> void:
	var rel := p.angular_velocity - (parent.angular_velocity * 0.5 if parent else Vector3.ZERO)
	var acc := Phys.turn_between(p.global_basis, target) * w * w - rel * 1.8 * w
	var torque := (acc * p.inertia.x * muscle * share).limit_length(420.0)
	p.apply_torque(torque)
	if parent:
		parent.apply_torque(-torque * 0.3)


func _own_rids(with_held: bool) -> Array[RID]:
	var out: Array[RID] = []
	for p in parts:
		out.append(p.get_rid())
	if with_held:
		for g in _grips:
			if g and is_instance_valid(g.body) and g.body is Prop and g.body.mass < 60.0:
				out.append(g.body.get_rid())
	return out


# --- Host: the hands --------------------------------------------------------------------

func held(side: int) -> Prop:
	if multiplayer.is_server():
		var g: Variant = _grips[side]
		return g.body as Prop if g and is_instance_valid(g.body) else null
	return mission.synced[held_index[side]] if held_index[side] >= 0 else null


## What you're looking at within reach, forgiving: a ray first, then a fat one.
func aim() -> Dictionary:
	var u := up if multiplayer.is_server() else _cam_up
	var yaw := in_yaw
	var from := eye(u, yaw)
	var dir := -look_basis(yaw, in_pitch, u).z
	var space := get_world_3d().direct_space_state
	var mask := Phys.SOLID | Phys.MACHINES | Phys.LIMBS
	var skip := _own_rids(false)
	for s in 2:
		var h := held(s)
		if h:
			skip.append(h.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(from, from + dir * reach, mask, skip)
	var hit := space.intersect_ray(ray)
	if not hit.is_empty() and not hit.collider is StaticBody3D:
		return hit
	var cast := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.2
	cast.shape = ball
	cast.transform.origin = from + dir * 0.2
	cast.motion = dir * (reach - 0.2)
	cast.collision_mask = Phys.PROPS | Phys.MACHINES | Phys.CREW | Phys.LIMBS
	cast.exclude = skip
	var frac := space.cast_motion(cast)
	if frac[1] < 1.0 and (hit.is_empty() or frac[1] * reach < from.distance_to(hit.position) + 0.3):
		cast.transform.origin += cast.motion * frac[1]
		var fat := space.get_rest_info(cast)
		if not fat.is_empty():
			return {"collider": instance_from_id(fat.collider_id), "position": fat.point, "normal": fat.normal}
	return hit


func _hands(delta: float) -> void:
	for side in 2:
		_regrab[side] = maxf(_regrab[side] - delta, 0.0)
		var want := pressed(GRAB_L if side == LEFT else GRAB_R) and not limp
		if _grips[side] and (not want or not is_instance_valid(_grips[side].body)):
			release(side)
		elif want and _grips[side] == null and _regrab[side] <= 0.0:
			_take(side)
		if _grips[side]:
			_pull(side, delta)
	for p in _ghosts.duplicate():
		if not is_instance_valid(p):
			_ghosts.erase(p)
		elif p != held(LEFT) and p != held(RIGHT) and p.global_position.distance_to(torso.global_position) > p.radius + 0.55:
			_collide_with(p, true)


func _take(side: int) -> void:
	# The second hand joins the first on something already held.
	var hit := aim()
	var other := held(1 - side)
	if other and (hit.is_empty() or hit.collider is StaticBody3D):
		var across := look_basis(in_yaw, 0.0, up).x * (-0.5 if side == LEFT else 0.5) * minf(other.radius, 0.5)
		hit = {"collider": other, "position": other.global_position + across}
	if hit.is_empty() or hit.collider == null:
		return
	var body := hit.collider as Node3D
	var view := look_basis(in_yaw, in_pitch, up)
	# On anything big, each hand takes hold a little to its own side: a wide grip steers.
	if (body is Prop and body.radius >= 0.5) or body is Gate:
		var from := eye(up, in_yaw)
		var spot: Vector3 = hit.position + view.x * (-0.24 if side == LEFT else 0.24)
		var ray := PhysicsRayQueryParameters3D.create(from, from + (spot - from) * 1.15, Phys.SOLID | Phys.MACHINES, _own_rids(false))
		var wide := get_world_3d().direct_space_state.intersect_ray(ray)
		if not wide.is_empty() and wide.collider == body:
			hit.position = wide.position
	_grips[side] = {
		"body": body, "local": body.global_transform.affine_inverse() * (hit.position as Vector3),
		"offset": view.inverse() * ((hit.position as Vector3) - eye(up, in_yaw)),
		"turn": look_basis(in_yaw, 0.0, up).inverse() * body.global_basis.orthonormalized(), "strain": 0.0,
	}
	if body is Prop:
		body.holders += 1
		body.on_grabbed(self)
		if body.mass < 60.0:
			_collide_with(body, false)


## Carried things pass through the carrier (only them), or they'd shove their own hands away.
func _collide_with(p: Prop, on: bool) -> void:
	for q in parts:
		if on:
			p.remove_collision_exception_with(q)
		else:
			p.add_collision_exception_with(q)
	if on:
		_ghosts.erase(p)
	elif not _ghosts.has(p):
		_ghosts.append(p)


func release(side: int) -> void:
	var g: Variant = _grips[side]
	if g and is_instance_valid(g.body) and g.body is Prop:
		g.body.holders = maxi(g.body.holders - 1, 0)
		g.body.on_released(self)
	_grips[side] = null
	gripping[side] = false
	held_index[side] = -1
	_regrab[side] = 0.15


## One hand's pull: a spring from the thing to where the hand wants it. The same force
## pulls the crew member the other way.
func _pull(side: int, delta: float) -> void:
	var g: Dictionary = _grips[side]
	var body: Node3D = g.body
	var p := body.global_transform * (g.local as Vector3)
	var view := look_basis(in_yaw, in_pitch, up)
	var s := -1.0 if side == LEFT else 1.0
	var prop := body as Prop
	var light := prop != null and prop.mass < 60.0 and not prop.mounted
	if light:
		var comfy := Vector3(s * 0.2, -0.32, -(0.62 + minf(prop.radius, 0.7) * 0.6))
		g.offset = (g.offset as Vector3).lerp(comfy, 1.0 - exp(-5.0 * delta))
	else:
		g.offset = (g.offset as Vector3).limit_length(1.7)
	var err := eye(up, in_yaw) + view * (g.offset as Vector3) - p
	grip_point[side] = p
	gripping[side] = true
	held_index[side] = mission.synced.find(prop) if prop else -1
	if err.length() > 1.5:
		g.strain += delta
		if g.strain > 0.35 or err.length() > 2.4:
			release(side)
			return
	else:
		g.strain = 0.0
	var n := err.normalized() if err.length() > 0.001 else up
	var share := maxi(prop.holders, 1) if prop else 1
	var inv := Phys.inv_mass_at(body, p, n) * share + 1.0 / _mass
	var rel := Phys.velocity_at(body, p) - torso.linear_velocity
	var limb := body as RigidBody3D
	var other: Crew = body.get_parent() as Crew if limb and not prop else null
	var force: Vector3
	if other:
		# A teammate: haul the whole person, not just a 2 kg forearm.
		force = Phys.spring(err, other.torso.linear_velocity - torso.linear_velocity, 1.0 / 30.0, 11.0, hand_force)
		other.torso.apply_central_force(force * 0.85)
		limb.apply_central_force(force * 0.15)
	else:
		force = Phys.spring(err, rel, inv, 13.0, hand_force)
		if light:  # each hand takes its share of the weight, so things don't hang low
			force = (force + up * prop.mass * 9.8 / share).limit_length(hand_force)
		# You lean into a cart from low down; pushed at the bar, every bump would flip it.
		Phys.push(body, force, p - body.global_basis.y * 0.55 if body is Cart else p)
		if light:
			var target := look_basis(in_yaw, 0.0, up) * (g.turn as Basis)
			var spin := Phys.turn_between(prop.global_basis.orthonormalized(), target) * 90.0 - prop.angular_velocity * 16.0
			var inertia := prop.get_inverse_inertia_tensor().inverse()
			prop.apply_torque((inertia * spin / share).limit_length(35.0))
		elif prop:
			# Something big follows your heading: that's how you steer a cart.
			var turn := Phys.turn_between(prop.global_basis.orthonormalized(), look_basis(in_yaw, 0.0, up) * (g.turn as Basis)).dot(up)
			var about := 1.0 / maxf((prop.get_inverse_inertia_tensor() * up).dot(up), 0.001)
			var steer := (turn * 45.0 - prop.angular_velocity.dot(up) * 12.0) * about / share
			prop.apply_torque(up * clampf(steer, -190.0, 190.0))
	torso.apply_central_force(-force * muscle)


## Throw what you hold, or shove whoever's in front.
func _shove() -> void:
	var dir := -look_basis(in_yaw, in_pitch, up).z
	var thrown := false
	for side in 2:
		var p := held(side)
		if p and p.mass < 60.0 and not p.mounted:
			if not thrown:
				p.apply_central_impulse(dir * minf(p.mass * throw_speed, 170.0) + torso.linear_velocity * 0.0)
			thrown = true
		release(side)
		_regrab[side] = 0.6
	if thrown:
		return
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.5
	q.shape = ball
	q.transform.origin = eye(up, in_yaw) + dir * 0.9 - up * 0.3
	q.collision_mask = Phys.CREW | Phys.PROPS
	q.exclude = _own_rids(false)
	var done := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var b := hit.collider as RigidBody3D
		if b == null:
			continue
		var mate := b.get_parent() as Crew
		if mate:
			if not done.has(mate):
				done[mate] = true
				mate.knock(1.0)
				mate.torso.apply_central_impulse((dir + up * 0.35) * shove_impulse)
		elif not b.freeze:
			b.apply_central_impulse(dir * minf(shove_impulse, b.mass * 5.0))
	if not done.is_empty():
		mission.sound("shove", q.transform.origin)


# --- Using things -----------------------------------------------------------------------

## What [E]/[R] works on: the thing in your hands if it's a tool, else what you look at.
## Returns [node, the aim hit].
func use_target() -> Array:
	var hit := aim()
	for side in 2:
		var p := held(side)
		if p and p.has_method("work"):
			return [p, hit]
	if not hit.is_empty() and hit.collider:
		var n := hit.collider as Node
		if n.has_method("work"):
			return [n, hit]
		var mate := n.get_parent() as Crew
		if mate and mate.down:
			return [mate, hit]
	return [null, hit]


func _work(delta: float) -> void:
	if limp or not (pressed(USE) or pressed(BACK)):
		return
	var t := use_target()
	if t[0]:
		var dir := 1 if pressed(USE) else -1
		t[0].work(self, dir, just(USE) or just(BACK), delta, t[1])


## A teammate holds [E] on you while you're out.
func work(_by: Crew, dir: int, _just: bool, delta: float, _hit: Dictionary) -> void:
	if down and dir > 0:
		_revive += delta
		if _revive > 1.5:
			_revive = 0.0
			get_up()


func work_prompt(_by: Crew, _hit: Dictionary) -> String:
	return "Hold [E]  slap them awake" if down else ""


func prompt() -> String:
	if down:
		return "Knocked out"
	var t := use_target()
	var text := ""
	if t[0]:
		text = t[0].work_prompt(self, t[1])
	if text == "" and not (gripping[0] or gripping[1]) and not t[1].is_empty():
		var b := t[1].collider as Node
		if b is Prop:
			text = b.look_prompt()
	return text


# --- Every frame: the view and the looks --------------------------------------------------

func _process(delta: float) -> void:
	if not multiplayer.is_server():
		var t := 1.0 - exp(-22.0 * delta)
		for i in parts.size():
			var p := parts[i]
			if p.global_position.distance_to(_net_pos[i]) > 4.0:
				p.global_position = _net_pos[i]
			p.global_position = p.global_position.lerp(_net_pos[i], t)
			p.quaternion = p.quaternion.slerp(_net_rot[i], t).normalized()
	looks.draw(delta)
	if is_local():
		_place_camera(delta)


func _place_camera(delta: float) -> void:
	var at := torso.get_global_transform_interpolated().origin
	_cam_up = _cam_up.lerp(mission.up_at(at), 1.0 - exp(-3.0 * delta)).normalized()
	var view := look_basis(look_yaw, look_pitch, _cam_up)
	var third := third_person or limp
	var want: Vector3
	if third:
		var pivot := at + _cam_up * 0.6
		var back := view.z * 2.9 + view.x * (0.45 if not limp else 0.0) + _cam_up * 0.25
		var ray := PhysicsRayQueryParameters3D.create(pivot, pivot + back, Phys.WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		want = pivot + back if hit.is_empty() else pivot + back * maxf((hit.position as Vector3).distance_to(pivot) / back.length() - 0.08, 0.1)
	else:
		want = at + _cam_up * 0.55 - look_basis(look_yaw, 0.0, _cam_up).z * 0.14
	if _cam_pos == Vector3.INF or _cam_pos.distance_to(want) > 5.0:
		_cam_pos = want
	# Your eyes ride your body closely; a tumble is watched from outside, smoothly.
	_cam_pos = _cam_pos.lerp(want, 1.0 - exp(-(14.0 if third else 45.0) * delta))
	var shake := mission.shake * 0.02
	camera.global_transform = Transform3D(view * Basis.from_euler(Vector3(randf_range(-shake, shake), randf_range(-shake, shake), 0)), _cam_pos)
	camera.fov = GameSettings.current.fov
	looks.show_head(third)


# --- Replication ------------------------------------------------------------------------

func pack(b: StreamPeerBuffer) -> void:
	b.put_32(peer_id)
	b.put_u8(int(grounded) | int(limp) << 1 | int(down) << 2 | int(gripping[0]) << 3 | int(gripping[1]) << 4)
	b.put_u8(int(health))
	b.put_u8(in_buttons & 255)
	b.put_half(in_yaw)
	b.put_half(in_pitch)
	for s in 2:
		b.put_u8(held_index[s] + 1)
		Mission.put_pos(b, grip_point[s])
	for p in parts:
		Mission.put_pos(b, p.global_position)
		Mission.put_rot(b, p.quaternion)


## Read one crew member's state; `c` is null if we don't have them yet.
static func unpack(b: StreamPeerBuffer, c: Crew) -> void:
	var flags := b.get_u8()
	var hp := b.get_u8()
	var buttons := b.get_u8()
	var yaw := b.get_half()
	var pitch := b.get_half()
	if c:
		c.grounded = flags & 1
		c.limp = flags & 2
		c.down = flags & 4
		c.gripping = [bool(flags & 8), bool(flags & 16)]
		c.health = hp
		if not c.is_local():
			c.in_buttons = buttons
			c.in_yaw = yaw
			c.in_pitch = pitch
	for s in 2:
		var i := b.get_u8() - 1
		var at := Mission.get_pos(b)
		if c:
			c.held_index[s] = i
			c.grip_point[s] = at
	for i in PARTS.size():
		var at := Mission.get_pos(b)
		var rot := Mission.get_rot(b)
		if c:
			c._net_pos[i] = at
			c._net_rot[i] = rot
