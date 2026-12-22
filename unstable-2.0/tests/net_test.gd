extends SceneTree
## Two processes on localhost, host first (real time, so no --fixed-fps):
##   godot --headless --path . -s res://tests/net_test.gd -- --role=host
##   godot --headless --path . -s res://tests/net_test.gd -- --role=client
## The client walks, picks a crate up, throws it, cranks a valve and leaves mid-run while
## holding something. Each side prints what it sees at the same moments; the numbers must agree.

var main: Node
var role := "host"
var t := 0.0
var _done := {}
var _left := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.trim_prefix("--role=")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func once(key: String, at: float) -> bool:
	if t >= at and not _done.has(key):
		_done[key] = true
		return true
	return false


func say(what: String, v: Variant) -> void:
	print("[%s] %s: %s" % [role, what, v])


func _process(delta: float) -> bool:
	if _done.is_empty() and once("start", 0.0):
		if role == "host":
			main.start_host()
		else:
			main.start_join("127.0.0.1")
	var m: Mission = main.mission()
	if role == "client" and _left:
		return true
	if m == null or m.members().size() < 2:
		if role == "host" and _done.has("bye") and once("gone", t):
			say("after they left: crew, crate hands", [m.members().size(), (m.get_node("Loose/Crate1") as Prop).holders])
			return true
		return Time.get_ticks_msec() > 40000
	t += delta
	var client: Crew
	for c in m.members():
		if c.peer_id != 1:
			client = c
	var crate := m.get_node("Loose/Crate1") as Prop
	var valve := (m.get_node("Machines/PressureMain") as PressureMain).drain_valve
	if once("quiet", 0.5):
		m.station._next = 9999.0
		if role == "client":
			client.bot = true
		else:
			client.place(Vector3(-8, 0.05, 32))
			crate.freeze = false
			crate.global_position = Vector3(-8, 0.4, 30.7)
	if role == "client":
		var bot := Bot.new(client)
		if once("grab", 2.5):
			bot.look(crate.global_position)
			bot.press(Crew.GRAB_L | Crew.GRAB_R)
		if once("lift", 3.2):
			client.in_pitch = 0.1
		if once("walk", 4.0):
			client.in_move = Vector2(0, -1)
		if once("halt", 5.0):
			client.in_move = Vector2.ZERO
		if once("throw", 7.0):
			bot.press(Crew.SHOVE)
		if once("drop", 7.5):
			bot.stop()
		if t > 9.5 and t < 12.0:
			bot.look(valve.global_position)
			client.in_buttons = Crew.USE
		if once("stop", 12.0):
			bot.stop()
		if once("grab2", 14.0):
			bot.look(crate.global_position)
			bot.press(Crew.GRAB_L | Crew.GRAB_R)
		if once("quit", 17.0):
			_left = true
			main.leave()
			return true
	else:
		if once("to_valve", 8.5):
			client.place(Vector3(-10, 0.05, -8.3))
		if once("near", 13.0):
			crate.linear_velocity = Vector3.ZERO
			crate.global_position = client.torso.global_position + Vector3(0, -0.5, 1.2)
			crate.global_basis = Basis()
		if once("bye", 16.0):
			say("hands on the crate before they leave", crate.holders)
	if once("s1", 6.0):
		say("crew", m.members().size())
		say("client at", client.torso.global_position.snapped(Vector3.ONE * 0.1))
		say("crate held, at", [client.held(0) == crate, crate.global_position.snapped(Vector3.ONE * 0.1)])
		say("furthest part from torso", snappedf(client.parts.map(func(p: Node3D) -> float: return p.global_position.distance_to(client.torso.global_position)).max(), 0.1))
	if once("s2", 8.2):
		say("crate thrown to", crate.global_position.snapped(Vector3.ONE * 0.1))
	if once("s3", 12.6):
		say("valve open", snappedf(valve.opening, 0.1))
		say("instability, pit level", [snappedf(m.station.instability, 0.01), snappedf((m.get_node("Machines/PitWater") as Flood).level, 0.01)])
	return false
