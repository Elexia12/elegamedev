class_name CrewMember
extends CharacterBody3D
## First-person crew member. The child nodes do most of the work:
##   Head/Camera3D/InteractRay  finds InteractPoints (cable ends, valves, lever)
##   Head/Camera3D/GrabRay      finds the surface you're looking at: props to
##                              grab, anything to hook a winch cable to
##   Tools/Winch, Pressure, Wrench  the CrewTools (child order = hotkeys). The
##                              level's Crew roster `loadout` picks which ones
##                              this mission hands out.
##   Hands                      grab, carry, drag, throw, turn things upright
##   Vitals                     stamina and passing out
##   Sync                       replicates transform, aim, tool and knocked
## This script does movement, mouse look, aiming and input routing. [E] on a
## facility thing (a hoist pendant, a hook, an ignition) asks that thing to
## handle it (its use()), and its prompt_for() says what [E] will do. While
## you hold a machine's controls (group "machines"), your movement keys drive
## the machine instead of your legs. You also take hits: knock() shoves and
## stuns you (falling rubble, a snapped cable, a swinging motor), and tremors
## and water jets push you around. A hard enough hit makes you let go of
## everything (lose_grip_momentum).
##
## The owning peer moves this body (client-authoritative movement). Anything
## that changes the facility goes to the host through Mission.send().

const AIM_REACH := 6.0
## How close you must be to revive a teammate (m).
const REVIVE_REACH := 3.0

@export var walk_speed := 4.5
@export var sprint_speed := 7.0
@export var jump_velocity := 4.6
@export var mouse_sensitivity := 0.0025
## Speed multiplier when wading (water above the knees).
@export var water_slow := 0.55
## Camera shake (radians) at full tremor strength.
@export var max_shake := 0.05
## A hit carrying this much momentum (kg·m/s, mass × speed) knocks everything
## out of your hands: what you carry, the wrench off its bolt, the hoist
## controls, the trolley handle. 60 kg of rubble falling from 1.3 m or more does it; a crate a
## teammate throws at you (~200) only shoves you.
@export var lose_grip_momentum := 300.0
## Body mass (kg): how far a pull moves you.
@export var body_mass := 80.0
## Most force (N) your feet can brace against while you hold the trolley. A
## trolley pulling harder (a heavy load rolling away, going over a ledge) drags
## you after it. In the air you can't brace at all.
@export var foot_grip := 600.0

## Index of the selected tool (replicated).
var tool := 0
var display_name := ""
var mission: Mission
## Owner: what the crosshair is on (an InteractPoint, a Prop, or null).
var aim_target: Node = null
var aim_point := Vector3.ZERO

## Tests (and later, bot crew) can drive this crew member: a Vector2 of
## movement input (like the move keys). null = read the keyboard.
var bot_input = null
## Tests can make this crew member sprint.
var bot_sprint := false
## Owner: a passed-out teammate the crosshair is on.
var revive_target: CrewMember = null
## Owner: this step's sprinting and swimming (they cost stamina).
var _sprinting := false
var _swimming := false
var _held_button := ""
## Owner: the last drive input sent to the machine we operate.
var _drive_sent := Vector3.ZERO
var _stun := 0.0
var _hit_shake := 0.0
## Owner: how fast the trolley is dragging you (on top of your own walking).
var _dragged := Vector3.ZERO
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _tool_mat := StandardMaterial3D.new()
var tools: Array[CrewTool] = []

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var grab_ray: RayCast3D = $Head/Camera3D/GrabRay
@onready var tool_model: MeshInstance3D = $Head/ToolModel
@onready var body_mesh: MeshInstance3D = $Body
@onready var name_label: Label3D = $NameLabel
@onready var hands: Hands = $Hands
@onready var vitals: Vitals = $Vitals


func _enter_tree() -> void:
	set_multiplayer_authority(str(name).to_int())
	display_name = "Crew %d" % (str(name).to_int() % 1000)


func _ready() -> void:
	mission = Mission.of(self)
	var loadout := mission.crew.loadout
	for t in $Tools.get_children():
		if not loadout.is_empty() and not str(t.name) in loadout:
			$Tools.remove_child(t)
			t.queue_free()
	tools.assign($Tools.get_children())
	var id := get_multiplayer_authority()
	name_label.text = display_name
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color.from_hsv(fmod(id * 0.618034, 1.0), 0.55, 0.9)
	body_mesh.material_override = body_mat
	_tool_mat.emission_enabled = true
	tool_model.material_override = _tool_mat
	grab_ray.add_exception(self)
	var mine := is_multiplayer_authority()
	camera.current = mine
	interact_ray.enabled = mine
	grab_ray.enabled = mine
	if mine:
		var spawn := mission.crew.spawn_marker(id)
		global_position = spawn.global_position
		rotation.y = spawn.global_rotation.y
		mission.incident_log.client_event.connect(func(kind: String, text: String) -> void:
			if kind == "release":
				hands.on_dropped(text)
			elif kind == "hold_ended":
				_held_button = ""
				if text != "":
					toast(text)
			elif kind == "revive":
				vitals.wake_up())


func current_tool() -> CrewTool:
	return tools[tool]


## The trolley (group "pushables") this crew member is pushing, if any.
func pushing() -> Node:
	for t in get_tree().get_nodes_in_group("pushables"):
		if mission.is_ancestor_of(t) and t.is_pushed_by(self):
			return t
	return null


## The machine whose controls this crew member holds, if any.
func operated_machine() -> Node:
	for m in mission.machines():
		if m.operator_id() == get_multiplayer_authority():
			return m
	return null


func knocked() -> bool:
	return vitals.knocked


## Stunned or knocked out: no control.
func helpless() -> bool:
	return vitals.knocked or _stun > 0.0


## Host: something hit this crew member. Their own machine applies it. A hit
## carrying `momentum` (kg·m/s) of lose_grip_momentum or more also knocks
## everything out of their hands.
func knock(impulse: Vector3, stun: float, momentum := 0.0) -> void:
	_receive_knock.rpc_id(get_multiplayer_authority(), impulse, stun, momentum)
	if momentum >= lose_grip_momentum:
		_lose_grip()


## Host: a hard hit. What you carry drops, the wrench comes off the bolt, your
## hands come off the hoist controls and the trolley handle. Your machine hears
## about it like any other dropped hold, and you start again once you're back
## on your feet.
func _lose_grip() -> void:
	var id := get_multiplayer_authority()
	set_hold("", "", Vector3.ZERO, 0.0)
	mission.incident_log.release_grab(id, "")
	mission.incident_log.end_hold(id, "")
	for m in mission.machines():
		if m.operator_id() == id:
			m.release(self)
	var pushed := pushing()
	if pushed:
		pushed.release_pusher(self)


@rpc("any_peer", "call_local", "reliable")
func _receive_knock(impulse: Vector3, stun: float, momentum: float) -> void:
	velocity += impulse
	_stun = maxf(_stun, stun)
	_hit_shake = maxf(_hit_shake, clampf(stun, 0.3, 1.0))
	vitals.take_hit(momentum)
	if stun >= 2.0 and not vitals.knocked:
		vitals.knock_out("%s got flattened" % display_name)


# --- Owner input -------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or mission == null:
		return
	if event.is_action_released("tool_primary"):
		_release_hold("primary")
	elif event.is_action_released("tool_secondary"):
		_release_hold("secondary")
	if event.is_action_pressed("remove"):
		revive_self()
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, -1.45, 1.45)
		return
	if not captured or knocked() or not mission.running():
		return
	if operated_machine():
		# Hands are on the controls: [E] lets go, nothing else.
		if event.is_action_pressed("interact"):
			mission.send("release_controls")
		return
	for i in tools.size():
		if event.is_action_pressed("tool_%d" % (i + 1)):
			select_tool(i)
	if event.is_action_pressed("tool_next"):
		select_tool((tool + 1) % tools.size())
	elif event.is_action_pressed("tool_prev"):
		select_tool((tool + tools.size() - 1) % tools.size())
	elif event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("tool_primary"):
		use_primary()
	elif event.is_action_pressed("tool_secondary"):
		use_secondary()
	elif event.is_action_pressed("remove"):
		_remove()


## Owner: LMB is always the tool, if you have a hand for it.
func use_primary() -> void:
	if can_use_tool():
		current_tool().primary(aim_target as InteractPoint)


## Owner: RMB is the tool's other action. Carrying something, it throws, unless
## the tool works on what you're aiming at (a valve) and you have a hand for it.
func use_secondary() -> void:
	var on_tool_target := can_use_tool() and current_tool().handles_point(aim_target as InteractPoint)
	if hands.holding and not on_tool_target:
		hands.throw()
	elif can_use_tool():
		current_tool().secondary(aim_target as InteractPoint)


## Owner: is a hand free for the tool?
func can_use_tool() -> bool:
	return hands.holding == null or not hands.both_hands(hands.holding)


func select_tool(i: int) -> void:
	if i == tool or not can_use_tool():
		return
	_release_hold(_held_button)
	current_tool().deselected()
	tool = i


func _interact() -> void:
	if hands.holding:
		hands.release()
		return
	if revive_target:
		mission.send("revive", str(revive_target.get_multiplayer_authority()))
		return
	var pushed := pushing()
	if pushed:
		mission.send("use", path_to(pushed))
		return
	var t := aim_target
	if t is InteractPoint:
		if t.kind == "lever" and mission.extraction:
			mission.send("lever", path_to(t))
		elif t.handler().has_method("use"):
			mission.send("use", path_to(t))
		else:
			for i in tools.size():
				if tools[i].handles_point(t):
					toast("Use the %s on that [%d]" % [tools[i].display_name, i + 1])
		return
	if t is Prop:
		if t.has_method("use_prompt") and t.use_prompt(self) != "":
			mission.send("use", path_to(t))
		else:
			hands.grab(t, aim_point, camera.global_position.distance_to(aim_point))


## R: turn what you're holding (free → upright → flat), or detach a cable end.
func _remove() -> void:
	if hands.holding:
		hands.cycle_align()
		return
	var t := aim_target as InteractPoint
	if t and mission.toolkit and mission.toolkit.cable_at(t):
		mission.send("winch_detach", path_to(t))


## Owner: ask the host to run a continuous action until the button is released.
func start_hold(button: String, kind: String, target: Node, dir: float) -> void:
	_held_button = button
	mission.send("hold", kind, path_to(target) if target else "", Vector3(dir, 0, 0))


func _release_hold(button: String) -> void:
	if button != "" and _held_button == button:
		_held_button = ""
		mission.send("hold", "tool_stop")


## Owner: stop whatever continuous action is running (e.g. the aim moved off).
func cancel_hold() -> void:
	_release_hold(_held_button)


func is_holding_button() -> bool:
	return _held_button != ""


func path_to(n: Node) -> String:
	return str(mission.get_path_to(n))


func toast(text: String) -> void:
	mission.incident_log.local_toast(text)


## HUD prompt for whatever the crosshair is on.
func prompt() -> String:
	if helpless():
		return ""
	var machine := operated_machine()
	if machine:
		return machine.operator_prompt()
	if hands.holding:
		var carrying := hands.prompt()
		if can_use_tool() and aim_target is InteractPoint and current_tool().handles_point(aim_target):
			carrying += "\n" + current_tool().prompt(aim_target)
		return carrying
	if revive_target:
		return "[E] revive %s" % revive_target.display_name
	if pushing():
		return "Pushing the trolley · walk to push, turn to steer · [E] let go"
	var t := aim_target
	if t is InteractPoint:
		if t.kind == "lever" and mission.extraction:
			if mission.extraction.is_rising():
				return "The lift is rising"
			return "[E] %s" % ("cancel extraction" if mission.extraction.is_counting() else "call extraction")
		if current_tool().handles_point(t):
			return current_tool().prompt(t)
		var h: Node = t.handler()
		if h.has_method("prompt_for"):
			return h.prompt_for(self, t)
		for i in tools.size():
			if tools[i].handles_point(t):
				return "%s — switch to %s [%d]" % [t.describe(), tools[i].display_name, i + 1]
		return ""
	var surface := current_tool().surface_prompt()
	if t is Prop:
		var tool_line := current_tool().prop_prompt(t)
		if tool_line != "":
			surface = tool_line
		var use: String = t.use_prompt(self) if t.has_method("use_prompt") else ""
		if use != "":
			return use + ("   ·   " + tool_line if tool_line != "" else "")
		if t.is_grabbable():
			var grab := "[E] %s %s" % ["carry" if hands.can_lift(t) else "drag", t.display_name]
			if t.note != "":
				grab += " · " + t.note
			return grab + ("   ·   " + surface if surface != "" else "")
		if t.note != "":
			return "%s · %s" % [t.display_name, t.note]
	var gate := grab_ray.get_collider() as Gate
	if gate:
		return gate.hint() + ("\n" + surface if surface != "" else "")
	return surface


# --- Vitals (signals wired in player.tscn) -------------------------------------

func _on_knocked_out(reason: String) -> void:
	if hands.holding or _held_button != "":
		hands.holding = null
		_held_button = ""
		mission.send("hold", "")
	if operated_machine():
		mission.send("release_controls")
	for t in tools:
		t.deselected()
	mission.send("report", reason)


func _on_recovered() -> void:
	global_position = mission.crew.spawn_position(get_multiplayer_authority())
	velocity = Vector3.ZERO


## Owner: your hands give out: what you carry drops, you let go of the trolley,
## and the tool stops. (The hoist's controls take no strength: you keep those.)
func _on_gave_out() -> void:
	if hands.holding:
		hands.release()
	cancel_hold()
	var pushed := pushing()
	if pushed:
		mission.send("use", path_to(pushed))
	toast("Your arms give out")


## Owner: alone in the mission there's nobody to revive you. [R] gets you up.
func revive_self() -> void:
	if knocked() and mission.crew.members().size() == 1:
		vitals.wake_up()


## Owner: what you're putting yourself through right now (stamina per second).
func exertion() -> float:
	var e := 0.0
	if _sprinting:
		e += vitals.sprint_cost
	if _swimming:
		e += vitals.swim_cost
	if _held_button != "":
		e += vitals.tool_cost
	if hands.holding:
		e += _effort_cost(hands.strain(hands.holding), vitals.carry_cost)
	var pushed := pushing()
	if pushed:
		e += _effort_cost((pushed.pull_on(self) as Vector3).length() / pushed.push_force, vitals.push_cost)
	return e


func _effort_cost(share: float, full_cost: float) -> float:
	var s := minf(share, 1.0)
	return full_cost * s * s if s >= vitals.easy_share else 0.0


# --- Host: holds ---------------------------------------------------------------

## Host: start/stop a continuous action for this player ("" stops everything).
## "grab" goes to Hands; anything else to the tool that runs that hold kind.
## "grab_stop" and "tool_stop" end just that one: a one-handed item and a tool
## run side by side.
func set_hold(kind: String, path: String, v: Vector3, f: float) -> void:
	if kind == "grab_stop":
		hands.host_stop()
		return
	if kind == "grab":
		hands.host_start(path, v, f)
		if hands._prop and hands.both_hands(hands._prop):
			_stop_tools()
		return
	_stop_tools()
	if kind == "tool_stop":
		return
	if kind == "":
		hands.host_stop()
		return
	if hands._prop and hands.both_hands(hands._prop):
		return  # no hand free
	for t in tools:
		if kind in t.hold_kinds():
			t.host_start(path, v, f)


func _stop_tools() -> void:
	for t in tools:
		t.host_stop()


# --- Simulation ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if mission == null:
		return
	if is_multiplayer_authority():
		_move(delta)
		_update_aim()
	if multiplayer.is_server() and (knocked() or not mission.running()):
		set_hold("", "", Vector3.ZERO, 0.0)
	_update_visuals()


func _move(delta: float) -> void:
	_stun = maxf(0.0, _stun - delta)
	var surface := mission.water_surface_at(global_position + Vector3.UP * 0.1)
	var depth := surface - global_position.y
	var can_act := not helpless() and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or bot_input != null)

	var input := Vector2.ZERO
	if can_act:
		input = bot_input if bot_input != null else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var machine := operated_machine()
	if machine:
		_drive(machine, input)
		input = Vector2.ZERO
	elif _drive_sent != Vector3.ZERO:
		_drive_sent = Vector3.ZERO
	if pushing():
		# Hands on a cart: A/D turn it instead of side-stepping.
		rotate_y(-input.x * deg_to_rad(70.0) * delta)
		input.x = 0.0
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var wants_sprint := (Input.is_action_pressed("sprint") or bot_sprint) and not vitals.spent and not helpless()
	_sprinting = wants_sprint and dir != Vector3.ZERO
	var speed := sprint_speed if wants_sprint else walk_speed
	if depth > 0.4:
		speed *= water_slow
	if hands.holding:
		speed *= 0.7
	var pushed := pushing()
	if pushed:
		speed *= pushed.push_speed_factor()
	# Stunned bodies slide; standing ones grip the floor.
	var accel := (12.0 if is_on_floor() else 3.0) * (0.15 if helpless() else 1.0)
	velocity.x = move_toward(velocity.x, dir.x * speed, accel * speed * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, accel * speed * delta)

	# The world pushes back: water jets, and the floor bucking in a tremor.
	var jet := mission.jet_push_at(global_position + Vector3.UP)
	if jet.length() > 4.0:
		# Caught in the jet: you can't fight it, it carries you.
		velocity += jet * delta * 2.0
		_stun = maxf(_stun, 0.15)
	var shake := mission.tremors.shake
	if shake > 0.45 and is_on_floor():
		velocity += Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * shake * 9.0 * delta

	_swimming = false
	if depth > 1.2:
		velocity.y = maxf(velocity.y - _gravity * 0.3 * delta, -2.0)
		if can_act and Input.is_action_pressed("jump"):
			velocity.y = 2.5
			_swimming = true
	elif not is_on_floor():
		velocity.y -= _gravity * delta
	elif can_act and Input.is_action_just_pressed("jump") and not vitals.spent:
		velocity.y = jump_velocity
		vitals.spend(vitals.jump_cost)
	move_and_slide()

	if pushed:
		_tether_to(pushed, delta)
	elif _dragged != Vector3.ZERO:
		# Let go while being dragged: you keep that speed, and your feet brake it.
		velocity += _dragged
		_dragged = Vector3.ZERO

	if global_position.y < -20.0:
		_on_recovered()
	_shake_camera(delta)


## Owner: your hands are on the trolley's handle. You can't walk away from it,
## and you can't turn faster than it does: if it lags (it's heavy, it's stuck)
## it holds you back. If it runs away from you, holding it back pulls you after
## it: the force your hands put on it, less what your feet can brace against
## (`foot_grip`). Looking up and down stays free.
func _tether_to(pushed: Node, delta: float) -> void:
	var cart_yaw: float = pushed.heading() - PI / 2.0
	var off_yaw := angle_difference(cart_yaw, rotation.y)
	var max_off := deg_to_rad(12.0)
	if absf(off_yaw) > max_off:
		rotation.y = cart_yaw + clampf(off_yaw, -max_off, max_off)
	var fwd := (-global_basis.z * Vector3(1, 0, 1)).normalized()
	var stand: Vector3 = pushed.handle_for(self) - fwd * pushed.handle_reach
	var off := (global_position - stand) * Vector3(1, 0, 1)
	# Sideways: you line up behind the handle. These corrections are moves,
	# not teleports: a trolley swinging next to a wall can't shove you through it.
	var side := fwd.cross(Vector3.UP)
	var lateral := off.dot(side)
	_shift(-side * lateral * 0.5)
	velocity -= side * velocity.dot(side)
	# Forward: walking into a trolley that won't go stops you. (If it rolls
	# ahead, you don't get dragged after it: your hands hold it back.)
	var ahead := off.dot(fwd)
	var slack := 0.3
	if ahead > slack:
		_shift(-fwd * (ahead - slack))
		velocity -= fwd * maxf(0.0, velocity.dot(fwd))
	# Pulled: only towards the trolley (pushing it still just holds you back).
	var pull := maxf(0.0, (pushed.pull_on(self) as Vector3).dot(fwd))
	var excess := pull - (foot_grip if is_on_floor() else 0.0)
	if excess > 0.0:
		_dragged += fwd * excess / body_mass * delta
	else:
		_dragged = _dragged.move_toward(Vector3.ZERO, -excess / body_mass * delta)
	if _dragged != Vector3.ZERO:
		_shift(_dragged * delta)


## Nudge the body by `motion` unless a wall is in the way (checked from a
## little above the floor, so the floor you stand on doesn't count).
func _shift(motion: Vector3) -> void:
	if not test_move(global_transform.translated(Vector3.UP * 0.08), motion):
		global_position += motion


## Owner: movement keys drive the machine. x = A/D, y = W (+1) / S (-1).
## Sent only when it changes (reliable), so holding a key costs nothing.
func _drive(machine: Node, input: Vector2) -> void:
	var v := Vector3(input.x, -input.y, 0.0).round()
	if v != _drive_sent:
		_drive_sent = v
		mission.send("drive", path_to(machine), "", v)


func _shake_camera(delta: float) -> void:
	_hit_shake = move_toward(_hit_shake, 0.0, delta * 1.5)
	var s := clampf(mission.tremors.shake + _hit_shake, 0.0, 1.0) * max_shake
	camera.rotation = Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s) * 0.5)
	# Dazed: the view tilts while stunned.
	camera.rotation.z += 0.25 if helpless() else 0.0


func _update_aim() -> void:
	interact_ray.force_raycast_update()
	grab_ray.force_raycast_update()
	var from := camera.global_position
	aim_target = null
	aim_point = grab_ray.to_global(grab_ray.target_position)
	var body_dist := INF
	if grab_ray.is_colliding():
		aim_point = grab_ray.get_collision_point()
		body_dist = from.distance_to(aim_point)
	# Interact points win unless a wall is clearly in front of them.
	if interact_ray.is_colliding() and from.distance_to(interact_ray.get_collision_point()) <= body_dist + 0.6:
		aim_target = interact_ray.get_collider()
	elif grab_ray.get_collider() is Prop:
		aim_target = grab_ray.get_collider()
	revive_target = _downed_teammate_in_aim(body_dist)


## Owner: the passed-out teammate we're looking at and close enough to reach.
## (Crew bodies aren't on the rays' layers, so this looks along the aim itself.)
func _downed_teammate_in_aim(wall_dist: float) -> CrewMember:
	var from := camera.global_position
	var aim := -camera.global_basis.z
	for c in mission.crew.members():
		if c == self or not c.knocked():
			continue
		var to: Vector3 = c.global_position + Vector3.UP * 0.4 - from
		if to.length() <= REVIVE_REACH and to.length() <= wall_dist + 0.6 and aim.dot(to.normalized()) >= 0.9:
			return c
	return null


func _update_visuals() -> void:
	body_mesh.rotation.z = PI / 2.0 if knocked() else 0.0
	body_mesh.position.y = 0.4 if knocked() else 0.9
	var t := current_tool()
	_tool_mat.albedo_color = t.color
	_tool_mat.emission = t.color * 0.3
	tool_model.scale = t.model_size
	name_label.visible = not is_multiplayer_authority()
