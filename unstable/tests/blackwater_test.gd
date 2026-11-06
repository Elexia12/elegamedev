extends SceneTree
## Headless acceptance test for Blackwater Station (solo, host-authoritative):
##   godot --headless --path . --fixed-fps 60 -s res://tests/blackwater_test.gd
## Drives Mission.request() (the same entry point player input uses) through a
## whole salvage run, then a second run for the hazards. The checks follow the
## acceptance tests in the prototype spec.

const HOIST := "PumpHall/OverheadHoist"

var main: Node
var m: Mission
var p: CrewMember
var p2: CrewMember
var frame := 0
var fails := 0
var steps: Array = []
## Per-frame controllers set by steps (a player walking, the operator steering).
var walkers := {}
## Crew -> Mounting path: each frame, put an idle wrench on the next free bolt.
var wrenchers := {}
var tick := Callable()
var mark := Vector3.ZERO
var mark_f := 0.0
var mark_v := Vector3.ZERO
var mark_g := 0.0
var mark_steps := 0
var swing := 0.0
## Most checks aren't about being tired: keep the player fresh, except where set
## false (the health checks).
var fresh := true


func _initialize() -> void:
	# The same run every time, so a failure means something changed. Other seeds shake
	# out rare physics: `-- --seed=N`.
	var chosen := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			chosen = a.trim_prefix("--seed=").to_int()
	seed(chosen)
	print("random seed ", chosen)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	steps = [
		[0.05, func() -> void: main.start_solo()],
		[0.3, _check_spawn],

		# --- Wrench: unbolting the VFD module -------------------------------------
		[0.05, func() -> void:
			_place(p, Vector3(-13.5, 0.05, -14.0), PI / 2.0, -0.42)
			_aim_at(p, _n("ControlRoom/VfdMounting/Bolts/Bolt1").global_position)
			_req("hold", "wrench", "ControlRoom/VfdMounting/Bolts/Bolt1/Point", Vector3(-1, 0, 0))],
		[0.1, func() -> void:
			_check(m.contract.briefing() == "", "the briefing disappears once you walk into the station")
			_check(p.prompt().contains("unscrew"), "aiming at a cabinet bolt says what the wrench does (\"%s\")" % p.prompt().get_slice("·", 1).strip_edges())],
		[0.95, func() -> void:
			var mt := _n("ControlRoom/VfdMounting") as Mounting
			_check(mt.bolts_out() == 1 and not mt.bolts[0].visible, "one wrench undoes one bolt in about a second, and it's gone (%d of 4 out)" % mt.bolts_out())
			_check((_n("ControlRoom/VfdModule") as Prop).dormant, "the module stays bolted in until the last one is out")
			m.crew.add_member(99)
			p2 = m.crew.member(99)
			_place(p2, Vector3(-13.5, 0.05, -13.4), PI / 2.0, -0.39)
			wrenchers[p] = "ControlRoom/VfdMounting"
			wrenchers[p2] = "ControlRoom/VfdMounting"],
		[1.05, func() -> void:
			var mt := _n("ControlRoom/VfdMounting") as Mounting
			_check(mt.bolts_out() == 3, "two wrenches on two bolts work at once: two more out in the next second (%d of 4)" % mt.bolts_out())],
		[1.0, func() -> void:
			var mt := _n("ControlRoom/VfdMounting") as Mounting
			wrenchers.clear()
			_check(mt.released, "the last bolt out frees it (~3 s with two, instead of 4)")
			_check(not (_n("ControlRoom/VfdModule") as Prop).dormant, "the VFD module is loose")
			_place(p, Vector3(-13.5, 0.05, -14.0), PI / 2.0, -0.42)  # back to facing the module
			_req("hold", "")
			p2.set_hold("", "", Vector3.ZERO, 0.0)
			_place(p2, Vector3(-3.0, 0.05, -27.0), 0.0, 0.0)],

		# --- Carrying fragile salvage ------------------------------------------------
		[0.3, func() -> void:
			p._update_aim()
			_check(p.aim_target == _n("ControlRoom/VfdModule") and p.prompt().contains("carry"), "once unbolted, aiming at the module offers to carry it (\"%s\")" % p.prompt())
			_place(p, Vector3(-13.8, 0.05, -14.0), PI / 2.0, 0.0)
			_req("hold", "grab", "ControlRoom/VfdModule", Vector3.ZERO, 1.4)],
		[1.0, func() -> void:
			var vfd := _n("ControlRoom/VfdModule") as Prop
			_check(vfd.global_position.y > 0.9 and p.hands.can_lift(vfd), "one crew member lifts the 38 kg module (y=%.2f)" % vfd.global_position.y)
			walkers[p] = Vector3(1.0, 0, 0)
			mark_f = vfd.condition],
		[2.0, func() -> void:
			walkers.erase(p)
			var vfd := _n("ControlRoom/VfdModule") as Prop
			_check(vfd.global_position.x > -14.3, "it comes along when you walk (x=%.1f)" % vfd.global_position.x)
			_check(vfd.condition >= mark_f - 0.01, "careful carrying costs nothing (%d%%)" % roundi(vfd.condition))
			# Look down so it's held near the floor, then let go: a gentle set-down.
			p.head.rotation.x = -1.0],
		[1.0, func() -> void: _req("hold", "")],
		[1.0, func() -> void:
			var vfd := _n("ControlRoom/VfdModule") as Prop
			_check(vfd.condition >= mark_f - 0.01 and vfd.hits == 0, "setting it down gently (looking down) does no damage (%d%%)" % roundi(vfd.condition))
			p.head.rotation.x = 0.0
			_req("hold", "grab", "ControlRoom/VfdModule", Vector3.ZERO, 1.4)],
		[1.2, func() -> void: _req("hold", "")],
		[1.0, func() -> void:
			var vfd := _n("ControlRoom/VfdModule") as Prop
			_check(vfd.condition < mark_f - 5.0 and vfd.hits > 0, "dropping it from chest height damages it (%d%%, −%s)" % [roundi(vfd.condition), m.money(vfd.last_loss)])
			_check(vfd.bumps > 0 and vfd.impact_sound != null and vfd.damage_sound != null, "and you hear it land, and crunch (%d impacts)" % vfd.bumps)
			mark_f = vfd.condition],

		# --- Deposit secures value, exactly once --------------------------------------
		[0.1, func() -> void:
			_place(p, Vector3(-3.0, 0.05, -27.5), 0.0, 0.0)
			var vfd := _n("ControlRoom/VfdModule") as Prop
			vfd.global_transform = Transform3D(Basis(), Vector3(-1.0, 0.32, -23.0))
			vfd.linear_velocity = Vector3.ZERO
			vfd.angular_velocity = Vector3.ZERO],
		[0.5, func() -> void:
			_check(not (_n("ControlRoom/VfdModule") as Prop).secured, "not secured the moment it lands (it has to sit for a second)")],
		[1.0, func() -> void:
			var vfd := _n("ControlRoom/VfdModule") as Prop
			var c := m.contract as SalvageContract
			_check(vfd.secured and vfd.is_locked(), "left in the deposit zone, the module is secured")
			_check(vfd.global_position.x > 6.0 and vfd.global_position.y > 0.9, "and loaded onto the truck bed (%s)" % vfd.global_position)
			_check(absf(c.secured_value() - vfd.current_value) < 0.5, "secured value = its value at that condition (%s)" % c.money(c.secured_value()))
			mark_g = c.secured_value()],
		[1.0, func() -> void:
			var c := m.contract as SalvageContract
			_check(absf(c.secured_value() - mark_g) < 0.5, "and it's counted exactly once (%s)" % c.money(c.secured_value()))
			_check(not (_n("ControlRoom/VfdModule") as Prop).is_grabbable(), "secured salvage can't be picked up again")],

		# --- A tremor knocks the wrench off; bonus sensors ------------------------------
		[0.1, func() -> void:
			_place(p, Vector3(-6.0, -2.95, 8.6), PI, -0.3)],
		[0.4, func() -> void:
			_req("hold", "wrench", "Pit/Transmitter1Mounting/Bolts/Bolt1/Point", Vector3(-1, 0, 0))],
		[0.2, func() -> void:
			mark_f = (_n("Pit/Transmitter1Mounting") as Mounting).bolts[0].progress
			m.tremors.shake = 0.7],
		[0.1, func() -> void:
			var b := (_n("Pit/Transmitter1Mounting") as Mounting).bolts[0]
			_check(b.progress < mark_f and (p.tools[0] as WrenchTool)._point == null, "a tremor knocks the wrench off the bolt and undoes some of it (%d%% → %d%%)" % [roundi(mark_f * 100.0), roundi(b.progress * 100.0)])
			m.tremors.shake = 0.0],
		[0.5, func() -> void:
			m.tremors.shake = 0.0
			wrenchers[p] = "Pit/Transmitter1Mounting"],
		[1.7, func() -> void:
			wrenchers.erase(p)
			_check((_n("Pit/Transmitter1Mounting") as Mounting).released, "sensor clamps come off quickly (4 small bolts, 0.4 s each)")
			_req("hold", "")],

		# --- Debris: a hard hit knocks the wrench off; it crushes loose salvage ------------
		[0.1, func() -> void:
			_place(p, Vector3(16.7, -2.95, 2.0), -PI / 2.0, 0.0)
			_aim_at(p, _n("Pit/Transmitter2Mounting/Bolts/Bolt1").global_position)
			_req("hold", "wrench", "Pit/Transmitter2Mounting/Bolts/Bolt1/Point", Vector3(-1, 0, 0))],
		[0.15, func() -> void:
			_check((p.tools[0] as WrenchTool)._point != null, "(the wrench is on a sensor bolt)")
			_drop_rubble(p.global_position + Vector3.UP * 2.07, 7.0)],
		[0.5, func() -> void:
			var b := (_n("Pit/Transmitter2Mounting") as Mounting).bolts[0]
			_check((p.tools[0] as WrenchTool)._point == null and not b.is_out(), "rubble falling on you knocks the wrench off the bolt (%d%% undone)" % roundi(b.progress * 100.0))
			_check(not p.knocked(), "without knocking you out")
			var t2 := _n("Pit/Transmitter2") as Prop
			mark_steps = t2.hits
			t2.take_hit(_n("Rubble/Rubble1") as Prop, 60.0 * 8.0)
			_check(t2.hits == mark_steps, "debris striking salvage that's still bolted in does no damage")
			var t1 := _n("Pit/Transmitter1") as Prop
			mark_steps = t1.hits
			mark_f = t1.condition
			# (It lies at the foot of the pit wall: drop the rubble clear of the wall.)
			_drop_rubble(t1.global_position + Vector3(0, 0.55, -0.35), 6.0)],
		[0.6, func() -> void:
			var t1 := _n("Pit/Transmitter1") as Prop
			_check(t1.hits > mark_steps and t1.condition < mark_f - 10.0, "rubble landing on a loose sensor crushes it (%d%% → %d%%)" % [roundi(mark_f), roundi(t1.condition)])
			_stow_rubble()],

		# --- Inlet valve: crank it with the wrench -------------------------------------
		[0.1, func() -> void:
			_place(p, Vector3(4.0, -2.95, 8.6), PI, -0.4)
			mark_f = (_n("Pit/InletValve") as Valve).opening
			mark_g = (_n("Water/WaterMain") as WaterMain).flow()
			_req("hold", "wrench", "Pit/InletValve/Point", Vector3(-1, 0, 0))],
		[0.1, func() -> void:
			_check(p.prompt().contains("crank"), "aiming the wrench at the inlet valve explains it (\"%s\")" % p.prompt().left(60))],
		[2.9, func() -> void:
			var v := _n("Pit/InletValve") as Valve
			var f := (_n("Water/WaterMain") as WaterMain).flow()
			_check(v.opening < mark_f - 0.25 and f < mark_g, "holding LMB cranks the inlet valve shut (%d%% → %d%%), slowing the flooding" % [roundi(mark_f * 100.0), roundi(v.opening * 100.0)])
			_req("hold", "")
			# Now with bare hands: no tool out.
			p._put_tool_away()
			v.opening = mark_f
			_aim_at(p, _n("Pit/InletValve/Point").global_position)],
		[0.1, func() -> void:
			_check(not p.tool_out and p.prompt().contains("crank"), "with no tool out, the valve still says how to crank it (\"%s\")" % p.prompt().left(60))
			p.use_primary()],
		[0.5, func() -> void:
			var v := _n("Pit/InletValve") as Valve
			var centre := (v.wheel.get_parent() as Node3D).global_position
			_check(p.cranked_valve() == v and p.hands.arm_l.visible and p.hands.arm_r.visible, "cranking, both your hands are on the wheel")
			var palms: Array[float] = []
			for arm: Node3D in [p.hands.arm_l, p.hands.arm_r]:
				palms.append((arm.get_node("Hand/Palm") as Node3D).global_position.distance_to(centre))
			_check(palms[0] > 0.15 and palms[0] < 0.4 and palms[1] > 0.15 and palms[1] < 0.4, "gripping its rim (%.2f and %.2f m from the centre)" % [palms[0], palms[1]])
			mark = (p.hands.arm_r.get_node("Hand/Palm") as Node3D).global_position
			mark_v = p.body.palm(true)],
		[0.4, func() -> void:
			var moved := (p.hands.arm_r.get_node("Hand/Palm") as Node3D).global_position.distance_to(mark)
			_check(moved > 0.03, "and they go round with it as it turns (%.2f m)" % moved)
			_check(p.body.palm(true).distance_to(mark_v) > 0.02, "other players see your body's hands do it too")],
		[2.0, func() -> void:
			var v := _n("Pit/InletValve") as Valve
			_check(v.opening < mark_f - 0.25, "and holding LMB cranks it shut by hand (%d%% → %d%%)" % [roundi(mark_f * 100.0), roundi(v.opening * 100.0)])
			p._release_hold("primary")
			p.select_tool(0)],

		# --- The hoist: from the booth, motor up out of the pit ----------------------
		[0.1, func() -> void:
			# Up in the hoist booth, at the console beside the window.
			_place(p, Vector3(14.6, 3.65, -15.0), PI / 2.0, -0.35)],
		[0.1, func() -> void:
			_check(p.global_position.y > 3.4, "the hoist booth is a raised room over the hall (y=%.1f)" % p.global_position.y)
			_check(p.prompt().contains("take the controls"), "the booth console says what [E] does (\"%s\")" % p.prompt())
			_req("use", HOIST + "/Pendant/Point")],
		[0.1, func() -> void:
			var h := _hoist()
			_check(h.operator == 1 and p.operated_machine() == h, "[E] on the console takes the hoist controls")
			_check(p.prompt().contains("HOIST CONTROLS"), "and the HUD shows the hoist controls")
			_drive(Vector3(-1, 0, 0))],
		[2.0, func() -> void:
			var h := _hoist()
			_check(h.x < -1.5 and h.vx < -1.0, "A/D runs the carriage along the rail with limited acceleration (x=%.2f, v=%.2f)" % [h.x, h.vx])
			_check(h.motor_sound.playing, "the hoist motor whirs while the carriage runs")
			_drive(Vector3.ZERO)],
		[0.6, func() -> void:
			_check(_hoist().vx == 0.0, "letting go brakes it hard (stopped within 0.6 s)")
			_check(_hoist().brake_sound.playing, "with a clunk from the brake")
			_seek_x(-6.5)],
		[4.5, func() -> void:
			tick = Callable()
			var h := _hoist()
			_check(absf(h.anchor_position().z - 4.0) < 0.4, "the rail runs out over the pit, above the motor (z=%.1f)" % h.anchor_position().z)
			mark_f = h.length
			_drive(Vector3(0, -1, 0))],
		[7.6, func() -> void:
			var h := _hoist()
			_drive(Vector3.ZERO)
			_check(h.length > mark_f + 4.5, "S lowers the hook down into the pit (%.1f → %.1f m)" % [mark_f, h.length])
			_check(h.eye_in_reach() != null, "the hook is now next to the motor's lifting eye")
			# A teammate down in the pit hooks it (the operator is up in the booth).
			_place(p2, Vector3(12.8, -2.95, 4.0), 0.0, 0.0)
			_check(m._in_reach(p2, h.hook_point) and not m._in_reach(p, h.hook_point), "the hook is in reach from the pit floor, not from the booth")
			h.use(p2, h.hook_point)],
		[0.1, func() -> void:
			_check(_hoist().load_path == "PumpHall/PumpMotor", "[E] on the hook hooks the motor")
			_place(p2, Vector3(14.0, -2.95, 5.6), 0.0, -0.6)
			wrenchers[p2] = "PumpHall/MotorMounting"],
		[6.1, func() -> void:
			wrenchers.erase(p2)
			_check(not (_n("PumpHall/PumpMotor") as Prop).dormant, "a teammate unbolts the motor, bolt by bolt, while the operator holds it on the hook")
			p2.set_hold("", "", Vector3.ZERO, 0.0)
			_place(p2, Vector3(12.8, -2.95, 6.0), 0.0, 0.0)
			_drive(Vector3(0, 1, 0))],
		[3.0, func() -> void:
			var h := _hoist()
			var motor := _n("PumpHall/PumpMotor") as Prop
			_drive(Vector3.ZERO)
			_check(motor.global_position.y > -1.2, "W raises it off its base (y=%.2f)" % motor.global_position.y)
			_check(absf(h.tension - motor.mass * 9.8) < motor.mass * 9.8 * 0.35, "the chain carries its weight (%.1f kN)" % (h.tension / 1000.0))
			_check(m._in_reach(p2, h.hook_point) and h.prompt_for(p2, h.hook_point).contains("unhook"), "from the pit floor you can still reach the hook: you could unhook it even hanging (\"%s\")" % h.prompt_for(p2, h.hook_point))
			_place(p2, Vector3(10.0, -2.95, 8.5), 0.0, 0.0)
			# Lift it clear of the pit and of the water main before moving it.
			tick = func() -> void:
				_drive(Vector3(0, 1, 0) if (_n("PumpHall/PumpMotor") as Prop).global_position.y < 3.8 else Vector3.ZERO)],
		[8.0, func() -> void:
			tick = Callable()
			_drive(Vector3.ZERO)
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(motor.global_position.y > 3.6, "W hauls it all the way up out of the pit (y=%.2f)" % motor.global_position.y)
			_drive(Vector3(1, 0, 0))],
		[2.4, func() -> void:
			_drive(Vector3.ZERO)
			swing = 0.0
			tick = func() -> void:
				var off := ((_n("PumpHall/PumpMotor") as Prop).global_position - _hoist().anchor_position()).dot(_hoist().global_basis.x)
				swing = maxf(swing, absf(off))],
		[2.0, func() -> void:
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(swing > 0.25, "stopping abruptly sets the load swinging (%.2f m)" % swing)
			_check(motor.global_position.y > 3.0 and motor.global_position.y < 6.0, "without flying off (y=%.2f)" % motor.global_position.y)
			mark_f = swing],
		[4.0, func() -> void: swing = 0.0],
		[2.0, func() -> void:
			tick = Callable()
			_check(swing < 0.35 and swing < mark_f * 0.5, "and the swing dies down again (%.2f → %.2f m)" % [mark_f, swing])
			mark_f = (_n("PumpHall/PumpMotor") as Prop).condition
			# Too low to clear the water main at head height: drive into it.
			_drive(Vector3(0, -1, 0))],
		[1.9, func() -> void: _drive(Vector3(1, 0, 0))],
		[5.0, func() -> void:
			var pipe := _n("PumpHall/WaterMainPipe") as PipeRun
			var motor := _n("PumpHall/PumpMotor") as Prop
			_drive(Vector3.ZERO)
			_check(pipe.ruptured, "swinging the motor into the water main ruptures it")
			_check((_n("Water/WaterMain") as WaterMain).flow() > mark_g * 0.5, "the burst pipe pours more water into the station")
			_check(motor.condition > mark_f - 3.0, "a slow glancing swing breaks the pipe, not the motor (%d%%)" % roundi(motor.condition))
			_drive(Vector3(0, 1, 0))],
		[2.5, func() -> void:
			_drive(Vector3.ZERO)
			_seek_x(6.0)],
		[6.0, func() -> void:
			tick = Callable()
			_drive(Vector3.ZERO)
			var h := _hoist()
			_check(absf(h.x - 6.0) < 0.3, "the operator brings the motor over the trolley (x=%.2f)" % h.x)
			mark_f = (_n("PumpHall/PumpMotor") as Prop).condition],
		[3.0, func() -> void: _lower_until_supported()],
		[5.0, func() -> void:
			tick = Callable()
			_drive(Vector3.ZERO)
			var motor := _n("PumpHall/PumpMotor") as Prop
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(motor in trolley.cargo(), "lowered onto the trolley deck")
			_check(motor.condition >= mark_f - 0.01, "lowering it gently costs nothing (%d%%)" % roundi(motor.condition))
			_place(p2, Vector3(12.8, 0.05, -8.5), 0.0, 0.0)
			_hoist().use(p2, _hoist().hook_point)],
		[0.1, func() -> void:
			_check(_hoist().load_path == "", "once it rests on the trolley it can be unhooked")
			_place(p2, Vector3(-3.0, 0.05, -27.0), 0.0, 0.0)
			_req("release_controls")],
		[0.1, func() -> void:
			_check(_hoist().operator == 0 and p.operated_machine() == null, "[E] lets go of the controls")
			# Test shortcut: wheel the loaded trolley over to the control-room side
			# of the hall (its grip on the motor re-forms once they settle).
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			var off := motor.global_position - trolley.global_position
			trolley.release_cargo(motor)
			for b: RigidBody3D in [trolley, motor]:
				b.linear_velocity = Vector3.ZERO
				b.angular_velocity = Vector3.ZERO
			trolley.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(3.0, 0.45, -12.0))
			motor.global_position = trolley.global_position + off],

		# --- The trolley ------------------------------------------------------------------
		[1.2, func() -> void:
			# Stand behind the handle (it faces +X) and take it.
			_place(p, Vector3(4.75, 0.05, -12.0), PI / 2.0, -0.75)
			mark = (_n("PumpHall/Trolley") as Prop).global_position],
		[0.1, func() -> void:
			_check(p.prompt().contains("push the trolley"), "aiming at the trolley says how to push it (\"%s\")" % p.prompt())
			_req("use", "PumpHall/Trolley")],
		[0.1, func() -> void:
			_check(p.pushing() != null, "[E] takes the handle")
			p.head.rotation.x = 0.0
			mark = (_n("PumpHall/Trolley") as Prop).global_position
			mark_steps = (p.get_node("Footsteps") as Footsteps).steps
			p.bot_input = Vector2(0, -1)],
		[2.0, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			var feet := p.get_node("Footsteps") as Footsteps
			_check(feet.steps - mark_steps >= 2 and feet.stream == feet.dry_steps,
				"walking makes footsteps on the concrete (%d steps)" % (feet.steps - mark_steps))
			feet._step(0.2, 0.0)
			_check(feet.stream == feet.wet_steps, "in ankle-deep water they splash")
			feet._step(0.8, 0.0)
			_check(feet.stream == feet.wade_steps, "and wading, they slosh")
			feet.stop()
			var moved := mark.x - trolley.global_position.x
			var drift := absf(trolley.global_position.z - mark.z)
			_check(moved > 1.8, "walking pushes the loaded trolley (moved %.1f m)" % moved)
			_check(drift < 0.3, "it rolls straight on its fixed wheels (drift %.2f m over %.1f m)" % [drift, moved])
			_check(_n("PumpHall/PumpMotor") in trolley.cargo(), "the motor rides along on the deck")
			var stand: Vector3 = trolley.handle_for(p) - (-p.global_basis.z) * trolley.handle_reach
			_check(((p.global_position - stand) * Vector3(1, 0, 1)).length() < 0.45, "the pusher stays at the handle")
			# Keep walking and turn (the mouse): steer it like a cart.
			mark_f = trolley.heading()
			p.bot_input = Vector2(0, -1)
			tick = func() -> void:
				p.rotate_y(deg_to_rad(70.0) / 60.0)],
		[0.8, func() -> void:
			tick = Callable()
			var trolley := _n("PumpHall/Trolley") as Trolley
			var turned := rad_to_deg(absf(angle_difference(mark_f, trolley.heading())))
			var off := rad_to_deg(absf(angle_difference(trolley.heading(), p.rotation.y + PI / 2.0)))
			_check(turned > 25.0, "the mouse steers the trolley (it turned %.0f° in 0.8 s)" % turned)
			_check(off < 15.0, "it turns with you, held in your hands (%.0f° off your heading)" % off)
			_check(_n("PumpHall/PumpMotor") in trolley.cargo(), "and the motor stays on through the turn")
			# A sideways step with the motor on: it barely comes.
			mark = trolley.global_position
			mark_v = -p.global_basis.x
			p.bot_input = Vector2(-1, 0)],
		[0.6, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			var aside := (trolley.global_position - mark).dot(mark_v)
			_check(aside < 0.35, "A/D step sideways; with the motor on, the trolley barely comes along (%.2f m)" % aside)
			_check(p.pushing() == trolley, "and you keep hold of it")
			p.bot_input = Vector2.ZERO
			_req("use", "PumpHall/Trolley")],
		[0.1, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(p.pushing() == null and trolley.linear_velocity.length() > 0.3, "[E] lets go, and the loaded trolley rolls on (%.1f m/s)" % trolley.linear_velocity.length())],
		[3.0, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.linear_velocity.length() < 0.05, "then rolls to a stop (%.2f m/s, at %s)" % [trolley.linear_velocity.length(), trolley.global_position])
			p.bot_input = null],
		[0.5, func() -> void:
			# Reckless: ram the loaded trolley at the 1 m door to the control room.
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			mark = motor.global_position - trolley.global_position
			mark_f = motor.condition
			trolley.linear_velocity = trolley.global_basis.x * 3.5
			motor.linear_velocity = trolley.global_basis.x * 3.5],
		[1.2, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			var slid := ((motor.global_position - trolley.global_position) - mark).length()
			_check(slid > 0.15, "ramming the 1 m door makes the unstrapped motor slide (%.2f m)" % slid)
			_check(trolley.global_position.x > -3.0, "the loaded trolley doesn't fit through the door (x=%.1f)" % trolley.global_position.x)],
		[1.5, func() -> void:
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(motor.condition < mark_f, "and the crash costs the motor condition (%d%% → %d%%)" % [roundi(mark_f), roundi(motor.condition)])],

		# --- Secure the motor, then leave -----------------------------------------------
		[1.5, func() -> void:
			var motor := _n("PumpHall/PumpMotor") as Prop
			motor.global_transform = Transform3D(Basis(), Vector3(-1.0, 0.52, -23.5))
			motor.linear_velocity = Vector3.ZERO
			motor.angular_velocity = Vector3.ZERO
			mark_f = motor.condition],
		[1.6, func() -> void:
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(motor.secured and motor.global_position.x > 6.0, "the motor is secured and loaded onto the truck")
			_place(p, Vector3(-3.0, 0.05, -27.5), 0.0, 0.0)
			_place(p2, Vector3(-4.0, 0.05, -27.5), 0.0, 0.0)],
		[0.2, func() -> void:
			(_n("PumpHall/PumpMotor") as Prop).apply_central_impulse(Vector3(0, 3000, 0))
			_place(p, Vector3(4.9, 0.05, -23.8), 0.0, -0.1)],
		[0.1, func() -> void:
			_check(p.prompt().contains("start the truck"), "the ignition says what [E] does (\"%s\")" % p.prompt().left(40))
			_req("use", "Bay/Truck/Ignition")
			_place(p, Vector3(-3.0, 0.05, -27.5), 0.0, 0.0)],
		[0.2, func() -> void:
			_check((_n("Bay/Truck") as TruckDeparture).is_counting(), "[E] on the ignition starts the departure countdown")
			_check(m.contract.banner()[0].contains("TRUCK LEAVES"), "with a banner telling everyone to get to the yard")
			_check((_n("PumpHall/PumpMotor") as Prop).condition >= mark_f - 0.01, "secured salvage can't be damaged any more")],
		[10.5, func() -> void:
			_check(main.results.visible, "the truck leaves and the results screen shows")
			var txt: String = main.results.text.text
			_check(txt.contains("CONTRACT COMPLETE + JACKPOT"), "outcome: CONTRACT COMPLETE + JACKPOT")
			_check(txt.contains("Payout") and txt.contains("cr"), "payout in credits")
			_check(txt.contains("Left in the station"), "unrecovered bonus sensors are listed")
			_check(not txt.contains("Rescue fees"), "no rescue fee: everyone made it to the yard")
			print("--- results ---\n", txt.substr(0, 1200))],

		# --- Second run: hazards ---------------------------------------------------------
		[0.2, func() -> void: main.start_mission()],
		[0.3, func() -> void:
			m = main.mission()
			p = m.crew.local_member()
			p.select_tool(0)
			_quiet()
			_check(m != null and m.running(), "restart spawns a fresh mission (%s)" % m.name)
			_place(p, Vector3(-4.6, 0.05, -12.2), -PI / 2.0, 0.0)
			mark_f = (_n("ControlRoom/HallDoor") as Prop).rotation.y
			# Really walk (move_and_slide, colliding with the panel), not a ghost slide.
			p.bot_input = Vector2(0, -1)],
		[1.6, func() -> void:
			p.bot_input = null
			var turned := rad_to_deg(absf(angle_difference((_n("ControlRoom/HallDoor") as Prop).rotation.y, mark_f)))
			var door := _n("ControlRoom/HallDoor") as Prop
			_check(turned > 60.0, "walking into the control room door swings it wide open (%.0f°)" % turned)
			_check(p.global_position.x > -2.4, "and you walk through it into the hall (x=%.2f)" % p.global_position.x)
			_check(door.global_position.distance_to(Vector3(-3, 0, -12.7)) < 0.05, "it stays on its hinge")
			# The corridor hoist's empty hook over the intact deck: it stops on it.
			var ch := _n("CorridorHoist") as OverheadHoist
			var keep_x := ch.x
			ch.x = -4.0
			var room := ch._room_below()
			ch.x = keep_x
			_check(room < 3.0, "over the intact corridor, the hoist hook can only come down to the deck (%.1f m of chain)" % room)],
		[2.5, func() -> void:
			_place(p, Vector3(-1.6, 0.05, -12.2), PI / 2.0, -0.1)
			# Walking through left it wide open: swing it shut to try [E] from the hall.
			var door := _n("ControlRoom/HallDoor") as SwingDoor
			door.global_rotation = Vector3(0, door._closed_yaw, 0)
			door.angular_velocity = Vector3.ZERO
			mark_f = door.rotation.y],
		[0.1, func() -> void:
			_check(p.prompt().contains("push the door"), "from the hall, the door says how to open it (\"%s\")" % p.prompt())
			_req("use", "ControlRoom/HallDoor")],
		[1.0, func() -> void:
			var turned := rad_to_deg(absf(angle_difference((_n("ControlRoom/HallDoor") as Prop).rotation.y, mark_f)))
			_check(turned > 15.0, "[E] pushes it open (%.0f°)" % turned)],

		# --- Damaged corridor, support jack ----------------------------------------------
		[0.2, func() -> void:
			mark_g = (_n("DamagedCorridor") as DamagedCorridor).groans
			_place(p, Vector3(-7.0, 0.05, -4.0), PI / 2.0, 0.0)],
		[0.6, func() -> void:
			var cor := _n("DamagedCorridor") as DamagedCorridor
			_check(cor.groans > int(mark_g) and cor.groan_sound.playing, "one person stepping on makes the deck settle under them (a creak, a crunch)")
			_check(cor.creak_sound.level >= 0.3 and (cor.get_node("CrackDust") as CPUParticles3D).emitting, "it keeps creaking under them, and shakes dust out (%.2f)" % cor.creak_sound.level)
			_place(p, Vector3(-4.6, 0.05, -12.2), 0.0, 0.0)],
		[0.2, func() -> void:
			# Overloaded (the motor alone, gently, no jack): it should warn, loudly, before it goes.
			var motor := _n("PumpHall/PumpMotor") as Prop
			motor.wake()
			motor.linear_velocity = Vector3.ZERO
			motor.global_transform = Transform3D(Basis(), Vector3(-8.0, 0.52, -4.0))
			mark_g = (_n("DamagedCorridor") as DamagedCorridor).cracks],
		[1.5, func() -> void:
			var cor := _n("DamagedCorridor") as DamagedCorridor
			_check(not cor.is_collapsed and cor.groans > 0 and cor.creak_sound.level > 0.8, "with too much on it, the deck groans and creaks hard (%.2f)" % cor.creak_sound.level)
			_check(cor.cracks > int(mark_g) and cor.grit_sound.level > 0.5 and (cor.get_node("SeamDust1") as CPUParticles3D).emitting,
				"it cracks, and grit and dust pour from the seams (%d cracks)" % (cor.cracks - int(mark_g)))
			# Back off: take the weight off again.
			var motor := _n("PumpHall/PumpMotor") as Prop
			motor.linear_velocity = Vector3.ZERO
			motor.global_transform = Transform3D(Basis(), Vector3(4.0, -2.4, 3.0))
			mark_f = cor.stress],
		[2.0, func() -> void:
			var cor := _n("DamagedCorridor") as DamagedCorridor
			_check(not cor.is_collapsed and cor.stress <= mark_f + 0.5, "backing off in time saves it (stress stays at %d%%)" % roundi(cor.stress))
			_check(cor.grit_sound.level < 0.2 and cor.stress > 35.0, "it goes quiet again, but it's weaker now (%d%%)" % roundi(cor.stress))],
		[0.2, func() -> void:
			_place(p, Vector3(-8.0, -2.95, -0.5), 0.0, 0.0)
			var jack := _n("Bay/SupportJack1") as SupportJack
			jack.global_transform = Transform3D(Basis(), Vector3(-8.0, -2.53, -4.0))
			jack.linear_velocity = Vector3.ZERO
			jack.angular_velocity = Vector3.ZERO],
		[0.8, func() -> void:
			var jack := _n("Bay/SupportJack1") as SupportJack
			_check(jack.use_prompt(p).contains("extend"), "standing upright on the jack point, the jack offers to extend")
			_req("use", "Bay/SupportJack1")],
		[0.2, func() -> void:
			var jack := _n("Bay/SupportJack1") as SupportJack
			var cor := _n("DamagedCorridor") as DamagedCorridor
			_check(jack.installed and cor.jacked, "[E] extends it: the corridor is jacked (safe load %d kg)" % roundi(cor.safe_load()))
			_check(jack.ram_sound.playing, "the ram runs up with a sound")
			_place(p, Vector3(4.0, -2.95, 3.0), 0.0, 0.0)
			var motor := _n("PumpHall/PumpMotor") as Prop
			motor.wake()
			motor.global_transform = Transform3D(Basis(), Vector3(-9.0, 0.52, -4.0))
			motor.linear_velocity = Vector3.ZERO
			mark_f = cor.stress],
		[3.0, func() -> void:
			var cor := _n("DamagedCorridor") as DamagedCorridor
			_check(not cor.is_collapsed and cor.stress < mark_f + 5.0, "jacked, it holds the 450 kg motor (stress %d%%, load %d kg)" % [roundi(cor.stress), roundi(cor.load_kg)])
			var jack := _n("Bay/SupportJack1") as SupportJack
			_check(jack._seated and not jack.ram_sound.playing, "the ram has seated against the deck (a clunk) and gone quiet")
			_check(cor.groans > 0 and cor.creak_sound.level > 0.2, "the deck groans as the motor's weight comes on, and creaks under it (%.2f)" % cor.creak_sound.level)
			cor.slip_chance = 1.0
			var motor := _n("PumpHall/PumpMotor") as Prop
			motor.global_transform = Transform3D(Basis(), Vector3(-9.0, 2.2, -4.0))
			motor.linear_velocity = Vector3(0, -2.0, 0)],
		[0.6, func() -> void:
			var jack := _n("Bay/SupportJack1") as SupportJack
			_check(not jack.installed, "dropping the motor on the deck knocks the jack loose")
			_check(jack.release_sound.playing, "it springs loose with a sound")
			# Standing on the end slab when it goes.
			_place(p, Vector3(-12.3, 0.05, -4.0), 0.0, 0.0)
			mark_g = p._stun],
		[2.5, func() -> void:
			var cor := _n("DamagedCorridor") as DamagedCorridor
			_check(cor.is_collapsed, "unjacked and overloaded, the corridor gives way")
			var slab := _n("DamagedCorridor/Slabs/Slab2") as Prop
			_check(not slab.dormant and slab.global_position.y < -0.6, "its slabs fall into the pit (y=%.1f)" % slab.global_position.y)
			_check((_n("PumpHall/PumpMotor") as Prop).global_position.y < -1.0, "taking the motor with them")
			_check(not p.knocked() and p.global_position.x > -14.0 and p.global_position.x < -9.0, "standing on a slab when it goes, you ride it down, not flattened or flung (%s)" % p.global_position.snapped(Vector3.ONE * 0.1))
			# The motor can land on you in the wreck, which is fair. Don't let that fail everything after.
			p.vitals.wake_up()
			p._stun = 0.0],

		# --- Second chance: the corridor hoist gets the motor back out ------------------
		[0.2, func() -> void:
			_place(p, Vector3(0.0, 0.05, -8.4), PI / 2.0, -0.3)],
		[0.1, func() -> void:
			_check(p.prompt().contains("take the controls"), "the corridor hoist's controls at the corridor mouth (\"%s\")" % p.prompt())
			_req("use", "CorridorHoist/Pendant/Point")],
		[0.1, func() -> void:
			var h := _n("CorridorHoist") as OverheadHoist
			_check(h.operator == 1, "[E] takes the corridor hoist")
			mark_f = (_n("PumpHall/PumpMotor") as Prop).condition
			# Run over the fallen motor and lower the hook to its lifting eye.
			tick = func() -> void:
				var eye := _n("PumpHall/PumpMotor/LiftingEye") as Node3D
				var d := h.to_local(eye.global_position).x - h.x
				var down := h.anchor_position().y - eye.global_position.y - 0.2
				_req("drive", "CorridorHoist", "", Vector3(signf(d) if absf(d) > 0.25 else 0.0, -1.0 if h.length < down else 0.0, 0))],
		[9.0, func() -> void:
			tick = Callable()
			_req("drive", "CorridorHoist", "", Vector3.ZERO)
			var h := _n("CorridorHoist") as OverheadHoist
			_check(h.eye_in_reach() != null, "its hook reaches the motor down in the wreck of the corridor (motor at %s, hook at %s)" % [(_n("PumpHall/PumpMotor") as Node3D).global_position.snapped(Vector3.ONE * 0.1), h.hook_position().snapped(Vector3.ONE * 0.1)])
			# A teammate climbs down over the fallen slabs and hooks it.
			m.crew.add_member(97)
			var helper := m.crew.member(97)
			_place(helper, (_n("PumpHall/PumpMotor") as Node3D).global_position + Vector3(0, 0.3, 1.0), 0.0, 0.0)
			h.use(helper, h.hook_point)
			_check(h.load_path == "PumpHall/PumpMotor", "a teammate in the void hooks it")
			mark_f = (_n("PumpHall/PumpMotor") as Prop).condition
			_place(helper, Vector3(-4.0, -2.95, 2.0), 0.0, 0.0)
			_req("drive", "CorridorHoist", "", Vector3(0, 1, 0))],
		[6.0, func() -> void:
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(motor.global_position.y > 0.6, "W lifts it up out of the void (y=%.2f)" % motor.global_position.y)
			# Test shortcut: the trolley is waiting in the hall under the rail's east end.
			var trolley := _n("PumpHall/Trolley") as Trolley
			trolley.linear_velocity = Vector3.ZERO
			trolley.angular_velocity = Vector3.ZERO
			trolley.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(1.5, 0.45, -3.6))
			var h := _n("CorridorHoist") as OverheadHoist
			tick = func() -> void:
				var d := 5.5 - h.x
				_req("drive", "CorridorHoist", "", Vector3(signf(d) if absf(d) > 0.25 else 0.0, 0, 0))],
		[9.0, func() -> void:
			var h := _n("CorridorHoist") as OverheadHoist
			_check(absf(h.x - 5.5) < 0.3, "the rail carries it out of the corridor into the hall (x=%.2f)" % h.x)
			var motor := _n("PumpHall/PumpMotor") as Prop
			tick = func() -> void:
				var resting := motor.linear_velocity.length() < 0.2 and h.tension < motor.mass * 9.8 * 0.05 and motor.global_position.y < 1.4
				_req("drive", "CorridorHoist", "", Vector3.ZERO if resting else Vector3(0, -1, 0))],
		[6.0, func() -> void:
			tick = Callable()
			_req("drive", "CorridorHoist", "", Vector3.ZERO)
			var h := _n("CorridorHoist") as OverheadHoist
			var motor := _n("PumpHall/PumpMotor") as Prop
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(motor in trolley.cargo(), "and lowers it onto the trolley: the motor is back in play")
			_check(motor.condition >= mark_f - 1.0, "careful hoisting costs nothing more (%d%%)" % roundi(motor.condition))
			var helper := m.crew.member(97)
			_place(helper, Vector3(0.0, 0.05, -3.6), 0.0, 0.0)
			h.use(helper, h.hook_point)
			_check(h.load_path == "", "unhooked")
			_place(helper, Vector3(-3.0, 0.05, -27.0), 0.0, 0.0)
			_req("release_controls")],

		# --- The hard way out: the service tunnel ---------------------------------------
		[0.2, func() -> void:
			# The corridor is gone. Debris dragged aside into the annex; the loaded
			# trolley at the foot of the tunnel ramp, pointing north (up the ramp).
			# (The tunnel floods with the pit as the run goes on: start this check
			# from the run's starting water level, so it's about the ramp.)
			(_n("Water/StationFlood") as FloodZone).level = 0.35
			var i := 0
			for d in _n("Tunnel").get_children():
				d.global_position = Vector3(22.4, -2.6, 6.8 - i * 0.8)
				i += 1
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			trolley.release_cargo(motor)
			for b: RigidBody3D in [trolley, motor]:
				b.linear_velocity = Vector3.ZERO
				b.angular_velocity = Vector3.ZERO
			trolley.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(19.75, -2.55, 0.5))
			motor.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(19.75, -1.95, 0.5))
			_place(p, Vector3(19.75, -2.95, 2.3), 0.0, -0.75)],
		[1.5, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(_n("PumpHall/PumpMotor") in trolley._joints, "the motor rides the trolley in the tunnel")
			_req("use", "PumpHall/Trolley")],
		[0.1, func() -> void:
			_check(p.pushing() != null, "[E] takes the handle")
			p.head.rotation.x = 0.0
			p.bot_input = Vector2(0, -1)],
		[6.0, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.global_position.y < -1.9, "alone, you can't push the loaded trolley up the steep tunnel ramp (y=%.2f)" % trolley.global_position.y)
			_check(_n("PumpHall/PumpMotor") in trolley.cargo(), "and the motor stays on it")
			mark_f = (_n("PumpHall/PumpMotor") as Prop).condition
			fresh = false
			p.vitals.health = 100.0
			m.crew.add_member(99)
			p2 = m.crew.member(99)
			_place(p2, p.global_position - p.global_basis.x * 0.8, p.rotation.y, 0.0)
			trolley.use(p2, null)
			# The second pusher walks beside the first (remote crew aren't simulated here).
			tick = func() -> void:
				p2.global_position = p.global_position - p.global_basis.x * 0.8
				p2.rotation = p.rotation],
		[14.0, func() -> void:
			tick = Callable()
			p.bot_input = null
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(trolley.global_position.z < -16.0 and trolley.global_position.y > 0.3, "two crew push it up the ramp and out into the bay (%s)" % trolley.global_position.snapped(Vector3.ONE * 0.1))
			_check(p.vitals.health >= 99.0, "pushing doesn't hurt you (health %d)" % roundi(p.vitals.health))
			fresh = true
			_check(motor in trolley.cargo() and motor.condition >= mark_f - 0.01, "with the motor still on it, no worse for the climb (%d%%)" % roundi(motor.condition))
			var shift := trolley.to_local(motor.global_position).x
			_check(shift < -0.08, "unstrapped, the motor slid back down the deck on the ramp, against the handle (%.2f m)" % -shift)
			_req("use", "PumpHall/Trolley")],

		# --- Throwing while walking and looking down ----------------------------------------
		[0.2, func() -> void:
			_place(p, Vector3(-8.0, 0.05, -26.0), 0.0, -1.0)
			var jack := _n("Bay/SupportJack2") as Prop
			jack.global_transform = Transform3D(Basis(), p.global_position + Vector3(0, 0.6, -0.9))
			jack.linear_velocity = Vector3.ZERO
			jack.angular_velocity = Vector3.ZERO
			_req("hold", "grab", "Bay/SupportJack2", Vector3.ZERO, 1.4)],
		[0.8, func() -> void:
			p.bot_input = Vector2(0, -1)],
		[0.4, func() -> void:
			mark_f = 0.0
			tick = func() -> void:
				mark_f = maxf(mark_f, (p.velocity * Vector3(1, 0, 1)).length())
			_req("throw")],
		[0.8, func() -> void:
			tick = Callable()
			p.bot_input = null
			_check(mark_f < 6.0 and not p.knocked(), "throwing while walking and looking down doesn't fling you after it (peak %.1f m/s)" % mark_f)],

		# --- Debris: a hard hit knocks things out of your hands ------------------------------
		[0.2, func() -> void:
			_place(p, Vector3(-8.0, 0.05, -26.0), 0.0, -1.0)
			var jack := _n("Bay/SupportJack2") as Prop
			jack.global_transform = Transform3D(Basis(), p.global_position + Vector3(0, 0.6, -0.9))
			jack.linear_velocity = Vector3.ZERO
			jack.angular_velocity = Vector3.ZERO
			_req("hold", "grab", "Bay/SupportJack2", Vector3.ZERO, 1.4)
			p.hands.holding = jack],
		[0.8, func() -> void:
			_drop_rubble(p.global_position + Vector3.UP * 2.07, 3.2)],
		[0.6, func() -> void:
			var jack := _n("Bay/SupportJack2") as Prop
			_check(p.hands._prop == jack and p.hands.holding == jack, "a light knock from debris shoves you, but you keep hold of what you carry")
			_drop_rubble(p.global_position + Vector3.UP * 2.07, 7.0)],
		[0.6, func() -> void:
			_check(p.hands._prop == null and p.hands.holding == null, "a heavy one knocks it out of your hands")
			_stow_rubble()
			_place(p, Vector3(14.6, 3.65, -15.0), PI / 2.0, -0.35)
			_req("use", HOIST + "/Pendant/Point")],
		[0.2, func() -> void:
			_check(_hoist().operator == 1, "(on the hoist controls again)")
			_drop_rubble(p.global_position + Vector3.UP * 2.07, 7.0)],
		[0.6, func() -> void:
			_check(_hoist().operator == 0 and p.operated_machine() == null, "and off the hoist controls")
			_stow_rubble()
			# The trolley, empty, in the bay; hands on its handle.
			var trolley := _n("PumpHall/Trolley") as Trolley
			for b in trolley.cargo():
				trolley.release_cargo(b)
			trolley.linear_velocity = Vector3.ZERO
			trolley.angular_velocity = Vector3.ZERO
			trolley.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-6.0, 0.45, -24.5))
			_place(p, Vector3(-6.0, 0.05, -22.7), 0.0, -0.75)],
		[1.0, func() -> void: _req("use", "PumpHall/Trolley")],
		[0.3, func() -> void:
			_check(p.pushing() != null, "(pushing the trolley)")
			_drop_rubble(p.global_position + Vector3.UP * 2.07, 3.2)],
		[0.6, func() -> void:
			_check(p.pushing() != null, "a light knock doesn't take you off the trolley handle")
			_drop_rubble(p.global_position + Vector3.UP * 2.07, 7.0)],
		[0.6, func() -> void:
			_check(p.pushing() == null, "a heavy one knocks you off it")
			_stow_rubble()],

		# --- The trolley over a ledge, and back on its wheels ---------------------------------
		[0.1, func() -> void:
			# Lined up with the gap in the pit railing, pointing at the drop.
			var trolley := _n("PumpHall/Trolley") as Trolley
			trolley.linear_velocity = Vector3.ZERO
			trolley.angular_velocity = Vector3.ZERO
			trolley.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(14.0, 0.45, -4.6))
			_place(p, Vector3(14.0, 0.05, -6.4), PI, -0.75)],
		[1.0, func() -> void:
			_req("use", "PumpHall/Trolley")],
		[0.2, func() -> void:
			_check(p.pushing() != null, "(pushing the trolley towards the pit)")
			p.bot_input = Vector2(0, -1)
			tick = func() -> void:
				if p.pushing() == null:
					p.bot_input = null],
		[4.0, func() -> void:
			tick = Callable()
			p.bot_input = null
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.global_position.y < -1.0, "pushed through the railing gap, the trolley falls into the pit (y=%.1f)" % trolley.global_position.y)
			_check(p.pushing() == null and p.global_position.y > -0.5, "and you lose the handle instead of being dragged after it (you at y=%.1f)" % p.global_position.y)
			# Lying on its side in the bay.
			trolley.linear_velocity = Vector3.ZERO
			trolley.angular_velocity = Vector3.ZERO
			trolley.global_transform = Transform3D(Basis(Vector3(1, 0, 0), PI / 2.0), Vector3(-6.0, 0.6, -24.5))
			_place(p, Vector3(-6.0, 0.05, -22.6), 0.0, -0.5)],
		[1.0, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			# (At the deck, towards the caster end: not its lifting lug.)
			_aim_at(p, trolley.to_global(Vector3(0.5, 0.05, 0.0)))
			p._update_aim()
			_check(not trolley.is_upright() and trolley.is_grabbable(), "on its side, the trolley can be grabbed")
			_check(p.prompt().contains("stand it up"), "and the prompt says how to right it (\"%s\")" % p.prompt())
			_req("use", "PumpHall/Trolley")
			_check(p.pushing() == null, "you can't push it while it's on its side")
			_req("hold", "grab", "PumpHall/Trolley", Vector3.ZERO, 1.4)
			p.hands.holding = trolley],
		[0.2, func() -> void:
			_req("align", "", "", Vector3.ZERO, Hands.Align.UPRIGHT)],
		[2.5, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.is_upright(), "grab it and turn it upright [R]: it's back on its wheels (tilt %d°)" % roundi(rad_to_deg(trolley.global_basis.y.angle_to(Vector3.UP))))
			_req("hold", "")
			p.hands.holding = null],
		[1.0, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.is_upright() and not trolley.is_grabbable(), "it stays up when you let go")
			_req("use", "PumpHall/Trolley")
			_check(p.pushing() != null, "and you can push it again")
			_req("use", "PumpHall/Trolley")
			_trolley_ahead_of(p, false)],

		# --- A runaway trolley pulls you after it, harder the heavier it is ---------------
		[1.0, func() -> void: _req("use", "PumpHall/Trolley")],
		[0.3, func() -> void:
			_check(p.pushing() != null, "(holding the empty trolley, standing still)")
			mark = p.global_position
			var trolley := _n("PumpHall/Trolley") as Trolley
			trolley.linear_velocity = trolley.global_basis.x * 2.5],
		[0.8, func() -> void:
			mark_f = p.global_position.distance_to(mark)
			_check(p.pushing() != null and mark_f < 0.3, "an empty trolley rolling away barely tugs you: your feet hold it (moved %.2f m)" % mark_f)
			_req("use", "PumpHall/Trolley")
			_trolley_ahead_of(p, true)],
		[1.5, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(_n("PumpHall/PumpMotor") in trolley._joints, "(the motor rides on it)")
			_req("use", "PumpHall/Trolley")],
		[0.3, func() -> void:
			mark = p.global_position
			var trolley := _n("PumpHall/Trolley") as Trolley
			trolley.linear_velocity = trolley.global_basis.x * 2.5
			(_n("PumpHall/PumpMotor") as RigidBody3D).linear_velocity = trolley.linear_velocity],
		[0.8, func() -> void:
			var moved := p.global_position.distance_to(mark)
			_check(moved > mark_f + 0.4, "with the motor on it, holding it back drags you after it (moved %.2f m)" % moved)
			_check(p.pushing() != null, "and you still have hold of it")
			_req("use", "PumpHall/Trolley")
			_trolley_ahead_of(p, true)],

		# --- Unstrapped cargo rides through normal handling ------------------------------
		[1.5, func() -> void: _req("use", "PumpHall/Trolley")],
		[0.2, func() -> void:
			_check(_n("PumpHall/PumpMotor") in (_n("PumpHall/Trolley") as Trolley)._joints, "(the motor rides on the trolley, unstrapped)")
			p.bot_input = Vector2(-1, 0)],
		[2.0, func() -> void: p.bot_input = Vector2(1, 0)],
		[1.5, func() -> void: p.bot_input = Vector2.ZERO],
		[0.8, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(_n("PumpHall/PumpMotor") in trolley._joints, "spinning the loaded trolley on the spot, and reversing the spin, doesn't slide the motor")
			p.bot_input = Vector2(0, -1)],
		[2.5, func() -> void: p.bot_input = Vector2.ZERO],
		[1.0, func() -> void:
			_check(_n("PumpHall/PumpMotor") in (_n("PumpHall/Trolley") as Trolley)._joints, "nor does walking it and stopping dead")
			_req("use", "PumpHall/Trolley")
			_trolley_ahead_of(p, true)],

		# --- Stamina, passing out, lifting together ------------------------------------------
		[0.1, func() -> void:
			fresh = false
			_req("hold", "")
			_place(p, Vector3(-8.0, 0.05, -26.0), 0.0, 0.0)
			_place(p2, Vector3(-6.4, 0.05, -27.6), PI / 2.0, 0.0)
			p.vitals.health = 100.0
			p.bot_input = Vector2(0, -1)
			p.bot_sprint = true],
		[2.0, func() -> void:
			_check(p.vitals.health >= 100.0, "sprinting doesn't cost anything (health %d)" % roundi(p.vitals.health))
			p.bot_input = Vector2.ZERO
			p.bot_sprint = false
			# A short drop: nothing.
			_place(p, Vector3(-8.0, 1.5, -26.0), 0.0, 0.0)
			mark_steps = p.vitals.hurts],
		[1.0, func() -> void:
			_check(p.vitals.health >= 100.0 and p.vitals.hurts == mark_steps, "a short drop doesn't hurt")
			# A long fall: 6 m onto the bay's concrete.
			_place(p, Vector3(-8.0, 6.0, -26.0), 0.0, 0.0)],
		[1.4, func() -> void:
			_check(p.vitals.health < 75.0 and p.vitals.health > 25.0 and not p.knocked(), "falling 6 m hurts (health %d)" % roundi(p.vitals.health))
			_check(p.vitals.hurts == mark_steps + 1 and p.hurt_sound.playing, "and you hear it (the hit sound)")
			mark_f = p.vitals.health],
		[1.0, func() -> void:
			_check(p.vitals.health <= mark_f + 0.01, "it doesn't come back straight away")
			p.vitals._since_hurt = p.vitals.regen_delay],
		[1.0, func() -> void:
			_check(p.vitals.health > mark_f + 1.0, "but a while after getting hurt, it slowly does (%d)" % roundi(p.vitals.health))
			p.vitals.health = 100.0
			mark_f = p.vitals.health
			mark_steps = p2.vitals.hurts
			p.knock(Vector3.ZERO, 0.1, 100.0)
			# (A teammate's own machine takes their hits; a solo test has no other machine.)
			p2.vitals.take_hit(100.0)],
		[0.05, func() -> void:
			_check(p.vitals.health < mark_f - 8.0 and not p.knocked(), "a hit hurts (health %d)" % roundi(p.vitals.health))
			_check(p2.vitals.hurts == mark_steps + 1 and p2.hurt_sound.playing and p2.hurt_sound.attenuation_model != AudioStreamPlayer3D.ATTENUATION_DISABLED, "a teammate getting hit: you hear it, from where they are")
			p.vitals.health = 5.0
			p.knock(Vector3.ZERO, 0.1, 100.0)],
		[0.05, func() -> void:
			_check(p.knocked(), "and a hit you don't have the health for puts you out")
			m.incident_log.revive(1)],
		[0.1, func() -> void:
			p.vitals.health = 100.0
			_place(p, Vector3(-8.0, 0.05, -26.0), 0.0, 0.0)
			_drop_rubble(Vector3(-8.0, 0.4, -27.6), 0.0)],
		[0.8, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(not p.hands.can_lift(r), "60 kg is too much for one")
			_req("hold", "grab", "Rubble/Rubble1", Vector3.ZERO, 1.6)
			p.hands.holding = r],
		[1.0, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(r.global_position.y < 0.8, "one crew member only drags it (y=%.2f)" % r.global_position.y)
			# Close enough to share it: a step from it, not at arm's length.
			_place(p, r.global_position + Vector3(0.0, 0.0, 0.9) - Vector3.UP * (r.global_position.y - 0.05), 0.0, 0.0)
			_place(p2, r.global_position + Vector3(0.9, 0.0, 0.0) - Vector3.UP * (r.global_position.y - 0.05), PI / 2.0, 0.0)
			p2.set_hold("grab", "Rubble/Rubble1", Vector3.ZERO, 1.0)
			p2.hands.holding = r],
		[1.5, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(r.carriers == 2 and r.global_position.y > 1.0, "two crew lift it between them (y=%.2f)" % r.global_position.y)
			_check(p.hands.grip_distance() < p.hands.grip_reach and p2.hands.grip_distance() < p2.hands.grip_reach, "both within reach of it (%.2f and %.2f m)" % [p.hands.grip_distance(), p2.hands.grip_distance()])
			# A teammate walks off with their end.
			_place(p2, p2.global_position + Vector3(2.0, 0.0, 0.0), PI / 2.0, 0.0)],
		[0.2, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(r.carriers == 2, "out of reach for a moment, they still have it (%.2f m)" % p2.hands.grip_distance())],
		[0.8, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(r.carriers == 1 and p2.hands._prop == null, "out of reach for longer, it slips out of their hands")
			p2.set_hold("", "", Vector3.ZERO, 0.0)],
		[1.0, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(r.carriers == 1 and r.global_position.y < 0.8, "and it comes down on your own hands (y=%.2f)" % r.global_position.y)
			var motor := _n("PumpHall/PumpMotor") as Prop
			motor.carriers = 3
			_check(not p.hands.can_lift(motor), "four crew still can't lift the 450 kg motor")
			motor.carriers = 0
			p.vitals.damage(200.0)],
		[0.3, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(p.knocked() and p.hands.holding == null and r.carriers == 0, "hurt badly enough, you pass out and drop what you held")
			mark = p.global_position
			p.revive_self()
			_check(p.knocked(), "with a teammate in the mission, [R] doesn't get you up")],
		[0.05, func() -> void:
			var hud := _n("HUD")
			_check(hud.blackout.visible and not hud.knocked_label.text.contains("[R]"), "the screen goes dark, and nothing offers [R]")
			m.incident_log.revive(1)],
		[0.1, func() -> void:
			_check(not p.knocked() and p.global_position.distance_to(mark) < 0.2, "a teammate revives you where you fell")
			_check(is_equal_approx(p.vitals.health, p.vitals.wake_health), "with some health back (%d)" % roundi(p.vitals.health))
			p2.vitals.knocked = true
			_place(p, p2.global_position * Vector3(1, 0, 1) + Vector3(0.0, 0.05, 2.0), 0.0, 0.0)
			_aim_at(p, p2.global_position + Vector3.UP * 0.4)],
		[0.1, func() -> void:
			_check(p.revive_target == p2 and p.prompt().contains("revive"), "looking at a teammate who passed out offers to revive them (\"%s\")" % p.prompt())
			p2.vitals.knocked = false
			p.vitals.knock_out("test")
			p.vitals._out_time = p.vitals.wake_time - 0.1
			mark = p.global_position],
		[0.3, func() -> void:
			_check(not p.knocked() and p.global_position.distance_to(mark) < 0.2, "left alone, you come round where you lie")
			# Alone in the mission.
			m.crew.remove_member(97)
			m.crew.remove_member(99)
			p.vitals.knock_out("test")],
		[0.05, func() -> void:
			var hud := _n("HUD")
			_check(hud.knocked_label.text.contains("[R]"), "playing solo, the screen offers [R]")
			p.revive_self()
			_check(not p.knocked(), "and [R] gets you up")
			# Over your head in the pit.
			_place(p, Vector3(4.0, -2.95, 3.0), 0.0, 0.0)
			mark_g = (_n("Water/StationFlood") as FloodZone).level
			(_n("Water/StationFlood") as FloodZone).level = 3.0
			p.vitals.health = 100.0],
		[1.0, func() -> void:
			_check(p.vitals.health < 92.0, "underwater you run out of air, and it hurts (%d)" % roundi(p.vitals.health))
			p.vitals.health = 3.0],
		[0.5, func() -> void:
			_check(p.knocked(), "with nothing left you black out")
			mark_f = p.vitals.drown_time
			p.vitals.drown_time = p.vitals.wake_time + 10.0
			p.vitals._out_time = p.vitals.wake_time + 1.0],
		[0.2, func() -> void:
			_check(p.knocked(), "and you don't come round underwater")
			p.vitals.drown_time = mark_f
			p.vitals._out_time = p.vitals.drown_time - 0.1],
		[0.3, func() -> void:
			_check(not p.knocked() and p.global_position.distance_to(m.crew.spawn_position(1)) < 2.0, "nobody gets you out: you respawn at the start")
			(_n("Water/StationFlood") as FloodZone).level = mark_g
			p.vitals.health = 100.0
			fresh = true
			_stow_rubble()
			_trolley_ahead_of(p, true)
			# Teammates again, for what follows.
			m.crew.add_member(99)
			p2 = m.crew.member(99)
			_place(p2, Vector3(-3.0, 0.05, -27.0), 0.0, 0.0)],

		# --- The body: yours is hidden from you, everyone else's isn't -------------------------
		[0.1, func() -> void:
			var mine := p.body.find_child("VestFront", true, false) as MeshInstance3D
			var theirs := p2.body.find_child("VestFront", true, false) as MeshInstance3D
			var cull := p.camera.cull_mask
			_check(cull & mine.layers == 0, "you don't see your own body")
			_check(cull & theirs.layers != 0, "you do see a teammate's")
			_check(mine.material_override != theirs.material_override and (mine.material_override as StandardMaterial3D).albedo_color != (theirs.material_override as StandardMaterial3D).albedo_color, "and their vest is a different colour")
			_check(not p2.hands.arm_r.visible and not p2.hands.arm_l.visible, "(first-person arms are only for their owner)")],

		# --- The body moves: it animates from what it's actually doing -------------------------
		[0.1, func() -> void:
			_place(p2, Vector3(-3.0, 0.05, -27.0), 0.0, 0.0)
			p2.tool_out = false],
		[0.6, func() -> void:
			_check(absf(p2.body.hip_l.rotation.x) < 0.05 and absf(p2.body.hip_r.rotation.x) < 0.05, "standing still, a teammate's legs are still")
			mark_f = 0.0
			mark_g = 0.0
			mark_steps = 0
			walkers[p2] = Vector3(0, 0, -4.5)
			tick = func() -> void:
				mark_f = maxf(mark_f, absf(p2.body.hip_l.rotation.x))
				mark_g = minf(mark_g, p2.body.knee_l.rotation.x)
				if signf(p2.body.hip_l.rotation.x) != signf(p2.body.hip_r.rotation.x):
					mark_steps += 1],
		[1.0, func() -> void:
			tick = Callable()
			walkers.erase(p2)
			_check(mark_f > 0.3, "walking, their legs swing (%.2f rad)" % mark_f)
			_check(mark_g < -0.2, "and the knees bend (%.2f rad)" % mark_g)
			_check(mark_steps > 30, "one forward, one back")],
		[0.8, func() -> void:
			_check(absf(p2.body.hip_l.rotation.x) < 0.1, "they stop when the teammate stops")
			_place(p2, Vector3(-3.0, 1.5, -27.0), 0.0, 0.0)],
		[0.1, func() -> void:
			pass],
		[0.2, func() -> void:
			_check(p2.body.knee_l.rotation.x < -0.3, "in the air, they tuck their legs (%.2f rad)" % p2.body.knee_l.rotation.x)
			_place(p2, Vector3(-3.0, 0.05, -27.0), 0.0, 0.0)
			p2.tool_out = true],
		[0.03, func() -> void:
			_check(p2.tool_model.visible and p2.body.palm(true).y < (p2.head.global_transform * p2.hands.body_tool_spot).y, "another player's hand brings a tool up from their belt")],
		[0.6, func() -> void:
			var hand: Node3D = p2.body.forearm_r
			_check(p2.body.palm(true).distance_to(p2.tool_model.global_position) < 0.1, "a tool out, it's in their hand (%.2f m off)" % p2.body.palm(true).distance_to(p2.tool_model.global_position))
			_check(p2.tool_model.global_position.distance_to(p2.head.global_transform * p2.hands.body_tool_spot) < 0.1, "which reaches where it holds it (%.2f m off)" % p2.tool_model.global_position.distance_to(p2.head.global_transform * p2.hands.body_tool_spot))
			_check(hand.rotation.x > 0.3, "with the elbow bent (%.2f rad)" % hand.rotation.x)
			p2.tool_out = false
			p2.vitals.knocked = true],
		[1.8, func() -> void:
			_check(p2.body.ragdoll.active, "passing out, they go limp")
			_check(p2.body.hips.global_position.y < 0.4 and p2.body.head.global_position.y < 0.5, "and collapse on the floor (hips at %.2f, head at %.2f)" % [p2.body.hips.global_position.y, p2.body.head.global_position.y])
			_check(p2.body.hips.global_position.y > 0.0, "(on it, not through it)")
			_check(p2.global_position.distance_to(Vector3(-3.0, 0.05, -27.0)) < 0.3, "while their real position stays put")
			var cor := _n("DamagedCorridor") as DamagedCorridor
			_check((p2.body.ragdoll.get_node("Pelvis") as CollisionObject3D).collision_layer & cor.load_area.collision_mask == 0, "(and a limp body weighs nothing on a floor that counts load)")
			# However it landed: the worst case, head twisted right over and a joint pulled out of place.
			p2.body.head.rotation = Vector3(0.9, 0.8, 0.6)
			p2.body.head.position += Vector3(0.05, -0.05, 0.05)
			p2.vitals.knocked = false],
		[0.3, func() -> void:
			_check(not p2.body.ragdoll.active and p2.body.hips.global_position.y < 0.9, "getting up takes a moment (hips at %.2f)" % p2.body.hips.global_position.y)],
		[0.7, func() -> void:
			_check(absf(p2.body.hips.global_position.y - 0.99) < 0.1 and p2.body.hip_l.global_position.y > 0.8, "and they're back on their feet (hips at %.2f)" % p2.body.hips.global_position.y)
			_check(p2.body.head.global_basis.y.dot(Vector3.UP) > 0.95 and p2.body.head.global_position.y > 1.4, "with their head up too (tilted %.2f, at %.2f m)" % [p2.body.head.global_basis.y.dot(Vector3.UP), p2.body.head.global_position.y])
			var drifted := 0.0
			for pivot: Node3D in p2.body._pivots:
				if pivot != p2.body.hips:
					drifted = maxf(drifted, pivot.position.distance_to(p2.body._pivot_homes[pivot]))
			_check(drifted < 0.001, "and every joint back where it belongs (%.3f m off)" % drifted)
			_check(absf(p2.body.spine.rotation.z) < 0.05 and absf(p2.body.arm_r.global_basis.y.dot(Vector3.UP)) > 0.8, "standing straight, arms down")
			_place(p2, Vector3(2.0, -2.95, 4.0), -PI / 2.0, 0.0)
			mark_g = (_n("Water/StationFlood") as FloodZone).level
			(_n("Water/StationFlood") as FloodZone).level = 2.4
			mark_f = 0.0
			tick = func() -> void:
				mark_f = maxf(mark_f, absf(p2.body.hip_l.rotation.x))],
		[1.5, func() -> void:
			tick = Callable()
			_check(mark_f > 0.15, "over their head in water, they tread it, legs kicking (%.2f rad)" % mark_f)
			(_n("Water/StationFlood") as FloodZone).level = mark_g
			_place(p2, Vector3(-3.0, 0.05, -27.0), 0.0, 0.0)],

		# --- A mirror, to see yourself in (no level has one now: the test brings its own) ---------
		[0.1, func() -> void:
			var mirror := (load("res://scenes/components/mirror.tscn") as PackedScene).instantiate() as Mirror
			mirror.name = "Mirror"
			_n("Bay").add_child(mirror)
			mirror.global_transform = Transform3D(Basis(Vector3(-0.78, 0, -0.62), Vector3.UP, Vector3(0.62, 0, -0.78)), Vector3(-10.8, 0, -22.8))
			var vest := p.body.find_child("VestFront", true, false) as MeshInstance3D
			_check(mirror.camera.cull_mask & vest.layers != 0, "a mirror shows your own body")
			var glove := p.hands.arm_r.find_child("Palm", true, false) as MeshInstance3D
			_check(mirror.camera.cull_mask & glove.layers == 0 and p.camera.cull_mask & glove.layers != 0, "but not your first-person arms, which you still see")
			_place(p, mirror.to_global(Vector3(0.3, 0.0, 2.0)), 0.0, 0.0)],
		[0.2, func() -> void:
			var mirror := _n("Bay/Mirror") as Mirror
			var eye := mirror.to_local(p.camera.global_position)
			var seen := mirror.to_local(mirror.camera.global_position)
			_check(seen.distance_to(Vector3(eye.x, eye.y, -eye.z)) < 0.05, "its camera stands behind the glass as far as you stand in front (%.2f m off)" % seen.distance_to(Vector3(eye.x, eye.y, -eye.z)))
			_check(mirror.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "and it renders while you're near")
			# Where something in front of it must appear on the glass, by the geometry of
			# a reflection, against where its picture really has it (left stays left).
			var thing := Vector3(0.25, 1.0, 1.0)
			var hit := eye.z / (eye.z + thing.z)
			var want := Vector2(eye.x + (thing.x - eye.x) * hit, eye.y + (thing.y - eye.y) * hit)
			var px := mirror.camera.unproject_position(mirror.to_global(thing)) / Vector2(mirror.viewport.size)
			var glass_size: Vector2 = (mirror.glass.mesh as QuadMesh).size
			var shown := Vector2((0.5 - px.x) * glass_size.x, (0.5 - px.y) * glass_size.y + mirror.glass.position.y)
			_check(shown.distance_to(want) < 0.03, "the reflection is where it should be, the right way round (%.3f m off)" % shown.distance_to(want))
			_place(p, mirror.to_global(Vector3(0.0, 0.0, -2.0)), 0.0, 0.0)],
		[0.2, func() -> void:
			var mirror := _n("Bay/Mirror") as Mirror
			_check(mirror.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "and not from behind")
			mirror.queue_free()],

		# --- Settings: keys, mouse, video, sound ---------------------------------------------------
		[0.1, func() -> void:
			var st := root.get_node("Settings")
			_check(st.testing(), "a test run leaves the player's settings file alone")
			var menu := main.get_node("UI/SettingsMenu") as SettingsMenu
			main.open_settings()
			_check(menu.visible and menu.bindings.get_child_count() - 1 == st.ACTIONS.size(), "the settings screen lists every action to rebind (%d)" % (menu.bindings.get_child_count() - 1))
			_check(st.keys("[E] grab · hold LMB · [R] turn") == "[E] grab · hold LMB · [R] turn", "with the default keys, prompts read as written")
			var f := InputEventKey.new()
			f.physical_keycode = KEY_F
			st.bind("interact", 0, f)
			_check(st.key("interact") == "F" and st.keys("[E] grab") == "[F] grab", "rebind grab to F, and the prompts say [F] (\"%s\")" % st.keys("[E] grab"))
			var r := InputEventKey.new()
			r.physical_keycode = KEY_R
			st.bind("interact", 0, r)
			_check(st.key("interact") == "R" and st.key("remove") == "F", "taking a key another action has swaps them (grab %s, turn %s)" % [st.key("interact"), st.key("remove")])
			_check(st.keys("[E] use · [R] turn") == "[R] use · [F] turn", "and the prompts swap with them (\"%s\")" % st.keys("[E] use · [R] turn"))
			var hoist_hint: String = st.keys("W/S raise/lower, A/D move")
			_check(hoist_hint == "W/S raise/lower, A/D move", "movement keys in hints follow too (\"%s\")" % hoist_hint)
			st.reset_keys()
			_check(st.key("interact") == "E" and st.key("remove") == "R", "reset puts every key back")
			st.fov = 95.0
			st.master_volume = 0.5
			st.apply()
			_check(is_equal_approx(p.camera.fov, 95.0), "field of view changes your view at once")
			_check(absf(AudioServer.get_bus_volume_db(0) - linear_to_db(0.5)) < 0.1, "the volume slider sets the game's volume")
			_check(AudioServer.get_bus_index("Voice") >= 0 and p2.voice.speaker.bus == &"Voice", "voice chat has its own volume (its own bus)")
			st.fov = 80.0
			st.master_volume = 1.0
			st.apply()
			menu._on_back_pressed()
			_check(not menu.visible, "Back closes it")],

		# --- Proximity chat ------------------------------------------------------------------------
		[0.1, func() -> void:
			var worst := 0.0
			for x: float in [-0.9, -0.3, -0.02, 0.006, 0.2, 0.7]:
				worst = maxf(worst, absf(CrewVoice._from_mulaw(CrewVoice._to_mulaw(x)) - x) / maxf(absf(x), 0.02))
			_check(worst < 0.06, "8 bits a sample keeps a voice within %.1f%%" % (worst * 100.0))
			_check(p.voice._capture == null and not p.voice.mic.playing, "playing solo, the microphone is never opened")
			mark_steps = p.voice.sent
			p.voice.send_samples(_tone(0.0, 4800), 48000.0)
			_check(p.voice.sent == mark_steps, "an open mic sends nothing while you're quiet")
			p.voice.send_samples(_tone(0.3, 4800), 48000.0)
			_check(p.voice.sent >= mark_steps + 4, "and sends while you talk (%d packets of 20 ms)" % (p.voice.sent - mark_steps))
			p.vitals.knocked = true
			mark_steps = p.voice.sent
			p.voice.send_samples(_tone(0.3, 4800), 48000.0)
			_check(p.voice.sent == mark_steps, "passed out, you can't talk")
			p.vitals.knocked = false
			_place(p, Vector3(-3.0, 0.05, -24.0), 0.0, 0.0)
			_place(p2, Vector3(-3.0, 0.05, -26.5), 0.0, 0.0)
			for i in 6:
				p2.voice._voice(_voice_packet(0.3))],
		[0.3, func() -> void:
			p2.voice._voice(_voice_packet(0.3))
			_check(p2.voice.speaking and p2.voice.heard >= 1920 and p2.voice.speaker.playing, "a teammate's voice plays from their head")
			_check(p2.voice.speaker.attenuation_filter_cutoff_hz > 15000.0, "nothing in the way, it's clear")
			_check(p.heavy_sound.duck_db < -5.0, "and your breathing makes room for it (%.0f dB)" % p.heavy_sound.duck_db)
			_check(p2.heavy_sound.max_distance <= p2.teammate_breath_range, "a teammate's breathing only carries %.0f m" % p2.heavy_sound.max_distance)
			# Behind a wall.
			var space := p.get_world_3d().direct_space_state
			for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				var from := p.head.global_position
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 8.0, 1))
				if not hit.is_empty():
					var beyond: Vector3 = hit.position + dir * 1.0
					_place(p2, Vector3(beyond.x, 0.05, beyond.z), 0.0, 0.0)
					break
			for i in 3:
				p2.voice._voice(_voice_packet(0.3))],
		[0.4, func() -> void:
			for i in 30:
				p2.voice._voice(_voice_packet(0.3))
			_check(p2.voice.speaker.attenuation_filter_cutoff_hz < 6000.0, "a wall between you muffles it (%.0f Hz left)" % p2.voice.speaker.attenuation_filter_cutoff_hz)
			p2.vitals.knocked = true
			mark_steps = p2.voice.heard
			p2.voice._voice(_voice_packet(0.3))
			_check(p2.voice.heard == mark_steps, "and someone who passed out is silent")
			p2.vitals.knocked = false],
		[1.2, func() -> void:
			_check(not p2.voice.speaking, "when the packets stop, so does the voice")
			_check(p.heavy_sound.duck_db > -3.0, "and your breathing comes back up (%.0f dB)" % p.heavy_sound.duck_db)],

		# --- Your hand is the one everyone else sees ------------------------------------------
		[0.1, func() -> void:
			var mine: Node = p.hands.arm_r.get_node("Hand")
			var body_hand: Node = p.body.find_child("HandR", true, false)
			_check(mine.scene_file_path == body_hand.scene_file_path and mine.scene_file_path != "", "your first-person hand and your body's are the same hand")
			var palm := mine.get_node("Palm") as MeshInstance3D
			_check(palm.layers == CrewMember.FIRST_PERSON_LAYER, "(yours is only drawn for you)")
			p.select_tool(0)],
		[0.1, func() -> void:
			var palm := p.hands.arm_r.get_node("Hand/Palm") as Node3D
			_check(palm.global_position.distance_to(p.tool_model.global_position) < 0.06, "with its palm on the tool (%.2f m off)" % palm.global_position.distance_to(p.tool_model.global_position))
			_check((p.hands.arm_r.get_node("Hand") as CrewHand).curl > 0.6, "and its fingers closed around it")
			p.toggle_tool(0)],
		[0.6, func() -> void:
			var hand := p.hands.arm_r.get_node("Hand") as CrewHand
			_check(hand.curl < 0.4, "empty, they relax")
			var knuckle := hand.get_node("Middle") as Node3D
			_check(knuckle.rotation.x < 0.8, "(and the joints really move: %.2f rad)" % knuckle.rotation.x)
			p.select_tool(0)],

		# --- Real hands: the thumb's on the right side, and the fingers close ---------------------
		[0.1, func() -> void:
			# Your own right hand, palm away from you, fingers up: the thumb is on your left.
			# Hold your right hand with the fingers up and the palm away: the thumb is on your left.
			# So fingers x palm-facing points to the thumb's side on a right hand, and away on a left.
			var right := p2.body.hand_r
			var thumb_r: Vector3 = (right.get_node("Thumb") as Node3D).global_position - (right.get_node("Palm") as Node3D).global_position
			_check((-right.global_basis.y).cross(-right.global_basis.z).dot(thumb_r) > 0.0, "a right hand is a right hand (the thumb's on the correct side for the palm)")
			var left := p2.body.hand_l
			var thumb_l: Vector3 = (left.get_node("Thumb") as Node3D).global_position - (left.get_node("Palm") as Node3D).global_position
			var wrist_l: Basis = p2.body.wrist_l.global_basis
			_check((-wrist_l.y).cross(-wrist_l.z).dot(thumb_l) < 0.0, "and a left hand a left hand")
			var fwd := -p2.global_basis.z
			_check(((p2.body.hand_r.get_node("Thumb") as Node3D).global_position - (p2.body.hand_r.get_node("Palm") as Node3D).global_position).dot(fwd) > 0.0 and (p2.body.hand_r.global_basis.z).dot(p2.global_basis.x) > 0.7, "hanging, the palm faces the leg and the thumb points forward")],
		[0.1, func() -> void:
			var h := p.hands.arm_r.get_node("Hand") as CrewHand
			mark_f = (h.get_node("Middle/Second") as Node3D).rotation.x
			p.select_tool(0)],
		[0.4, func() -> void:
			var h := p.hands.arm_r.get_node("Hand") as CrewHand
			var tip := h.get_node("Middle/Second/Third") as Node3D
			_check(tip.rotation.x > 0.5 and (h.get_node("Middle/Second") as Node3D).rotation.x > 0.8, "a finger closes at all three joints")
			var thumb_tip := h.get_node("Thumb/Tip/Bone2") as Node3D
			var over := thumb_tip.global_position - p.tool_model.global_position
			_check(over.dot(p.head.global_basis.y) > -0.03, "on a tool, the thumb is on top of the handle (%.3f m)" % over.dot(p.head.global_basis.y))
			var middle_tip := h.get_node("Middle/Second/Third/Bone3") as Node3D
			_check((middle_tip.global_position - p.tool_model.global_position).dot(p.head.global_basis.y) < 0.03, "and the fingers wrap under it")],

		# --- Palms on what you hold -----------------------------------------------------------
		[0.1, func() -> void:
			_req("hold", "")
			p.hands.holding = null
			_place(p, Vector3(-8.0, 0.05, -26.0), 0.0, 0.0)
			var v := _n("Bay/SupportJack1") as Prop
			v.wake()
			v.linear_velocity = Vector3.ZERO
			v.global_transform = Transform3D(Basis(), Vector3(-8.0, 1.1, -27.0))
			_req("hold", "grab", "Bay/SupportJack1", Vector3.ZERO, 1.4)
			p.hands.holding = v],
		[0.8, func() -> void:
			var v := _n("Bay/SupportJack1") as Prop
			_check_palm(p.hands.arm_r.get_node("Hand/Palm"), v, "your right palm is on the surface of what you carry")
			_check_palm(p.hands.arm_l.get_node("Hand/Palm"), v, "and your left")
			_check_palm(p.body.find_child("HandR", true, false).get_node("Palm"), v, "and so is your body's, as others see it")
			var hand := p.hands.arm_r.get_node("Hand") as CrewHand
			_check(p.body.hand_r.curl == hand.curl and hand.curl > 0.2, "the fingers close around the jack's round shaft, on both (%.2f)" % hand.curl)
			mark_f = hand.curl
			_req("hold", "")
			p.hands.holding = null
			_trolley_ahead_of(p, false)],
		[0.5, func() -> void:
			_req("use", "PumpHall/Trolley")],
		[0.3, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			var bar := trolley.handle_bar.global_position
			var palm := p.hands.arm_r.get_node("Hand/Palm") as Node3D
			var off := trolley.to_local(palm.global_position) - trolley.to_local(bar)
			_check(p.pushing() != null and absf(off.x) < 0.04 and off.y > 0.0 and off.y < 0.09, "pushing the trolley, your palms rest on the bar (%.2f above it, %.2f off)" % [off.y, absf(off.x)])
			_check((p.hands.arm_r.get_node("Hand") as CrewHand).curl > 0.5, "with the fingers wrapped over it")
			_req("use", "PumpHall/Trolley")],

		# --- The tool in your hand looks like it --------------------------------------------
		[0.1, func() -> void:
			_req("hold", "")
			p.hands.holding = null
			p.select_tool(0)],
		[0.6, func() -> void:
			_check(p.tool_model.visible and p.tools[0].model.visible and not p.tools[1].model.visible and not p.tool_box.visible, "the wrench shows its own model")
			mark_v = p.tool_model.position
			p.select_tool(1)],
		[0.05, func() -> void:
			_check(p.tool == 1 and p.tools[0].model.visible and not p.tools[1].model.visible, "changing tools, the wrench goes down first")
			_check(p.tool_model.position.y < mark_v.y, "and it's on its way down (%.2f m)" % (p.tool_model.position.y - mark_v.y))],
		[0.6, func() -> void:
			_check(p.tools[1].model.visible and not p.tools[0].model.visible and not p.tool_box.visible, "then the straps come up, with their own model")
			_check(p.tool_model.position.distance_to(mark_v) < 0.03, "right to where you hold them (%.3f m off)" % p.tool_model.position.distance_to(mark_v))
			p.toggle_tool(1)],
		[0.03, func() -> void:
			_check(not p.can_use_tool() and p.tool_model.visible and p.hands.arm_r.visible, "putting it away takes effect at once, and your hand takes it down")],
		[0.6, func() -> void:
			_check(not p.tool_out and not p.tool_model.visible and not p.hands.arm_r.visible, "its number again puts it away: nothing in your hands")
			p.use_primary()
			_check(not p.is_holding_button(), "and with no tool out, LMB does nothing")
			_check(not p.can_use_tool(), "(no tool to use)")
			p.toggle_tool(0)],
		[0.05, func() -> void:
			_check(p.can_use_tool() and p.tool_model.visible and p.tool_model.position.y < mark_v.y - 0.1, "taking one out, it comes up from below (%.2f m to go), ready to use" % (mark_v.y - p.tool_model.position.y))
			var palm := (p.hands.arm_r.get_node("Hand") as Node3D).get_node("Palm") as Node3D
			_check(palm.global_position.distance_to(p.tool_model.global_position) < 0.12, "with your hand on it the whole way (%.2f m off)" % palm.global_position.distance_to(p.tool_model.global_position))
			# Changing your mind halfway doesn't jump.
			mark_f = p.tool_model.position.y
			p.toggle_tool(0)],
		[0.02, func() -> void:
			_check(absf(p.tool_model.position.y - mark_f) < 0.15, "changing your mind halfway, it turns back smoothly (moved %.2f m)" % absf(p.tool_model.position.y - mark_f))
			p.toggle_tool(0)],
		[0.6, func() -> void:
			_check(p.tool_out and p.tool == 0 and p.tool_model.visible and p.hands.arm_r.visible, "a tool's number takes it out")
			_check(p.tools.size() == 2 and p.tools[0].name == &"Wrench" and p.tools[1].name == &"Straps", "this job's tools: the wrench and the straps")
			# With this on, an exported game loses every list set in a scene: the loadout
			# (so all the tools), the mission names, what a tool works on.
			_check(not ProjectSettings.get_setting("editor/export/convert_text_resources_to_binary", true), "exports keep the scenes as text")
			# Physics runs at 60 a second; screens draw up to 240. Without these, whatever you
			# keep in view while moving jumps every few frames and looks blurred.
			_check(ProjectSettings.get_setting("physics/common/physics_interpolation", false), "the world is drawn between physics steps")
			_check(p.camera.top_level and p.camera.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "and your view is placed every drawn frame")
			p.tool = 99
			_check(p.current_tool() == p.tools[1], "a tool number this machine doesn't have (someone on another build) doesn't crash it")],
		[0.6, func() -> void:
			_check(p.hands.shown_tool() == p.tools[1], "their hand shows the last tool instead")
			p.tool = 0],
		[0.6, func() -> void:
			pass],

		# --- Working a tool moves it ---------------------------------------------------------------
		[0.6, func() -> void:
			mark_v = p.tool_model.position
			# Holding the button on a bolt (the owner's side of it; the host's work on the bolt is tested above).
			p._held_button = "primary"],
		[0.12, func() -> void:
			mark_f = p.tool_model.basis.get_euler().z],
		# Half a stroke later (the wrench makes 1.4 a second), it's on the other side.
		[0.36, func() -> void:
			_check(p.working, "holding the wrench on a bolt, you're working it")
			_check(absf(p.tool_model.basis.get_euler().z - mark_f) > 0.1, "and it swings around the bolt (%.2f rad)" % absf(p.tool_model.basis.get_euler().z - mark_f))
			var palm := p.hands.arm_r.get_node("Hand/Palm") as Node3D
			_check(palm.global_position.distance_to(p.tool_model.global_position) < 0.08, "your hand going with it (%.2f m off)" % palm.global_position.distance_to(p.tool_model.global_position))
			p2.tool_out = true
			p2.working = true],
		[0.25, func() -> void:
			_check(p2.tool_model.basis.get_euler().length() > 0.05 or absf(p2.hands._work - 1.0) < 0.01, "a teammate working their wrench swings it too")
			p2.working = false
			p2.tool_out = false
			p._held_button = ""],
		[0.6, func() -> void:
			_check(not p.working and p.tool_model.position.distance_to(mark_v) < 0.03, "let go of the button, it settles back in your hand (%.3f m off, with your breathing's sway)" % p.tool_model.position.distance_to(mark_v))
			p.select_tool(1)],
		[0.6, func() -> void:
			var lever := p.tools[1].work_part
			mark = lever.basis.get_euler()
			p._held_button = "primary"],
		[0.3, func() -> void:
			_check(p.working and p.tools[1].work_part.basis.get_euler().distance_to(mark) > 0.1, "ratcheting the straps pumps the lever")
			p._held_button = ""
			p.select_tool(0)],
		[0.6, func() -> void:
			pass],

		# --- A tool held breathes and bobs; the strap's hook swings ---------------------------------
		[0.1, func() -> void:
			_place(p, Vector3(-3.0, 0.05, -24.0), 0.0, 0.0)
			mark_v = p.tool_model.position
			mark_f = 0.0],
		[0.05, func() -> void:
			mark_f = maxf(mark_f, p.tool_model.position.distance_to(mark_v))],
		[1.5, func() -> void:
			var moved := p.tool_model.position.distance_to(mark_v)
			_check(moved > 0.001 and moved < 0.03, "standing still, the tool moves gently with your breathing (%.1f mm)" % (moved * 1000.0))
			mark_v = p.tool_model.position
			# Somewhere with room to walk: a way with nothing in it for 6 m.
			var space := p.get_world_3d().direct_space_state
			for start: Vector3 in [Vector3(-3.0, 0.05, -24.0), Vector3(-10.0, 0.05, -24.0), Vector3(4.0, 0.05, -12.0)]:
				var free := 0.0
				var found := false
				for yaw: float in [0.0, PI / 2.0, PI, -PI / 2.0]:
					var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
					var clear := true
					for h: float in [0.3, 1.0, 1.6]:
						var q := PhysicsRayQueryParameters3D.create(start + Vector3.UP * h, start + Vector3.UP * h + dir * 6.0, 1 | 4)
						q.exclude = [p.get_rid()]
						if not space.intersect_ray(q).is_empty():
							clear = false
					if clear:
						free = yaw
						found = true
						break
				if found:
					_place(p, start, free, 0.0)
					break
			p.bot_input = Vector2(0, -1)],
		[0.3, func() -> void:
			# Over a few steps: the highest and lowest the tool gets.
			mark = Vector3(INF, -INF, 0.0)
			tick = func() -> void:
				mark = Vector3(minf(mark.x, p.tool_model.position.y), maxf(mark.y, p.tool_model.position.y), 0.0)],
		[0.8, func() -> void:
			tick = Callable()
			_check(mark.y - mark.x > 0.006, "walking, it bobs with your steps (%.1f mm at %.1f m/s)" % [(mark.y - mark.x) * 1000.0, (p.velocity * Vector3(1, 0, 1)).length()])
			p.bot_input = Vector2.ZERO
			_place(p, Vector3(-3.0, 0.05, -24.0), 0.0, 0.0)
			p.select_tool(1)],
		[1.4, func() -> void:
			var hook := p.tools[1].model.get_node("Hook") as Dangle
			_check(hook._angle.length() < 0.05, "the strap's hook hangs still while you do (%.2f rad)" % hook._angle.length())
			p.rotate_y(0.6)],
		[0.05, func() -> void:
			var hook := p.tools[1].model.get_node("Hook") as Dangle
			_check(hook._angle.length() > 0.05, "turn quickly, and the hook swings (%.2f rad)" % hook._angle.length())],
		[1.5, func() -> void:
			var hook := p.tools[1].model.get_node("Hook") as Dangle
			_check(hook._angle.length() < 0.03, "then settles (%.3f rad)" % hook._angle.length())
			p.select_tool(0)],
		[0.6, func() -> void:
			pass],

		# --- Your tool doesn't go into walls --------------------------------------------------------
		[0.1, func() -> void:
			mark_v = p.tool_model.position
			# Find a wall ahead and stand just short of it, facing it.
			_place(p, Vector3(-3.0, 0.05, -24.0), 0.0, 0.0)],
		[0.1, func() -> void:
			var from := p.head.global_position
			for yaw: float in [0.0, PI / 2.0, PI, -PI / 2.0]:
				var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
				var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 12.0, 1))
				if not hit.is_empty():
					var stand: Vector3 = hit.position - dir * 0.45
					_place(p, Vector3(stand.x, 0.05, stand.z), yaw, 0.0)
					break],
		[0.4, func() -> void:
			var tip := p.head.global_transform * (p.tool_model.position + p.hands.tool_tip)
			var into := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p.head.global_position, tip, 1))
			_check(p.tool_model.position.distance_to(mark_v) > 0.1 and into.is_empty(), "up against a wall, your tool draws back instead of going into it (%.2f m)" % p.tool_model.position.distance_to(mark_v))
			var palm := p.hands.arm_r.get_node("Hand/Palm") as Node3D
			_check(palm.global_position.distance_to(p.tool_model.global_position) < 0.08, "your hand still on it")
			_place(p, Vector3(-3.0, 0.05, -24.0), 0.0, 0.0)],
		[0.5, func() -> void:
			_check(p.tool_model.position.distance_to(mark_v) < 0.02, "step back, and it comes back out (%.3f m off)" % p.tool_model.position.distance_to(mark_v))],

		# --- A support jack extends anywhere ---------------------------------------------------
		[0.1, func() -> void:
			var jack := _n("Bay/SupportJack2") as SupportJack
			jack.freeze = false
			jack.linear_velocity = Vector3.ZERO
			jack.angular_velocity = Vector3.ZERO
			# Upright on the hall floor, under the hoist booth's floor (3.3 m up).
			jack.global_transform = Transform3D(Basis(), Vector3(15.8, 0.48, -16.0))
			jack.reset_physics_interpolation()],
		[0.6, func() -> void:
			var jack := _n("Bay/SupportJack2") as SupportJack
			_check(jack.use_prompt(p).contains("extend"), "upright anywhere, a jack offers to extend (\"%s\")" % jack.use_prompt(p))
			jack.use(p, null)],
		[1.0, func() -> void:
			var jack := _n("Bay/SupportJack2") as SupportJack
			var top := jack.global_position + Vector3.UP * (jack.height / 2.0 + jack.ram.scale.y)
			_check(jack.installed and absf(top.y - 3.3) < 0.15, "and its ram runs up until it meets what's above (top at %.2f m, the booth floor at 3.3)" % top.y)
			jack.use(p, null)
			_check(not jack.installed, "[E] retracts it")
			jack.global_transform = jack._home
			jack.freeze = true],

		# --- In your hands: one or two, and what that leaves for tools ------------------------
		[0.1, func() -> void:
			_req("hold", "")
			p.hands.holding = null
			p.select_tool(0)
			var vfd := _n("ControlRoom/VfdModule") as Prop
			var sensor := _n("Pit/Transmitter4") as Prop
			_check(p.hands.both_hands(vfd) and not p.hands.both_hands(sensor), "the VFD module takes two hands, a sensor one")
			_place(p, Vector3(-8.0, 0.05, -26.0), 0.0, 0.0)
			var crate := _n("Bay/SupportJack1") as Prop
			crate.linear_velocity = Vector3.ZERO
			crate.global_transform = Transform3D(Basis(), Vector3(-8.0, 0.6, -27.2))
			_req("hold", "grab", "Bay/SupportJack1", Vector3.ZERO, 1.4)
			p.hands.holding = crate],
		[0.8, func() -> void:
			var held := _n("Bay/SupportJack1") as Prop
			var spot := p.hands._hand_spot()
			_check(held.global_position.distance_to(spot) < 0.15, "what you carry sits in your hands (%.2f m off)" % held.global_position.distance_to(spot))
			_check(p.head.global_position.distance_to(held.global_position) < 1.2, "close to you, not out in front")
			_check(p.hands.arm_l.visible and p.hands.arm_r.visible and not p.tool_model.visible, "both arms are on it and the tool is put away")
			var hud := _n("HUD")
			_check(hud.tool_slots[0].get_child(0).modulate.a < 0.3, "the tool slots go dim")
			p.select_tool(1)
			_check(p.tool == 0, "with both hands full you can't change tools")
			p.use_primary()
			_check(not p.is_holding_button(), "or use one")
			p.bot_input = Vector2(0, 1)],
		[1.0, func() -> void:
			var held := _n("Bay/SupportJack1") as Prop
			var spot := p.hands._hand_spot()
			_check(held.global_position.distance_to(spot) < 0.25, "walking, it stays in your hands (%.2f m off)" % held.global_position.distance_to(spot))
			p.bot_input = Vector2.ZERO
			mark_f = rad_to_deg(held.global_basis.y.angle_to(Vector3.UP))
			p.rotation.y += PI / 2.0],
		[0.6, func() -> void:
			var held := _n("Bay/SupportJack1") as Prop
			var spot := p.hands._hand_spot()
			_check(held.global_position.distance_to(spot) < 0.25, "turning round, it comes with you (%.2f m off)" % held.global_position.distance_to(spot))
			_req("align", "", "", Vector3.ZERO, Hands.Align.UPRIGHT)],
		[1.0, func() -> void:
			var held := _n("Bay/SupportJack1") as Prop
			_check(held.global_basis.y.dot(Vector3.UP) > 0.98, "[R] stands it upright in your hands")
			mark_f = _facing_you(held)
			p.rotation.y += PI / 2.0],
		[1.0, func() -> void:
			var held := _n("Bay/SupportJack1") as Prop
			_check(held.global_basis.y.dot(Vector3.UP) > 0.98, "it stays upright as you turn")
			_check(absf(angle_difference(mark_f, _facing_you(held))) < 0.15, "and turns with you, facing you the same way (%.2f rad off)" % absf(angle_difference(mark_f, _facing_you(held))))
			_req("hold", "")
			p.hands.holding = null],
		[0.5, func() -> void:
			var held := _n("Bay/SupportJack1") as Prop
			_check(held.carriers == 0 and p.tool_model.visible and not p.hands.arm_l.visible, "let go: the tool is back, the left hand out of sight")
			# A sensor takes one hand, but still no tools.
			var sensor := _n("Pit/Transmitter4") as Prop
			sensor.wake()
			sensor.linear_velocity = Vector3.ZERO
			var mt := _n("Pit/Transmitter1Mounting") as Mounting
			# On the pit floor in front of the clamp (it's on the south wall; behind it is outside).
			_place(p, Vector3(mt.global_position.x, -2.95, mt.global_position.z - 1.0), 0.0, 0.0)
			sensor.global_transform = Transform3D(Basis(), p.global_position + Vector3(0.3, 1.2, -0.6))
			_req("hold", "grab", "Pit/Transmitter4", Vector3.ZERO, 1.4)
			p.hands.holding = sensor],
		[0.5, func() -> void:
			var sensor := _n("Pit/Transmitter4") as Prop
			_check(p.hands._prop == sensor and not p.hands.arm_l.visible and not p.tool_model.visible, "a sensor sits in your right hand, the tool put away")
			_check(sensor.global_position.distance_to(p.hands._hand_spot()) < 0.15, "(in that hand, %.2f m off)" % sensor.global_position.distance_to(p.hands._hand_spot()))
			var palm := p.hands.arm_r.get_node("Hand/Palm") as Node3D
			_check((-palm.global_basis.z).normalized().dot(Vector3.UP) > 0.8 and palm.global_position.y < sensor.global_position.y, "it rests on your palm: the hand underneath, palm up")
			_check_palm(palm, sensor, "touching its underside")
			p.select_tool(1)
			_check(p.tool == 0, "carrying even something small, you can't change tools")
			p.use_primary()
			_check(not p.is_holding_button(), "or use one")
			var mt := _n("Pit/Transmitter1Mounting") as Mounting
			for b in mt.bolts:
				if not b.is_out():
					_req("hold", "wrench", "Pit/Transmitter1Mounting/Bolts/%s/Point" % b.name, Vector3(-1, 0, 0))
					break],
		[0.2, func() -> void:
			var sensor := _n("Pit/Transmitter4") as Prop
			_check((p.tools[0] as WrenchTool)._point == null and p.hands._prop == sensor, "the host refuses a wrench too, and you keep hold of the sensor")
			_req("hold", "")
			p.hands.holding = null
			_trolley_ahead_of(p, true)],

		# --- A load forced into a crew member doesn't get shot across the map -----------------
		[0.1, func() -> void:
			_place(p, Vector3(-8.0, 0.05, -27.0), 0.0, 0.0)
			var r := _n("Rubble/Rubble1") as Prop
			r.wake()
			r.linear_velocity = Vector3.ZERO
			r.global_transform = Transform3D(Basis(), Vector3(-8.0, 0.3, -27.0))
			r._safe_position = r.global_position
			mark = r.global_position],
		[0.05, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			mark_steps = 0
			tick = func() -> void:
				if p in r._let_through and r.get_collision_exceptions().has(p):
					mark_steps += 1
			r.linear_velocity = Vector3(300.0, 0.0, 0.0)],
		[0.05, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			tick = Callable()
			_check(r.linear_velocity.length() <= r.max_speed + 1.0 and r.global_position.distance_to(mark) < 3.0, "something launched at 300 m/s is put back (%.1f m away, %.0f m/s)" % [r.global_position.distance_to(mark), r.linear_velocity.length()])
			_check(mark_steps > 0, "and it passes through the crew member it was crushing")
			_check(not p.knocked() and p._stun <= 0.0, "and the blow-up doesn't count as a hit on them")
			_place(p, Vector3(-8.0, 0.05, -20.0), 0.0, 0.0)],
		[0.1, func() -> void:
			var r := _n("Rubble/Rubble1") as Prop
			_check(r._let_through.is_empty() and not r.get_collision_exceptions().has(p), "once they're clear, it's solid to them again")
			_stow_rubble()],

		# --- Badly hurt -------------------------------------------------------------------------
		[0.1, func() -> void:
			fresh = false
			p.vitals.health = 100.0
			_place(p, Vector3(-8.0, 0.05, -26.0), 0.0, 0.0)],
		[0.3, func() -> void:
			_check(not p.heavy_sound.playing and not _n("HUD").faint_blur.visible, "fresh, you breathe quietly and see clearly")
			_check(p.heavy_sound.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED and p2.heavy_sound.attenuation_model != AudioStreamPlayer3D.ATTENUATION_DISABLED, "your own breathing is a plain sound, so its volume works; others hear you in 3D")
			p.bot_input = Vector2(0, 0.3)
			p.bot_sprint = true
			p.vitals.health = 45.0],
		[0.5, func() -> void:
			_check(not p.heavy_sound.playing and not _n("HUD").faint_blur.visible, "hurt, halfway down: still quiet, still clear (health %d, heavy %.1f, knocked %s, stun %.2f)" % [roundi(p.vitals.health), p.vitals.heavy, p.knocked(), p._stun])
			p.vitals.health = 22.0],
		[0.5, func() -> void:
			_check(p.heavy_sound.playing, "lower, heavy breathing starts (%.1f)" % p.vitals.heavy)
			_check(_n("HUD").faint_blur.visible, "and the view starts to blur")
			mark_f = (_n("HUD").faint_blur.material as ShaderMaterial).get_shader_parameter("amount")
			p.vitals.health = 8.0],
		[0.1, func() -> void:
			var now: float = (_n("HUD").faint_blur.material as ShaderMaterial).get_shader_parameter("amount")
			_check(now > mark_f, "the blur grows as you get closer to fainting (%.2f -> %.2f)" % [mark_f, now])
			p.bot_input = Vector2.ZERO
			p.bot_sprint = false
			p.vitals.health = 40.0
			p.vitals._since_hurt = p.vitals.regen_delay],
		[1.6, func() -> void:
			_check(p.vitals.catching_breath > 0.0 and p.catch_breath_sound.playing and p.vitals.heavy == 0.0, "healing, you get your breath back (%.1f)" % p.vitals.catching_breath)
			p.vitals.health = 70.0],
		[1.0, func() -> void:
			_check(p.vitals.catching_breath == 0.0, "and it fades out as your health returns (%d)" % roundi(p.vitals.health))
			fresh = true
			# Centred on the deck again: the jolt needs room to slide it before the handle stops it.
			_trolley_ahead_of(p, true)],

		# --- Ratchet straps ------------------------------------------------------------------
		[1.5, func() -> void:
			mark = _motor_on_deck()
			_jolt_trolley()],
		[0.6, func() -> void:
			var slid := _motor_on_deck().distance_to(mark)
			_check(slid > 0.1, "unstrapped, a sudden jolt slides the motor along the deck (%.2f m, from %s)" % [slid, mark.snapped(Vector3.ONE * 0.01)])
			_trolley_ahead_of(p, true)],
		[1.5, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			p.select_tool(1)
			_aim_at(p, (_n("PumpHall/PumpMotor") as Node3D).global_position)
			p._update_aim()
			_check(p.prompt().contains("hold LMB to strap the load down"), "with the STRAPS, aiming at the load on the trolley offers to strap it down (\"%s\")" % p.prompt())
			_check(not trolley.straps.visible, "(no straps on it yet)")
			_req("hold", "strap", "PumpHall/Trolley")],
		[0.5, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.strapped.is_empty() and trolley.strap_work > 0.3 and trolley.strap_sound.playing, "holding LMB ratchets the straps tight (%.1f s in)" % trolley.strap_work)],
		[0.6, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(_n("PumpHall/PumpMotor") in trolley.strapped, "after a second the motor is strapped down")
			var band := trolley.get_node("Straps/BandA") as MeshInstance3D
			_check(trolley.straps.visible and band.mesh != null and band.mesh.get_aabb().end.y > 1.0, "and the straps show, over the top of the motor")
			_check((p.tools[1] as StrapTool)._trolley == null, "(the hold ends by itself)")
			p._update_aim()
			_check(p.prompt().contains("undo the straps"), "aiming at it again offers to undo them")
			mark = _motor_on_deck()
			_jolt_trolley()],
		[0.6, func() -> void:
			var moved := _motor_on_deck().distance_to(mark)
			_check(moved < 0.02 and _n("PumpHall/PumpMotor") in (_n("PumpHall/Trolley") as Trolley)._joints, "strapped, the same jolt doesn't move it (%.3f m)" % moved)
			_req("hold", "grab", "PumpHall/PumpMotor", Vector3.ZERO, 1.6)],
		[0.5, func() -> void:
			_check(_n("PumpHall/PumpMotor") in (_n("PumpHall/Trolley") as Trolley)._joints, "grabbing a strapped load doesn't pull it free of the trolley")
			_req("hold", "")],
		# Off the map: the reset mustn't drag the other one along through the walls.
		[0.2, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			mark = trolley.global_position
			motor.global_position.y = -21.0],
		[0.3, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(motor.global_position.distance_to(motor._home.origin) < 0.6, "a strapped motor that falls off the map goes back to its start")
			_check(trolley.strapped.is_empty() and trolley.global_position.distance_to(mark) < 0.3, "and the trolley doesn't get dragged after it (moved %.2f m)" % trolley.global_position.distance_to(mark))
			_trolley_ahead_of(p, true)],
		[1.0, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			trolley.work_straps(2.0)
			_check(not trolley.strapped.is_empty(), "(strapped again)")],
		[0.2, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			mark = (_n("PumpHall/PumpMotor") as Node3D).global_position
			trolley.global_position.y = -21.0],
		[0.3, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			var motor := _n("PumpHall/PumpMotor") as Prop
			_check(trolley.global_position.distance_to(trolley._home.origin) < 0.6 and trolley.strapped.is_empty(), "the same for the trolley: it goes back, unstrapped")
			_check(motor.global_position.distance_to(mark) < 1.5, "and the motor stays near where it was (moved %.2f m)" % motor.global_position.distance_to(mark))
			_trolley_ahead_of(p, true)],
		[1.0, func() -> void:
			(_n("PumpHall/Trolley") as Trolley).work_straps(2.0)],
		[0.2, func() -> void:
			_aim_at(p, (_n("PumpHall/PumpMotor") as Node3D).global_position)
			_req("hold", "strap", "PumpHall/Trolley")],
		[1.2, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.strapped.is_empty() and not trolley.straps.visible, "another second of ratcheting undoes the straps")
			p.select_tool(0)
			# The motor out of the way; the operator back in the booth.
			var motor := _n("PumpHall/PumpMotor") as Prop
			trolley.release_cargo(motor)
			motor.linear_velocity = Vector3.ZERO
			motor.global_transform = Transform3D(Basis(), Vector3(1.0, 0.6, -15.0))  # in the hall, clear of the deposit zone
			_place(p, Vector3(14.6, 3.65, -15.0), PI / 2.0, -0.35)
			_req("use", HOIST + "/Pendant/Point")
			_seek_x(6.0)],

		# --- Unhooking a hanging load: it drops -------------------------------------------
		[5.0, func() -> void:
			tick = Callable()
			_drive(Vector3.ZERO)
			# The empty trolley under the hook, its deck lug at the hook.
			var h := _hoist()
			var trolley := _n("PumpHall/Trolley") as Trolley
			var under := h.anchor_position()
			trolley.linear_velocity = Vector3.ZERO
			trolley.angular_velocity = Vector3.ZERO
			trolley.global_transform = Transform3D(Basis(), Vector3(under.x, 0.45, under.z))
			h.length = under.y - (trolley.global_position.y + 0.12)
			_place(p2, Vector3(under.x + 1.2, 0.05, under.z), PI / 2.0, -0.5)],
		[0.3, func() -> void:
			var h := _hoist()
			h.use(p2, h.hook_point)
			_check(h.load_path == "PumpHall/Trolley", "(the hook is on the trolley's deck lug)")
			_drive(Vector3(0, 1, 0))],
		[2.0, func() -> void:
			_drive(Vector3.ZERO)
			mark_f = (_n("PumpHall/Trolley") as Node3D).global_position.y],
		[0.6, func() -> void:
			var h := _hoist()
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.global_position.y > 1.0, "the hoist lifts the trolley off the floor (y=%.2f)" % trolley.global_position.y)
			_check(m._in_reach(p2, h.hook_point) and h.prompt_for(p2, h.hook_point).contains("unhook"), "standing next to it, you can reach the hook")
			h.use(p2, h.hook_point)
			_check(h.load_path == "", "and unhook it while it hangs")],
		[1.2, func() -> void:
			var trolley := _n("PumpHall/Trolley") as Trolley
			_check(trolley.global_position.y < 0.6, "it drops to the floor (from y=%.2f to %.2f)" % [mark_f, trolley.global_position.y])
			_req("use", HOIST + "/Pendant/Point")],

		# --- Station failure ---------------------------------------------------------------
		[0.2, func() -> void:
			mark_f = (_n("Water/StationFlood") as FloodZone).level
			m.clock.elapsed = m.clock.collapse_time - 0.1],
		[1.0, func() -> void:
			_check(m.state == Mission.State.COLLAPSING, "when the clock runs out the station fails")
			_check((_n("Water/StationFlood") as FloodZone).level > mark_f + 0.8, "with a flood surge")],
		[7.5, func() -> void:
			_check(main.results.visible, "then the run ends")
			var txt: String = main.results.text.text
			_check(txt.contains("NOTHING RECOVERED"), "nothing secured: NOTHING RECOVERED")
			_check(txt.contains("station failed") and txt.contains("Rescue fees"), "the crew member still inside costs a rescue fee")],
	]
	var t := 0
	for s in steps:
		t += roundi(s[0] * 60.0)
		s[0] = t


func _check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func _n(path: String) -> Node:
	return m.get_node(path)


func _hoist() -> OverheadHoist:
	return _n(HOIST) as OverheadHoist


## A made-up voice: a 220 Hz tone at loudness `a`, `n` stereo frames at 48 kHz.
func _tone(a: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var v := a * sin(TAU * 220.0 * i / 48000.0)
		out[i] = Vector2(v, v)
	return out


## One 20 ms packet of it, as it arrives over the network.
func _voice_packet(a: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(CrewVoice.PACKET)
	for i in CrewVoice.PACKET:
		out[i] = CrewVoice._to_mulaw(a * sin(TAU * 220.0 * i / CrewVoice.RATE))
	return out


func _req(action: String, a := "", b := "", v := Vector3.ZERO, f := 0.0, w := Vector3.ZERO) -> void:
	m.request(action, a, b, v, f, w)


func _drive(v: Vector3) -> void:
	_req("drive", HOIST, "", v)


## Operator: run the carriage to `target_x` and stop there.
func _seek_x(target_x: float) -> void:
	tick = func() -> void:
		var d := target_x - _hoist().x
		_drive(Vector3(signf(d) if absf(d) > 0.35 else 0.0, 0, 0))


## Operator: hold S, watching the motor, until it sits on the deck and the
## chain has gone slack.
func _lower_until_supported() -> void:
	tick = func() -> void:
		var h := _hoist()
		var motor := _n("PumpHall/PumpMotor") as Prop
		var resting := motor.global_position.y < 1.15 and motor.linear_velocity.length() < 0.2
		_drive(Vector3.ZERO if resting and h.tension < motor.mass * 9.8 * 0.05 else Vector3(0, -1, 0))


func _quiet() -> void:
	# Keep the scripted test deterministic: no random tremors, neither the timed ones
	# nor the one each new phase starts with (its kick goes in a random direction,
	# and it hits whichever check the clock has reached).
	m.tremors.calm_interval = 9999.0
	m.tremors.unstable_interval = 9999.0
	m.tremors._next = 9999.0
	if m.clock.phase_changed.is_connected(m._on_phase_changed):
		m.clock.phase_changed.disconnect(m._on_phase_changed)


func _check_spawn() -> void:
	m = main.mission()
	_check(m != null and m.contract is SalvageContract, "Blackwater Station is the default mission")
	p = m.crew.local_member()
	_check(not p.tool_out and not p.tool_model.visible and not p.hands.arm_r.visible, "you start with empty hands, no tool out")
	p.select_tool(0)
	_check(p != null and p.tools.size() == 2 and p.tools[0] is WrenchTool and p.tools[1] is StrapTool, "the crew gets two tools: the WRENCH and the STRAPS")
	_check(m.contract.briefing().begins_with("THE JOB"), "a short briefing shows at the start, in the bay")
	_check(m.contract.status_text() == "", "no countdown on screen: the station coming apart is the clock")
	var silent := []
	for n in m.find_children("*", "AudioStreamPlayer3D", true, false):
		if (n as AudioStreamPlayer3D).stream == null:
			silent.append(n.name)
	_check(silent.is_empty(), "every sound in the station has a sound file (%s)" % ", ".join(silent))
	_check((_n("DamagedCorridor/CollapseSound") as AudioStreamPlayer3D).stream.resource_path.ends_with("collapse.wav"), "the corridor's collapse plays the collapse sound")
	_quiet()


## Teleport a crew member, facing `yaw` (0 = -Z), head pitched `pitch`.
func _place(c: CrewMember, at: Vector3, yaw: float, pitch: float) -> void:
	c.global_position = at
	c.velocity = Vector3.ZERO
	c.rotation = Vector3(0, yaw, 0)
	c.head.rotation = Vector3(pitch, 0, 0)


## Turn a crew member to look at `at`.
func _aim_at(c: CrewMember, at: Vector3) -> void:
	var d := at - c.head.global_position
	c.rotation.y = atan2(-d.x, -d.z)
	c.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


## Stand the trolley in the bay pointing away from `c`, who stands at its
## handle; with the motor on its deck if `loaded`.
func _trolley_ahead_of(c: CrewMember, loaded: bool) -> void:
	var trolley := _n("PumpHall/Trolley") as Trolley
	var motor := _n("PumpHall/PumpMotor") as Prop
	trolley.release_cargo(motor)
	trolley.linear_velocity = Vector3.ZERO
	trolley.angular_velocity = Vector3.ZERO
	trolley.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-6.0, 0.45, -24.5))
	if loaded:
		motor.linear_velocity = Vector3.ZERO
		motor.angular_velocity = Vector3.ZERO
		motor.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-6.0, 1.05, -24.5))
	_place(c, Vector3(-6.0, 0.05, -22.7), 0.0, -0.75)


## Is this palm touching `what`? A short look out of the palm's inside face.
func _check_palm(palm: Node3D, what: Prop, text: String) -> void:
	var inward := -palm.global_basis.z.normalized()
	var query := PhysicsRayQueryParameters3D.create(palm.global_position - inward * 0.05, palm.global_position + inward * 0.1, what.collision_layer)
	var hit := palm.get_world_3d().direct_space_state.intersect_ray(query)
	var gap: float = palm.global_position.distance_to(hit.position) if not hit.is_empty() else INF
	_check(not hit.is_empty() and hit.collider == what and gap < 0.04, "%s (%.3f m away)" % [text, gap])


## Which way `prop` faces, relative to the player (radians about the vertical).
func _facing_you(prop: Node3D) -> float:
	var x := prop.global_basis.x
	return angle_difference(p.global_rotation.y, atan2(-x.z, x.x))


## Where the motor sits on the trolley's deck (trolley space).
func _motor_on_deck() -> Vector3:
	return (_n("PumpHall/Trolley") as Trolley).to_local((_n("PumpHall/PumpMotor") as Node3D).global_position)


## A crash in miniature: the trolley is shoved to 3 m/s in one step.
func _jolt_trolley() -> void:
	var trolley := _n("PumpHall/Trolley") as Trolley
	trolley.linear_velocity = trolley.global_basis.x * 3.0


## Loose a chunk of ceiling rubble just above `at`, falling at `speed` m/s.
func _drop_rubble(at: Vector3, speed: float) -> void:
	var r := _n("Rubble/Rubble1") as Prop
	r.wake()
	r.global_transform = Transform3D(Basis(), at)
	r.linear_velocity = Vector3.DOWN * speed
	r.angular_velocity = Vector3.ZERO
	r._hit_cooldown = 0.0
	# Already falling: the jump from rest isn't an impact.
	r._last_velocity = r.linear_velocity
	r._velocity_history.fill(r.linear_velocity)


## Put the test's rubble back up in the ceiling, dormant.
func _stow_rubble() -> void:
	var r := _n("Rubble/Rubble1") as Prop
	r.linear_velocity = Vector3.ZERO
	r.angular_velocity = Vector3.ZERO
	r.transform = r._home
	r.dormant = true
	r.freeze = true


## If this crew member's wrench is idle, put it on the next bolt nobody has.
func _unscrew_next(c: CrewMember, path: String) -> void:
	var mt := _n(path) as Mounting
	if mt.released or (c.tools[0] as WrenchTool)._point != null:
		return
	for b in mt.bolts:
		if b.is_out():
			continue
		var taken := false
		for other in m.crew.members():
			taken = taken or (other.tools[0] as WrenchTool)._point == b.point
		if taken:
			continue
		var at := "%s/Bolts/%s/Point" % [path, b.name]
		if c == p:
			_req("hold", "wrench", at, Vector3(-1, 0, 0))
		else:
			c.set_hold("wrench", at, Vector3(-1, 0, 0), 0.0)
		return


func _physics_process(delta: float) -> bool:
	frame += 1
	if fresh and p:
		p.vitals.health = p.vitals.health_max
	for c in walkers:
		if is_instance_valid(c):
			c.global_position += walkers[c] * delta
	for c in wrenchers:
		_unscrew_next(c, wrenchers[c])
	if tick.is_valid():
		tick.call()
	for s in steps:
		if s[0] == frame:
			s[1].call()
	if frame > steps[-1][0] + 5:
		print("\n%s — %d failure(s)" % ["ALL PASSED" if fails == 0 else "FAILED", fails])
		quit(1 if fails else 0)
		return true
	return false
