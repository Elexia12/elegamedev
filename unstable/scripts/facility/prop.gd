class_name Prop
extends RigidBody3D
## Networked physics object: cargo, debris, rubble, braces, equipment.
## Simulated on the host only; clients hold a frozen copy that interpolates
## toward the replicated pose. Water floats it and drags it. Anything moving
## fast enough knocks over the crew member it hits (falling rubble, a
## toppling column, a crate a teammate threw at you).
##
## Salvage has a condition (100% = intact). Its value is value × condition.
## Hard impacts cost condition: (impact speed − damage_threshold) × fragility
## percent, so a gently lowered motor keeps its value and a slammed one
## doesn't. Every impact is also passed on to whatever it hit (take_hit), so a
## swinging motor can rupture a pipe or crack a damaged floor, and falling
## debris crushes the loose salvage it lands on.

@export var display_name := "Crate"
@export var value := 0
@export_enum("salvage", "primary", "optional", "debris", "equipment") var role := "salvage"
## Fraction of its weight the water carries when fully submerged.
@export var buoyancy := 0.6
## Body height, for the submerged fraction.
@export var height := 1.0
@export var water_drag := 1.5
## Starts frozen in place until woken (by a tremor, a failing support, a
## wrench undoing its bolts…).
@export var dormant := false
## Value lost per second while mostly submerged (condition floored at 25%).
@export var water_damage := 0.0
## Nothing here legitimately moves faster than this (m/s: a 45 m fall). Above it
## the physics has blown up: see _undo_launch.
@export var max_speed := 30.0
## Speed above which hitting a crew member knocks them back.
@export var hit_speed := 3.5
## Salvage worth something shows its name and value when your crew member is
## within this distance (m): a tooltip, not a sign. Nothing else gets a label.
@export var label_range := 5.0
@export_group("Impact damage")
## Condition lost (%) per m/s of impact speed above damage_threshold. 0 = sturdy.
@export var fragility := 0.0
## Impacts slower than this (m/s change in velocity) do no damage.
@export var damage_threshold := 2.0
@export_group("Sound")
## Impact speed (m/s change in velocity) heard at full volume. Plays the
## optional ImpactSound child on every peer; DamageSound plays when it costs value.
@export var impact_full_speed := 4.0

var condition := 100.0
var current_value := 0.0
var submerged := 0.0
var secured := false
## How many crew have their hands on this (host counts them, replicated).
var carriers := 0
## Client: where the local player's hands have this, if they're carrying it. Waiting
## for the host's position it would trail them by half a metre or more, so it's
## drawn here, unless the host has it further away than `HELD_DRIFT` (a wall is
## holding it back).
var local_hold := Vector3.ZERO
var has_local_hold := false
## Shown in the aim prompt after the name (set every frame by e.g. a Mounting).
var note := ""
var mission: Mission
## See local_hold (m).
const HELD_DRIFT := 1.5

## Replicated impact counter + the value the last one cost (drives the
## "−120 cr" popup and sparks on every peer).
var hits := 0
var last_loss := 0.0
## Replicated impact counter + how hard the last one was (0..1): drives the
## ImpactSound on every peer.
var bumps := 0
var bump_strength := 0.0
var _home: Transform3D
## Where it last was at a sane speed, and the crew it's passing through.
var _safe_position := Vector3.ZERO
var _let_through: Array[CrewMember] = []
var _bounds_box := AABB()
var _has_bounds := false
var _net_pos := Vector3.ZERO
var _net_rot := Quaternion.IDENTITY
var _has_net := false
var _hit_cooldown := 0.0
var _impact_cooldown := 0.0
## The hardest impact (m/s) charged to condition in the last moment, and how
## much longer that moment lasts (see _damage).
var _charged_dv := 0.0
var _damage_window := 0.0
## Secured for good (handed over at a deposit zone): never moves again.
var _locked := false
var _shown_hits := 0
var _heard_bumps := 0
var _impact_pitch := 1.0
## Velocity before this step resolved contacts (impacts read this, not the bounce).
var _last_velocity := Vector3.ZERO
## Velocities of the last few steps: a hit on something round or soft spreads
## over 2-3 steps, so impact severity is the change across this window.
var _velocity_history: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

@onready var label: Label3D = get_node_or_null("Label")
@onready var sparks: CPUParticles3D = get_node_or_null("Sparks")
@onready var impact_sound: AudioStreamPlayer3D = get_node_or_null("ImpactSound")
@onready var damage_sound: AudioStreamPlayer3D = get_node_or_null("DamageSound")


func _ready() -> void:
	add_to_group("net")
	add_to_group("props")
	mission = Mission.of(self)
	current_value = value
	_home = transform
	_safe_position = global_position
	# A client's copy is moved every drawn frame toward the host's pose, so it's
	# smooth already: drawing it between physics steps too would hold it back.
	if not multiplayer.is_server():
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if impact_sound:
		_impact_pitch = impact_sound.pitch_scale
	if label:
		label.top_level = true
	if sparks:
		sparks.top_level = true
		sparks.emitting = false
		sparks.one_shot = true
	if not multiplayer.is_server():
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		return
	freeze = dormant
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)


func is_salvage() -> bool:
	return role in ["salvage", "primary", "optional"]


func is_grabbable() -> bool:
	return not dormant and not _locked


## Release a dormant prop into the simulation.
func wake() -> void:
	dormant = false
	if multiplayer.is_server():
		freeze = false
		sleeping = false


## Host: hand this over for good (a deposit zone). It's moved to `where`,
## frozen, and its value is locked in.
func lock_secured(where: Transform3D) -> void:
	_leave_trolleys()
	_locked = true
	secured = true
	dormant = true
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = where
	reset_physics_interpolation()


func is_locked() -> bool:
	return _locked


## Let go of anything carrying this (a trolley's grip on its cargo, its straps).
## Before moving it by hand: a joint would snap the two back together, through
## whatever is between them.
func _leave_trolleys() -> void:
	for t in get_tree().get_nodes_in_group("pushables"):
		t.release_cargo(self)


## Host: the physics threw this at hundreds of m/s. Crew can't be pushed, so a
## load forced into one (a motor pressed between the floor and a player: measured
## at 285 m/s, and it landed 370 m away) is shot out of them. Put it back where
## it was, and let it through whoever it's crushing until it's clear of them.
func _undo_launch() -> void:
	push_warning("%s launched at %.0f m/s at %v, touching %s" % [display_name, linear_velocity.length(), global_position, get_colliding_bodies()])
	for b in get_colliding_bodies():
		if b is CrewMember and not b in _let_through:
			_let_through.append(b)
			add_collision_exception_with(b)
			b.add_collision_exception_with(self)
	global_position = _safe_position
	reset_physics_interpolation()
	linear_velocity = _last_velocity.limit_length(max_speed)
	angular_velocity = Vector3.ZERO


## Host: crew we let through collide with this again once they're clear of it.
func _forget_cleared_crew() -> void:
	for i in range(_let_through.size() - 1, -1, -1):
		var c: CrewMember = _let_through[i]
		if not is_instance_valid(c):
			_let_through.remove_at(i)
		elif c.global_position.distance_to(global_position) > longest_side() + 1.5:
			remove_collision_exception_with(c)
			c.remove_collision_exception_with(self)
			_let_through.remove_at(i)


## Host: it dropped out of the world. Back to where it started, at rest (its
## fall isn't an impact there).
func _fell_off_map() -> void:
	push_warning("%s fell off the map at %v: back to its start" % [display_name, global_position])
	_leave_trolleys()
	transform = _home
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_velocity_history.fill(Vector3.ZERO)


## The longest side of its collision shapes (m): decides how many hands it takes.
func longest_side() -> float:
	return _bounds().get_longest_axis_size()


## How far it extends from its centre along `dir` (world, unit): where hands
## holding it from both sides go.
func half_width_along(dir: Vector3) -> float:
	var half := _bounds().size * 0.5
	var d := global_basis.orthonormalized().inverse() * dir
	return absf(d.x) * half.x + absf(d.y) * half.y + absf(d.z) * half.z


## Its collision shapes' box, in its own space.
func _bounds() -> AABB:
	if not _has_bounds:
		_has_bounds = true
		var first := true
		for c in get_children():
			if c is CollisionShape3D and c.shape:
				var b: AABB = c.transform * c.shape.get_debug_mesh().get_aabb()
				_bounds_box = b if first else _bounds_box.merge(b)
				first = false
	return _bounds_box


func point_velocity(at: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(at - global_position)


func _on_body_entered(body: Node) -> void:
	if body is CrewMember and _hit_cooldown <= 0.0:
		var speed := maxf(linear_velocity.length(), _last_velocity.length())
		# (A physics blow-up isn't a blow: see _undo_launch.)
		if speed < hit_speed or speed > max_speed:
			return
		# Falling away under someone's feet carries them down, it doesn't hit them.
		if body.global_position.y >= global_position.y and point_velocity(body.global_position).y <= 0.0:
			return
		_hit_cooldown = 0.5
		var away: Vector3 = (body.global_position - global_position) * Vector3(1, 0, 1)
		var push := (_last_velocity.normalized() + away.normalized()).normalized()
		var energy := mass * speed
		body.knock(push * minf(energy / 60.0, 10.0) + Vector3.UP * 2.5, clampf(energy / 450.0, 0.3, 3.0), energy)


func _physics_process(delta: float) -> void:
	if mission == null or not multiplayer.is_server():
		return
	_hit_cooldown -= delta
	_impact_cooldown -= delta
	_damage_window -= delta
	if global_position.y < -20.0:
		_fell_off_map()
	_forget_cleared_crew()
	if not freeze:
		if linear_velocity.length() > max_speed:
			_undo_launch()
		else:
			_safe_position = global_position
	var surface := mission.water_surface_at(global_position)
	var bottom := global_position.y - height / 2.0
	submerged = clampf((surface - bottom) / height, 0.0, 1.0) if surface > -1e9 else 0.0
	if not freeze:
		if submerged > 0.0:
			apply_central_force(Vector3.UP * mass * 9.8 * buoyancy * submerged)
			apply_central_force(-linear_velocity * mass * water_drag * submerged)
		_check_impact()
	_last_velocity = linear_velocity
	_velocity_history.pop_front()
	_velocity_history.append(linear_velocity)
	if not _locked and mission.running():
		if water_damage > 0.0 and value > 0 and submerged > 0.5:
			condition = maxf(minf(condition, 25.0), condition - water_damage / value * 100.0 * delta)
	current_value = value * condition / 100.0


## Host: a sudden change in velocity while touching something is an impact.
func _check_impact() -> void:
	if _impact_cooldown > 0.0 or get_contact_count() == 0:
		return
	var dv := (linear_velocity - _velocity_history[0]).length()
	if dv < 0.6:
		return
	_impact_cooldown = 0.25
	bumps += 1
	bump_strength = clampf((dv - 0.6) / maxf(0.1, impact_full_speed - 0.6), 0.0, 1.0)
	for b in get_colliding_bodies():
		if b.has_method("take_hit"):
			b.take_hit(self, dv * mass)
	_damage(dv)


## Host: debris struck this. Salvage takes the blow the debris delivered: how
## fast it came in, scaled down when the debris is lighter than this. So rubble
## landing on a sensor that lies on the floor crushes it, though the floor stops
## the sensor moving (its own jolt is small) and 60 kg barely slows on 3 kg; a
## crate dropped on the 450 kg motor hardly marks it. Bolted salvage (still
## dormant) is safe in its mounting.
func take_hit(by: Prop, _impulse: float) -> void:
	if by.role != "debris" or dormant or freeze:
		return
	var closing := (by._velocity_history[0] - _velocity_history[0]).length()
	_damage(closing * minf(1.0, by.mass / mass))


## Host: cost condition for an impact as hard as `dv` (m/s). One blow can be
## reported twice (this item's own jolt, and the debris that struck it): within
## a short window, only the part harder than what was already charged counts.
func _damage(dv: float) -> void:
	if fragility <= 0.0 or _locked or value <= 0:
		return
	var charged := damage_threshold
	if _damage_window > 0.0:
		charged = maxf(charged, _charged_dv)
	if dv <= charged:
		return
	_charged_dv = dv
	_damage_window = 0.25
	var loss := minf(condition, (dv - charged) * fragility)
	if loss < 0.5:
		return
	condition -= loss
	hits += 1
	last_loss = value * loss / 100.0
	if loss >= 8.0:
		mission.incident_log.incident("%s took a hard hit (−%s)" % [display_name, mission.money(last_loss)])


func _process(delta: float) -> void:
	if _has_net and not multiplayer.is_server():
		var t := 1.0 - exp(-18.0 * delta)
		var held_at := (get_parent() as Node3D).to_local(local_hold) if has_local_hold else _net_pos
		if has_local_hold and held_at.distance_to(_net_pos) <= HELD_DRIFT:
			position = held_at
		else:
			position = position.lerp(_net_pos, t)
		quaternion = quaternion.slerp(_net_rot, t)
	if hits != _shown_hits:
		_shown_hits = hits
		_show_damage()
	if bumps != _heard_bumps:
		_heard_bumps = bumps
		if impact_sound:
			# Soft knocks are quiet and a little higher; hard hits are loud and deep.
			impact_sound.volume_db = linear_to_db(0.06 + 0.94 * bump_strength)
			impact_sound.pitch_scale = _impact_pitch * randf_range(0.94, 1.06) * (1.08 - 0.16 * bump_strength)
			impact_sound.play()
	if label:
		# In someone's hands it's right in their face: the prompt names it instead.
		label.visible = value > 0 and carriers == 0 and mission.local_distance(global_position) <= label_range
		if label.visible:
			label.global_position = global_position + Vector3.UP * (height / 2.0 + 0.6)
			label.text = _label_text()


func _label_text() -> String:
	var lines := "%s\n%s" % [display_name, mission.money(current_value)]
	if secured:
		lines += "  ✔"
	return lines


## Every peer: sparks, a crunch and a floating "−120 cr" where it got hit.
func _show_damage() -> void:
	if damage_sound:
		damage_sound.play()
	if sparks:
		sparks.global_position = global_position
		sparks.restart()
	var pop := Label3D.new()
	pop.text = "−%s" % mission.money(last_loss)
	pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pop.modulate = Color(1.0, 0.35, 0.25)
	pop.font_size = 56
	pop.outline_size = 12
	pop.no_depth_test = true
	mission.add_child(pop)
	pop.global_position = global_position + Vector3.UP * (height / 2.0 + 1.1)
	var tw := pop.create_tween()
	tw.set_parallel()
	tw.tween_property(pop, "global_position:y", pop.global_position.y + 1.2, 1.4)
	tw.tween_property(pop, "modulate:a", 0.0, 1.4).set_delay(0.4)
	tw.chain().tween_callback(pop.queue_free)


func net_get() -> Array:
	return [position, quaternion, dormant, condition, secured, submerged, hits, last_loss, bumps, bump_strength, carriers]


func net_set(s: Array) -> void:
	_net_pos = s[0]
	_net_rot = s[1]
	dormant = s[2]
	condition = s[3]
	current_value = value * condition / 100.0
	secured = s[4]
	submerged = s[5]
	hits = s[6]
	last_loss = s[7]
	if not _has_net:
		# Joining mid-run: don't replay old hits.
		_shown_hits = hits
		_heard_bumps = s[8]
	bumps = s[8]
	bump_strength = s[9]
	carriers = s[10]
	if not _has_net or position.distance_to(_net_pos) > 4.0:
		position = _net_pos
		quaternion = _net_rot
	_has_net = true
