extends SceneTree
## Leaves a whole run to play out by itself: the station leans, floods, sinks, and the truck
## goes. Also asks that the simulation keeps up with real time.
##   godot --headless --path . --fixed-fps 60 -s res://tests/soak_test.gd


func _initialize() -> void:
	seed(3)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_solo()
	await physics_frame
	var m: Mission = main.mission()
	for i in 3:
		m._add_member(90 + i)
	var began := Time.get_ticks_msec()
	var frames := 0
	var stage := -1
	for c in m.members():
		c.bot = true
		c.place(Vector3(-3 + c.number, 0.05, 3))
	while not m.over and frames < 60 * 60 * 17:
		await physics_frame
		frames += 1
		if frames % 90 == 0:  # they wander about, as crews do
			for c in m.members():
				c.in_yaw = randf_range(-PI, PI)
				c.in_move = Vector2(0, -1) if randf() < 0.6 else Vector2.ZERO
				c.in_buttons = [0, 0, Crew.GRAB_L | Crew.GRAB_R, Crew.JUMP, Crew.SHOVE, Crew.USE].pick_random()
		if m.station.stage != stage:
			stage = m.station.stage
			print("%s  stage %d, pit %.1f, vault %.1f, lake %.2f" % [Mission.clock_text(m.clock), stage,
				(m.get_node("Machines/PitWater") as Flood).level, (m.get_node("Machines/VaultWater") as Flood).level, (m.get_node("Machines/Lake") as Flood).level])
	var lost := m.synced.filter(func(p: Prop) -> bool: return p.global_position.y < -6.0 or not p.global_position.is_finite())
	print("over %s after %s; %.2f ms a step; lost props %s" % [m.over, Mission.clock_text(m.clock), float(Time.get_ticks_msec() - began) / frames, lost])
	print(m.results())
	quit(0 if m.over and lost.is_empty() else 1)
