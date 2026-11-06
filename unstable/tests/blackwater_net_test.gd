extends SceneTree
## Two-process network test for Blackwater Station over ENet on localhost.
## Run the host first:
##   godot --headless --path . -s res://tests/blackwater_net_test.gd -- --role=host
##   godot --headless --path . -s res://tests/blackwater_net_test.gd -- --role=client
## The client unbolts the VFD module with its wrench, bolt by bolt, takes the hoist pendant
## and drives the carriage, then lets go. The host drops the module to damage
## it. Then the client carries the jack (how far it trails its hands is printed:
## the item's position comes from the host), the two lift rubble between them, and
## the host revives the client. Each side prints what it sees so the two views can
## be compared (footstep counts may differ by one: they come from sampled positions).

const RUN_SECONDS := 40.0
const HOIST := "PumpHall/OverheadHoist"

var main: Node
var role := "host"
var t := 0.0
var _done := {}
var _pusher_steps := 0
## Client: the furthest the carried jack got from its hands, per phase.
var _lag := {}
var _lag_phase := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.trim_prefix("--role=")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _once(key: String, at: float) -> bool:
	if t >= at and not _done.has(key):
		_done[key] = true
		return true
	return false


func _process(delta: float) -> bool:
	t += delta
	if _once("start", 0.2):
		if role == "host":
			main.start_host()
		else:
			main.start_join("127.0.0.1")
	var m: Mission = main.mission()
	if m == null:
		return t > RUN_SECONDS
	var me := m.crew.local_member()
	if role == "host" and _once("quiet", 1.0):
		m.tremors._next = 9999.0
	if role == "client" and me:
		if _once("go_vfd", 4.0):
			me.global_position = Vector3(-13.5, 0.05, -14.0)
			me.rotation = Vector3(0, PI / 2.0, 0)
		# One bolt at a time (1 s each), like a player moving the wrench along.
		for i in 4:
			if _once("wrench%d" % i, 4.5 + i * 1.1):
				m.send("hold", "wrench", "ControlRoom/VfdMounting/Bolts/Bolt%d/Point" % (i + 1), Vector3(-1, 0, 0))
				if i == 0:
					print("[client] wrenching the VFD bolts")
		if _once("go_pendant", 9.0):
			m.send("hold", "")
			# Up in the hoist booth, at the console.
			me.global_position = Vector3(14.6, 3.65, -15.0)
			me.rotation = Vector3(0, PI / 2.0, 0)
		if _once("pendant", 9.5):
			m.send("use", HOIST + "/Pendant/Point")
		if _once("drive", 10.0):
			print("[client] operating hoist: ", me.operated_machine() != null)
			m.send("drive", HOIST, "", Vector3(-1, 0, 0))
		if _once("stop", 11.5):
			m.send("drive", HOIST, "", Vector3.ZERO)
		if _once("let_go", 12.5):
			m.send("release_controls")
		if _once("go_trolley", 13.0):
			# Behind the trolley's handle (it faces +X), facing along it.
			me.global_position = Vector3(15.75, 0.05, -8.5)
			me.rotation = Vector3(0, PI / 2.0, 0)
		if _once("take_trolley", 13.5):
			m.send("use", "PumpHall/Trolley")
		if _once("push", 14.0):
			print("[client] pushing the trolley: ", me.pushing() != null)
			me.bot_input = Vector2(0, -1)
		if _once("stop_push", 16.0):
			me.bot_input = Vector2.ZERO
			m.send("use", "PumpHall/Trolley")
	_carrying_and_reviving(m, me, delta)
	# The client's footsteps (it only walks while pushing the trolley): both
	# sides should hear them, though the host only sees a replicated position.
	# Counted until the client leaves (the two clocks don't line up).
	for c: CrewMember in m.crew.members():
		if c.get_multiplayer_authority() != 1:
			_pusher_steps = (c.get_node("Footsteps") as Footsteps).steps
	if role == "host" and _once("drop", 13.0):
		var vfd := m.get_node("ControlRoom/VfdModule") as Prop
		print("[host] VFD loose before the drop: ", not vfd.dormant)
		vfd.global_position = Vector3(-12.0, 2.5, -14.0)
		vfd.linear_velocity = Vector3.ZERO
	# Proximity chat: the client talks (a made-up voice: headless has no microphone).
	if role == "client" and me and t > 38.0 and t < 39.0:
		var n := int(48000.0 * delta)
		var tone := PackedVector2Array()
		tone.resize(n)
		for i in n:
			var v := 0.3 * sin(TAU * 220.0 * (t + float(i) / 48000.0))
			tone[i] = Vector2(v, v)
		me.voice.send_samples(tone, 48000.0)
	# The client gets hurt: the host hears the hit sound, from them.
	if role == "client" and me and _once("hurt", 39.6):
		me.vitals.damage(10.0)
		print("[client] hurt: health ", roundi(me.vitals.health))
	if role == "host" and _once("heard_hurt", 41.9):
		for c in m.crew.members():
			if c != me:
				print("[host] heard the client get hurt: ", c.vitals.hurts > 0 and c._heard_hurts == c.vitals.hurts)
	if role == "client" and me and _once("voice_sent", 39.5):
		print("[client] voice packets sent: ", me.voice.sent > 30)
	if role == "host" and _once("voice_heard", 41.8):
		for c in m.crew.members():
			if c != me:
				print("[host] hears the client talk: ", c.voice.heard > 30 * CrewVoice.PACKET, " (", c.voice.heard / CrewVoice.PACKET, " packets)")
	if t > RUN_SECONDS + (3.0 if role == "host" else 0.0):
		var h := m.get_node(HOIST) as OverheadHoist
		var vfd := m.get_node("ControlRoom/VfdModule") as Prop
		print("[%s] peers=%d crew=%d hoist_x=%.2f operator=%d vfd_loose=%s vfd_condition=%.1f vfd_hits=%d vfd_pos=(%.1f, %.1f, %.1f)" % [
			role, root.multiplayer.get_peers().size(), m.crew.members().size(), h.x, h.operator,
			not vfd.dormant, vfd.condition, vfd.hits, vfd.global_position.x, vfd.global_position.y, vfd.global_position.z])
		var trolley := m.get_node("PumpHall/Trolley") as Trolley
		print("[%s] trolley=(%.1f, %.1f) pushers=%s" % [role, trolley.global_position.x, trolley.global_position.z, trolley.pushers])
		print("[%s] vfd_bumps=%d" % [role, vfd.bumps])
		print("[%s] client's footsteps=%d" % [role, _pusher_steps])
		root.get_node("Net").leave()
		return true
	return false


## The client's clock runs ~2 s behind the host's (started later).
func _carrying_and_reviving(m: Mission, me: CrewMember, delta: float) -> void:
	if me == null:
		return
	var jack := m.get_node("Bay/SupportJack2") as Prop
	var rubble := m.get_node("Rubble/Rubble1") as Prop
	if role == "host":
		if _once("place_jack", 17.5):
			jack.linear_velocity = Vector3.ZERO
			jack.global_transform = Transform3D(Basis(), Vector3(-8.0, 0.6, -27.2))
		if _once("see_carry", 23.0):
			print("[host] the client's jack: carriers=%d y=%.2f" % [jack.carriers, jack.global_position.y])
		if _once("place_rubble", 26.0):
			rubble.wake()
			rubble.linear_velocity = Vector3.ZERO
			rubble.global_transform = Transform3D(Basis(), Vector3(-8.0, 0.4, -27.6))
			# A step from it: at arm's length you can't share a load (Hands.grip_reach).
			me.global_position = Vector3(-7.1, 0.05, -27.6)
			me.rotation = Vector3(0, PI / 2.0, 0)
			me.head.rotation = Vector3.ZERO
		if _once("share", 29.5):
			print("[host] rubble before I help: carriers=%d y=%.2f" % [rubble.carriers, rubble.global_position.y])
			me.hands.grab(rubble, rubble.global_position, 0.9)
		if _once("shared", 32.5):
			print("[host] rubble shared: carriers=%d y=%.2f" % [rubble.carriers, rubble.global_position.y])
			me.hands.release()
		if _once("go_revive", 36.0):
			me.global_position = Vector3(-8.0, 0.05, -24.0)
			me.rotation = Vector3.ZERO
			me.head.rotation = Vector3(-0.6, 0, 0)
		if _once("revive", 37.0):
			print("[host] sees the client down: %s, prompt: \"%s\"" % [_client(m).knocked() if _client(m) else "?", me.prompt()])
			me._interact()
	else:
		if _once("go_carry", 17.0):
			me.global_position = Vector3(-8.0, 0.05, -26.0)
			me.rotation = Vector3.ZERO
			me.head.rotation = Vector3.ZERO
		if _once("carry", 18.0):
			me.hands.grab(jack, jack.global_position, 1.4)
		if _once("lag_standing", 19.5):
			_lag_phase = "standing"
		if _once("lag_walking", 20.5):
			_lag_phase = "walking"
			me.bot_input = Vector2(0, 1)
		if _once("lag_turning", 22.0):
			_lag_phase = "turning"
			me.bot_input = Vector2.ZERO
		if _lag_phase == "turning":
			me.rotation.y += PI / 2.0 * delta
		if _lag_phase != "" and me.hands.holding:
			_lag[_lag_phase] = maxf(_lag.get(_lag_phase, 0.0), jack.global_position.distance_to(me.hands.hand_spot_for(jack)))
		if _once("drop_jack", 23.5):
			print("[client] jack trailing its hands: %s, arms on it: %s, host has it %.2f m from there" % [_lag, me.hands.arm_l.visible, jack._net_pos.distance_to(jack.get_parent().to_local(me.hands.hand_spot_for(jack)))])
			_lag_phase = ""
			me.hands.release()
		if _once("go_rubble", 24.5):
			me.global_position = Vector3(-8.0, 0.05, -26.7)
			me.rotation = Vector3.ZERO
		if _once("grab_rubble", 26.0):
			me.hands.grab(rubble, rubble.global_position, 0.9)
		if _once("rubble_shared", 30.0):
			print("[client] rubble shared: carriers=%d y=%.2f" % [rubble.carriers, rubble.global_position.y])
		if _once("rubble_dropped", 32.5):
			print("[client] after the host lets go: carriers=%d y=%.2f" % [rubble.carriers, rubble.global_position.y])
			me.hands.release()
		if _once("pass_out", 33.0):
			me.vitals.knock_out("test")
		if _once("revived", 37.5):
			print("[client] revived by the host: %s (health %d)" % [not me.knocked(), roundi(me.vitals.health)])


func _client(m: Mission) -> CrewMember:
	for c: CrewMember in m.crew.members():
		if c.get_multiplayer_authority() != 1:
			return c
	return null
