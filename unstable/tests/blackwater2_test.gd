extends SceneTree
## Headless test for Blackwater Station 2.0 (solo):
##   godot --headless --path . --fixed-fps 60 -s res://tests/blackwater2_test.gd
## Blackwater's own rules are covered by blackwater_test.gd; this checks what 2.0 adds: that every
## new route can be walked, the new salvage sits where it should and can be got at (hoist 2 reaches
## motor 2 and lowers it to the trolley, the flooded bridge gives way under a motor, the basement
## floods over VFD 3), and that the contract counts 2 of 3 VFDs from either deposit zone.

var main: Node
var m: Mission
var p: CrewMember
var fails := 0
var t := 0.0
var steps: Array = []
var at := 0
var mark := Vector3.ZERO
var homes := {}


func _initialize() -> void:
	seed(1)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	steps = [
		[0.05, func() -> void:
			main.select_mission(1)
			main.start_solo()],
		[0.5, _start],
		[1.0, _settled],

		# --- Every new route can be walked ------------------------------------------------------
		_walk("across the flooded bridge, from the bay into pump hall 2", Vector3(32.0, 0.05, -21.0), PI, 3.0,
			func(c: Vector3) -> bool: return c.z > -8.0 and c.y > -0.3),
		_walk("up the stair onto the mezzanine", Vector3(37.9, 0.05, -7.6), PI, 3.5,
			func(c: Vector3) -> bool: return c.y > 3.3),
		_walk("off the stair's landing onto the mezzanine, by motor 2", Vector3(37.9, 3.55, 3.3), -PI / 2.0, 1.0,
			func(c: Vector3) -> bool: return c.x > 39.5 and c.y > 3.3),
		_walk("down the ramp into the switchgear basement", Vector3(33.5, 0.05, 2.5), PI, 3.5,
			func(c: Vector3) -> bool: return c.y < -2.7 and c.z > 12.0),
		_walk("through the doorway from the basement into the tunnel annex", Vector3(27.0, -2.95, 5.75), PI / 2.0, 2.0,
			func(c: Vector3) -> bool: return c.x < 22.7),
		_walk("down the narrow stair into the channel under the bridge", Vector3(29.95, 0.05, -7.6), 0.0, 2.5,
			func(c: Vector3) -> bool: return c.y < -2.7),
		_walk("up onto the control room platform", Vector3(-12.5, 0.05, -6.55), -PI / 2.0, 2.5,
			func(c: Vector3) -> bool: return c.y > 1.3),

		[0.1, func() -> void:
			var tr := m.get_node("PumpHall2/Trolley2") as Prop
			var wide := tr.half_width_along(Vector3.RIGHT) * 2.0
			var long := tr.half_width_along(Vector3.FORWARD) * 2.0
			_check(minf(wide, long) < 2.5 - 0.4 and minf(wide, long) < 3.0 - 0.6, "trolley 2 fits the 2.5 m annex doorway and the 3 m ramp (%.1f m wide)" % minf(wide, long))],

		[0.1, func() -> void:
			var tr := m.get_node("PumpHall2/Trolley2") as Trolley
			# Behind its handle, facing along it, and take it.
			var hp: Vector3 = tr.handle_point.global_position
			var out: Vector3 = ((hp - tr.global_position) * Vector3(1, 0, 1)).normalized()
			p.global_position = Vector3(hp.x, 0.05, hp.z) + out * 0.8
			p.rotation = Vector3(0, atan2(out.x, out.z), 0)
			p.velocity = Vector3.ZERO
			p.reset_physics_interpolation()],
		[0.3, func() -> void:
			var tr := m.get_node("PumpHall2/Trolley2") as Trolley
			m.request("use", "PumpHall2/Trolley2", "", Vector3.ZERO, 0.0, Vector3.ZERO)
			mark = tr.global_position
			p.bot_input = Vector2(1, 0)],
		[1.0, func() -> void:
			var tr := m.get_node("PumpHall2/Trolley2") as Trolley
			var aside := (tr.global_position - mark).dot(p.global_basis.x)
			_check(p.pushing() == tr and aside > 1.0, "with an empty trolley, D steps you sideways and it comes along (%.2f m)" % aside)
			p.bot_input = Vector2.ZERO
			m.request("use", "PumpHall2/Trolley2", "", Vector3.ZERO, 0.0, Vector3.ZERO)
			tr.global_position = homes[tr]
			tr.reset_physics_interpolation()],

		# --- Hoist 2 --------------------------------------------------------------------------------
		[0.1, func() -> void:
			var h := m.get_node("PumpHall2/Hoist2") as OverheadHoist
			var motor := m.get_node("PumpHall2/PumpMotor2") as Prop
			var eye := motor.get_node("LiftingEye") as Node3D
			var rail := h.global_transform
			var along := rail.affine_inverse() * eye.global_position
			_check(absf(along.z) < 0.3 and absf(along.x) < h.rail_length / 2.0 - 0.3, "motor 2's lifting eye is under hoist 2's rail (%.2f m off it)" % absf(along.z))
			var drop := -along.y
			_check(drop > h.min_length and drop < h.max_length, "and the hook comes down to it (%.1f m of %.1f)" % [drop, h.max_length])
			var trolley := m.get_node("PumpHall2/Trolley2") as Node3D
			var over := rail.affine_inverse() * trolley.global_position
			_check(absf(over.z) < 0.4 and absf(over.x) < h.rail_length / 2.0 - 0.3, "trolley 2 starts under the rail too")
			# Lowered onto the trolley's deck, the motor's eye is this far below the rail.
			var deck_eye := -over.y - 0.6 - (eye.global_position.y - motor.global_position.y) - 0.5
			_check(deck_eye < h.max_length, "and the hook reaches down far enough to set the motor on it (%.1f m)" % deck_eye)
			var pendant := h.get_node("Pendant") as Node3D
			_check(pendant.global_position.y > 3.3 and pendant.global_position.x > 38.5, "its controls are up on the mezzanine")],

		# --- The flooded bridge -----------------------------------------------------------------------
		[0.1, func() -> void:
			var bridge := m.get_node("FloodedBridge") as DamagedCorridor
			var jp := bridge.get_node("JackPoint") as Node3D
			var floor_hit := _ray_down(jp.global_position + Vector3.UP * 0.5)
			_check(floor_hit < -2.8 and floor_hit > -3.2, "the bridge's jack point is on the channel floor (%.2f)" % floor_hit)
			var motor := m.get_node("PumpMotor2" if false else "PumpHall2/PumpMotor2") as Prop
			(m.get_node("PumpHall2/Motor2Mounting") as Mounting)._release()
			motor.global_transform = Transform3D(Basis(), Vector3(32.0, 0.8, -13.0))
			motor.reset_physics_interpolation()],
		[8.0, func() -> void:
			var bridge := m.get_node("FloodedBridge") as DamagedCorridor
			_check(bridge.is_collapsed, "with a 450 kg motor on it and no jack, the flooded bridge gives way (stress %.0f%%)" % bridge.stress)
			var motor := m.get_node("PumpHall2/PumpMotor2") as Prop
			_check(motor.global_position.y < -1.0, "and the motor ends up in the channel (y=%.1f)" % motor.global_position.y)],

		# --- The basement floods first -------------------------------------------------------------
		[0.1, func() -> void:
			var vfd := m.get_node("Basement/VfdModule3") as Prop
			_check(vfd.dormant and vfd.global_position.y < -1.5, "VFD 3 is bolted low in the basement (y=%.1f)" % vfd.global_position.y)
			(m.get_node("Water/StationFlood") as FloodZone).level = 2.0],
		[1.0, func() -> void:
			var vfd := m.get_node("Basement/VfdModule3") as Prop
			_check(vfd.submerged > 0.5, "with 2 m of water in the pit, it's under water (%.0f%%)" % (vfd.submerged * 100.0))
			var vfd2 := m.get_node("ControlRoom/VfdModule2") as Prop
			_check(vfd2.submerged < 0.01, "while VFD 2, up on its platform, stays dry")
			(m.get_node("Water/StationFlood") as FloodZone).level = 0.35],

		# --- The contract: 2 of 3 VFDs and a motor, from either deposit zone ------------------------
		[0.1, func() -> void:
			var c := m.contract as SalvageContract
			var one := m.get_node("ControlRoom/VfdModule") as Prop
			(m.get_node("ControlRoom/VfdMounting") as Mounting)._release()
			_drop_at(one, (m.get_node("Bay/DepositZone") as Node3D).global_position + Vector3.UP * 0.4)],
		[2.5, func() -> void:
			var c := m.contract as SalvageContract
			var r := c.results(false)
			_check((m.get_node("ControlRoom/VfdModule") as Prop).secured, "a VFD in the first deposit zone is secured")
			_check(not r.objectives[0][1], "one VFD isn't the contract (\"%s\")" % r.objectives[0][0])
			var two := m.get_node("ControlRoom/VfdModule2") as Prop
			(m.get_node("ControlRoom/Vfd2Mounting") as Mounting)._release()
			_drop_at(two, (m.get_node("Bay/DepositZone2") as Node3D).global_position + Vector3.UP * 0.4)
			var motor := m.get_node("PumpHall/PumpMotor") as Prop
			(m.get_node("PumpHall/MotorMounting") as Mounting)._release()
			_drop_at(motor, (m.get_node("Bay/DepositZone2") as Node3D).global_position + Vector3(0.0, 0.6, 1.8))],
		[3.0, func() -> void:
			var c := m.contract as SalvageContract
			_check((m.get_node("ControlRoom/VfdModule2") as Prop).secured, "the second deposit zone, by the bridge, secures salvage too")
			var r := c.results(false)
			_check(r.objectives[0][1] and r.objectives[0][0].contains("2/2 of 3"), "two VFDs complete the contract (\"%s\")" % r.objectives[0][0])
			_check(r.objectives[1][1] and r.objectives[1][0].contains("1/2"), "one motor is the jackpot (\"%s\")" % r.objectives[1][0])
			_check(r.outcome == "CONTRACT COMPLETE + JACKPOT", "the run would be %s" % r.outcome)
			_check(r.objectives[2][0].contains("/8"), "eight bonus items: six sensors and two crates (\"%s\")" % r.objectives[2][0])
			var lines := c.objective_lines(false)
			_check("\n".join(lines).contains("sensors 0/6") and "\n".join(lines).contains("crates 0/2"), "the HUD counts the bonus by kind (%s)" % lines.filter(func(l: String) -> bool: return l.begins_with("BONUS")))
			_check((m.get_node("PumpHall2/Hoist2") as OverheadHoist).flip_controls, "hoist 2's A and D are swapped for its controls' side")
			c.on_collapse()],
		[0.5, func() -> void:
			_check((m.get_node("DamagedCorridor") as DamagedCorridor).is_collapsed, "when the station fails, the corridor comes down")],
	]
	# A walk is two steps (start, then check): flatten them. Then delays to start times.
	var flat: Array = []
	for s in steps:
		if s[0] is Array:
			flat.append_array(s)
		else:
			flat.append(s)
	steps = flat
	var when := 0.0
	for s in steps:
		when += s[0]
		s[0] = when


func _physics_process(delta: float) -> bool:
	t += delta
	if p:
		p.vitals.health = p.vitals.health_max
	while at < steps.size() and t >= steps[at][0]:
		steps[at][1].call()
		at += 1
	if at >= steps.size():
		print("\n%s — %d failure(s)" % ["ALL PASSED" if fails == 0 else "FAILED", fails])
		quit(1 if fails else 0)
		return true
	return false


func _start() -> void:
	m = main.mission()
	_check(m != null and m.name.begins_with("Mission") and m.scene_file_path.ends_with("blackwater_station_2.tscn"), "Blackwater Station 2.0 is the second mission (%s)" % (m.scene_file_path if m else "none"))
	p = m.crew.local_member()
	m.tremors.calm_interval = 9999.0
	m.tremors.unstable_interval = 9999.0
	m.tremors._next = 9999.0
	if m.clock.phase_changed.is_connected(m._on_phase_changed):
		m.clock.phase_changed.disconnect(m._on_phase_changed)
	var roles := {"primary": 0, "optional": 0, "salvage": 0}
	for pr in m.props():
		if pr.is_salvage():
			roles[pr.role] += 1
			homes[pr] = pr.global_position
	_check(roles.primary == 3 and roles.optional == 2 and roles.salvage == 8, "3 VFDs, 2 motors, 6 sensors and 2 crates to salvage (%s)" % roles)
	_check(is_equal_approx(m.clock.collapse_time, 900.0), "15 minutes before the station fails, as in Blackwater")
	_check((m.contract as SalvageContract).contract_needed == 2, "the contract wants 2 of the 3 VFDs")
	for tr: String in ["PumpHall/Trolley", "PumpHall2/Trolley2", "PumpHall2/Crate1", "PumpHall2/Crate2", "Bay/SupportJack3"]:
		homes[m.get_node(tr)] = (m.get_node(tr) as Node3D).global_position


func _settled() -> void:
	var moved: Array[String] = []
	for pr: Node3D in homes:
		if pr.global_position.distance_to(homes[pr]) > 0.15:
			moved.append("%s %.2f m" % [pr.name, pr.global_position.distance_to(homes[pr])])
	_check(moved.is_empty(), "everything rests where it was placed, nothing falls through (%s)" % ", ".join(moved))


## Two steps: put the player at `from` facing `yaw` and walk forward; `seconds` later,
## check where they got.
func _walk(what: String, from: Vector3, yaw: float, seconds: float, ok: Callable) -> Array:
	return [[0.1, func() -> void:
		p.global_position = from
		p.velocity = Vector3.ZERO
		p.rotation = Vector3(0, yaw, 0)
		p.head.rotation = Vector3.ZERO
		p.reset_physics_interpolation()
		p.bot_input = Vector2(0, -1)],
		[seconds, func() -> void:
		p.bot_input = Vector2.ZERO
		_check(ok.call(p.global_position), "you can walk %s (got to %s)" % [what, p.global_position.snapped(Vector3(0.1, 0.1, 0.1))])]]


func _drop_at(pr: Prop, where: Vector3) -> void:
	pr.linear_velocity = Vector3.ZERO
	pr.angular_velocity = Vector3.ZERO
	pr.global_transform = Transform3D(Basis(), where)
	pr.reset_physics_interpolation()


func _ray_down(from: Vector3) -> float:
	var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 10.0, 1))
	return (hit.position as Vector3).y if not hit.is_empty() else -INF


func _check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1
