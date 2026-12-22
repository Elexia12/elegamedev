extends SceneTree
## Plays through Blackwater's systems with bots, on real physics, and checks each one:
##   godot --headless --path . --fixed-fps 60 -s res://tests/station_test.gd [-- --only=name,name] [--seed=N]
## Each check starts a fresh mission, so they can't upset each other.

var main: Node
var m: Mission
var me: Bot
var fails := 0
var count := 0
var only: PackedStringArray = []


func _initialize() -> void:
	seed(1)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--seed="):
			seed(a.trim_prefix("--seed=").to_int())
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run()


func _run() -> void:
	await process_frame
	for t in get_method_list():
		var n: String = t.name
		if not n.begins_with("test_") or not (only.is_empty() or Array(only).any(func(o: String) -> bool: return n.contains(o))):
			continue
		main.start_solo()
		await steps(2)
		m = main.mission()
		m.station.tremor_every = Vector2(9999, 9999)
		m.station._next = 9999.0
		me = Bot.new(m.local_member())
		print("- ", n.trim_prefix("test_"))
		await call(n)
	print("%d checks, %d failed" % [count, fails])
	quit(1 if fails > 0 else 0)


func ok(good: bool, what: String, detail: Variant = "") -> void:
	count += 1
	if not good:
		fails += 1
	print("  %s %s  %s" % ["ok  " if good else "FAIL", what, detail])


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func secs(t: float) -> void:
	await steps(int(t * 60))


func until(what: Callable, limit: float) -> bool:
	for i in int(limit * 60):
		if what.call():
			return true
		await physics_frame
	return false


func item(n: String) -> Prop:
	return m.get_node("Loose/" + n) as Prop


func move(p: Prop, at: Vector3, turn := Basis()) -> void:
	p.freeze = false
	p.mounted = false
	p.global_transform = Transform3D(turn, at)
	p.linear_velocity = Vector3.ZERO
	p.angular_velocity = Vector3.ZERO
	p._calm = 0.6


func mate(at: Vector3) -> Bot:
	m._add_member(90 + m.members().size())
	var c: Crew = m.members().back()
	c.place(at)
	return Bot.new(c)


# ----------------------------------------------------------------------------------------

func test_stands_and_walks() -> void:
	await secs(2)
	ok(me.c.grounded and not me.c.limp, "stands up")
	ok(absf(me.at().y - 1.0) < 0.12, "at standing height", me.at().y)
	ok(me.c.torso.global_basis.y.y > 0.97, "upright", me.c.torso.global_basis.y.y)
	ok(me.c.head.global_position.y > 1.35, "head up", me.c.head.global_position.y)
	ok(me.c.health == 100.0, "unhurt")
	var from := me.at()
	me.look(me.at() + Vector3(-3, 0, 0))
	me.c.in_move = Vector2(0, -1)
	await secs(1.5)
	var d := from.distance_to(me.at())
	ok(d > 3.5 and d < 6.5, "walks", d)
	me.press(Crew.SPRINT)
	await secs(1)
	ok(me.c.torso.linear_velocity.length() > 4.8, "runs", me.c.torso.linear_velocity.length())
	me.stop()
	await secs(1)
	ok(me.c.torso.linear_velocity.length() < 0.3, "stops", me.c.torso.linear_velocity.length())
	me.press(Crew.JUMP)
	var top := 0.0
	for i in 40:
		await physics_frame
		top = maxf(top, me.at().y)
	ok(top > 1.6, "jumps", top)
	await secs(1.5)
	ok(me.c.grounded and not me.c.limp, "lands on its feet")


func test_ragdoll_and_getting_up() -> void:
	await secs(1)
	me.c.torso.apply_central_impulse(Vector3(420, 80, 0))
	await steps(3)
	ok(me.c.limp, "a hard knock makes you limp")
	await secs(1.0)
	ok(me.at().y < 0.75, "you go down", me.at().y)
	var loose := 0.0
	for p in me.c.parts:
		loose = maxf(loose, p.global_position.distance_to(me.at()))
	ok(loose < 1.3, "still in one piece", loose)
	await secs(5)
	ok(me.c.grounded and me.at().y > 0.88 and me.c.torso.global_basis.y.y > 0.95, "you get up", me.at().y)
	me.press(Crew.LIMP)
	await secs(1.2)
	ok(me.at().y < 0.7, "you can go limp on purpose", me.at().y)
	me.stop()
	await secs(2.5)
	ok(me.at().y > 0.88, "and get up again", me.at().y)
	var w := me.c.health
	me.c.place(Vector3(-6, 5.0, 27))
	await secs(1.2)
	me.c._no_hurt = 0.0
	ok(me.c.health < w or me.c.limp, "a 5 m fall floors you", me.c.health)


func test_hands() -> void:
	var g := item("Gauge1")
	me.c.place(Vector3(-8, 0.05, 40))
	await secs(1)
	move(g, me.at() + Vector3(0, -0.2, -1.2))
	await secs(1)
	me.look(g.global_position)
	me.press(Crew.GRAB_R)
	await secs(1)
	ok(me.c.held(Crew.RIGHT) == g, "picks up a gauge")
	me.look(me.at() + Vector3(0, 0.4, -3))
	await secs(1)
	ok(g.global_position.y > 0.9, "holds it up", g.global_position.y)
	me.c.in_move = Vector2(0, -1)
	await secs(1)
	ok(g.global_position.distance_to(me.at()) < 1.2, "carries it", g.global_position.distance_to(me.at()))
	me.c.in_move = Vector2.ZERO
	me.press(Crew.SHOVE)
	await steps(5)
	ok(g.linear_velocity.length() > 5.0, "throws it", g.linear_velocity.length())
	me.stop()
	# Crates are heavier: both hands.
	var c := item("Crate1")
	move(c, me.at() + Vector3(0, -0.5, -1.3))
	await secs(1)
	me.look(c.global_position)
	me.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.5)
	me.look(me.at() + Vector3(0, 0.3, -3))
	await secs(1.5)
	ok(c.global_position.y > 0.6, "lifts a crate", c.global_position.y)
	ok(me.c.grounded and not me.c.limp, "without falling over")
	me.stop()
	await secs(1)
	# The motor is too much for one.
	var big := item("Motor")
	move(big, me.at() + Vector3(0, -0.3, -1.5))
	await secs(1.5)
	var y := big.global_position.y
	me.look(big.global_position + Vector3.UP * 0.2)
	me.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.3)
	me.look(me.at() + Vector3(0, 1.5, -2))
	await secs(1.5)
	ok(big.global_position.y < y + 0.25, "can't lift Big Bertha alone", big.global_position.y - y)
	ok(big.linear_velocity.length() < 1.5 and me.c.torso.linear_velocity.length() < 1.5, "and nothing shakes", [big.linear_velocity.length(), me.c.torso.linear_velocity.length()])


func test_four_lift_the_motor() -> void:
	var big := item("Motor")
	move(big, Vector3(-6, 0.6, 28))
	await secs(1)
	var team := [me, mate(Vector3(-7.3, 0.05, 28)), mate(Vector3(-4.7, 0.05, 28)), mate(Vector3(-6, 0.05, 26.7))]
	me.c.place(Vector3(-6, 0.05, 29.3))
	await secs(1.5)
	var y := big.global_position.y
	for b in team:
		b.look(big.global_position + Vector3.UP * 0.2)
		b.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.4)
	for b in team:
		b.c.in_pitch = 0.35
	await secs(2)
	ok(big.global_position.y > y + 0.2, "four people lift it", big.global_position.y - y)
	for b in team:
		b.stop()


func test_shove_and_revive() -> void:
	var b := mate(Vector3(-6, 0.05, 27))
	me.c.place(Vector3(-6, 0.05, 28.2))
	await secs(1.5)
	me.look(b.at())
	me.press(Crew.SHOVE)
	await steps(4)
	me.stop()
	ok(b.c.limp and b.c.torso.linear_velocity.length() > 2.0, "a shove floors a teammate", b.c.torso.linear_velocity.length())
	await secs(4)
	ok(not b.c.limp, "they get up")
	b.c.hurt(200)
	await secs(1.5)
	ok(b.c.down, "knocked out")
	me.look(b.at())
	await until(func() -> bool: me.look(b.at()); return me.walk(b.at(), 1.1), 4)
	me.press(Crew.USE)
	await until(func() -> bool: me.look(b.at()); return not b.c.down, 4)
	ok(not b.c.down, "slapped awake")
	me.stop()
	b.c.knock(4)
	await secs(1)
	var from := b.at()
	me.look(b.at())
	me.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.4)
	me.c.in_move = Vector2(0, 1)
	await secs(2)
	ok(from.distance_to(b.at()) > 1.5, "a limp teammate can be dragged", from.distance_to(b.at()))


func test_wrench_and_rip() -> void:
	var w := item("Wrench")
	me.c.place(Vector3(-11.6, 3.05, -5))
	await secs(1)
	var brain := item("Brain")
	ok(brain.mounted, "the Brain starts bolted down")
	move(w, me.at() + Vector3(-0.2, 0.1, 0.9))
	me.look(w.global_position)
	await steps(4)
	me.look(w.global_position)
	me.press(Crew.GRAB_R)
	await secs(0.6)
	ok(me.c.held(Crew.RIGHT) == w, "takes the wrench")
	me.look(brain.global_position)
	await secs(0.3)
	me.press(Crew.USE)
	await secs(3.5)
	ok(not brain.mounted and brain.condition > 0.99, "unbolts it undamaged", brain.condition)
	me.stop()


func test_crane_lifts_motor() -> void:
	var big := item("Motor")
	var hook := m.get_node("Machines/Crane/CraneHook") as Hook
	var hoist := m.get_node("Machines/Crane/Boom/Hoist") as Cable
	big.come_loose(false)
	await secs(1)
	for i in 240:
		hoist.reel(-1, 1.0 / 60.0)
		await physics_frame
	hook.latch(big, big.global_position + Vector3(-0.2, 0.55, 0))
	var y := big.global_position.y
	for i in 60 * 8:
		hoist.reel(1, 1.0 / 60.0)
		await physics_frame
	ok(big.global_position.y > y + 2.8, "the crane hoists the motor out", big.global_position.y - y)
	ok(hook.on, "the cable holds")
	ok(big.linear_velocity.length() < 2.0, "without wild swinging", big.linear_velocity.length())
	# Push the capstan.
	me.c.place(Vector3(-0.7, 0.05, -2.3))
	await secs(1)
	var boom := m.get_node("Machines/Crane/Boom") as Swivel
	var from := boom.angle
	me.look(boom.to_global(Vector3(-1.1, -3.2, 0)))
	me.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.5)
	for i in 60 * 5:
		var arm := boom.to_global(Vector3(-1.3, -3.2, 0)) - boom.global_position
		var way := Vector3(arm.z, 0, -arm.x).normalized()
		me.walk(me.at() - way * 2.0)
		await physics_frame
	ok(absf(boom.angle - from) > 0.35, "one person can swing it round", boom.angle - from)
	me.stop()


func test_winch() -> void:
	var big := item("Motor")
	var w := item("Winch") as Winch
	var hook := item("WinchHook") as Hook
	move(big, Vector3(-8, 0.6, 28))
	move(w, Vector3(-8, 0.4, 35))
	move(hook, Vector3(-8, 0.3, 34))
	await secs(1.5)
	ok(w.freeze, "the winch clamps itself down")
	hook.latch(big, big.global_position + Vector3(0, 0, 0.44))
	w.cable.length = 7.0
	for i in 60 * 5:
		w.cable.reel(1, 1.0 / 60.0)
		await physics_frame
	ok(big.global_position.z > 30.5, "it drags the motor along the ground", big.global_position.z)
	ok(big.condition > 0.8, "in one piece", big.condition)
	hook.unlatch()


func test_deck_fails_and_jack_holds() -> void:
	var d := m.get_node("Causeway/Deck2") as Deck
	var big := item("Motor")
	me.c.place(d.global_position + Vector3.UP * 0.2)
	await secs(3)
	ok(d.state == Deck.STABLE, "holds one person", d.strain)
	var j := item("Jack1") as Jack
	move(j, d.global_position + Vector3(0, -2.0, 0))
	await secs(1)
	j._extend()
	await secs(0.5)
	ok(j.braced and j.holding == d, "a jack braces it from the lake bed")
	move(big, d.global_position + Vector3(0, 0.6, 0))
	me.c.place(Vector3(-6, 0.05, 27))
	await secs(8)
	ok(d.state != Deck.FAILED, "braced, it takes the motor", d.strain)
	move(big, Vector3(-8, 0.6, 30))
	j.retract()
	await secs(1)
	move(big, d.global_position + Vector3(0, 0.6, 0))
	move(item("Cart"), d.global_position + Vector3(0, 0.5, 1.0))
	me.c.place(d.global_position + Vector3(-1.2, 0.3, 0))
	mate(d.global_position + Vector3(1.2, 0.3, 0))
	await secs(14)
	ok(d.state == Deck.FAILED, "unbraced and overloaded, it goes", [d.state, d.strain])


func test_gate() -> void:
	var gate := m.get_node("Machines/Gate") as Gate
	var pm := m.get_node("Machines/PressureMain") as PressureMain
	pm.gate_valve.angle = pm.gate_valve.max_angle
	pm.vent_valve.angle = 0.0
	await secs(6)
	ok(gate.height > 2.3, "pressure raises the gate", gate.height)
	pm.vent_valve.angle = pm.vent_valve.max_angle
	pm.drain_valve.angle = pm.drain_valve.max_angle
	await secs(8)
	ok(gate.height < 0.3, "sharing it three ways, it comes down", gate.height)
	pm.vent_valve.angle = 0.0
	pm.drain_valve.angle = 0.0
	await secs(6)
	var c := item("Crate1")
	move(c, Vector3(-6, 0.4, 5.5))
	pm.gate_valve.angle = 0.0
	await secs(5)
	ok(gate.height > 0.5 and gate.height < 0.95, "it rests on a crate", gate.height)
	move(c, Vector3(5, 0.5, 6))
	await secs(3)
	ok(gate.height < 0.1, "and drops when it's gone", gate.height)
	me.c.place(Vector3(-4.7, 0.05, 5.0))
	var b := mate(Vector3(-4.7, 0.05, 6.0))
	await secs(1.2)
	for q in [me, b]:
		q.look(Vector3(-5.8, 0.5, q.at().z))
		q.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.4)
	for q in [me, b]:
		q.c.in_pitch = 0.5
	await secs(2)
	ok(gate.height > 0.4, "two people can lift it", gate.height)


func test_pressure_bursts() -> void:
	var pm := m.get_node("Machines/PressureMain") as PressureMain
	pm.patience = 3.0
	pm.vent_valve.angle = 0.0
	await secs(4)
	ok(pm.burst, "everything shut, the main bursts")
	ok(pm.pit.burst, "and floods the pit")


func test_valve_by_hand() -> void:
	var v := (m.get_node("Machines/PressureMain") as PressureMain).drain_valve
	me.c.place(Vector3(-10, 0.05, -8.2))
	await secs(1)
	me.look(v.global_position)
	me.press(Crew.USE)
	await secs(4)
	ok(v.opening > 0.9, "[E] cranks a valve open", v.opening)
	me.stop()
	me.press(Crew.BACK)
	await secs(4)
	ok(v.opening < 0.1, "[R] shuts it", v.opening)
	me.stop()
	v.angle = 4.0
	var was := v.angle
	me.look(v.to_global(Vector3(0.3, 0, 0)))
	me.press(Crew.GRAB_R)
	await secs(0.3)
	me.look(v.to_global(Vector3(0.0, 0.9, 0)))
	await secs(1)
	ok(absf(v.angle - was) > 0.15, "hauling on the rim turns it too", v.angle - was)


func test_water() -> void:
	var duck := item("Duck")
	move(duck, Vector3(-8, 0, 15))
	var g := item("Gauge1")
	move(g, Vector3(-9.5, 0, 15))
	await secs(5)
	ok(absf(duck.global_position.y + 0.9) < 0.6, "the duck floats", duck.global_position.y)
	ok(g.global_position.y < -2.0, "a gauge sinks", g.global_position.y)
	me.c.place(Vector3(-11, -1.4, 15))
	await secs(4)
	ok(me.c.head.global_position.y > -1.0 and me.c.health > 99.0, "you float with your head up", me.c.head.global_position.y)
	me.look(me.at() + Vector3(-5, 0, 0))
	me.c.in_move = Vector2(0, -1)
	var x := me.at().x
	await secs(3)
	ok(me.at().x < x - 2.0, "and swim", me.at().x - x)
	me.stop()
	var p := m.get_node("Causeway/Pontoon") as Prop
	ok(p.global_position.y > -1.1 and p.global_basis.y.y > 0.98, "the raft floats level", p.global_position.y)
	move(item("Cart"), p.global_position + Vector3(0, 0.7, 0))
	move(item("Motor"), p.global_position + Vector3(0, 1.4, 0))
	await secs(6)
	ok(p.global_basis.y.y > 0.9 and item("Motor").global_position.y > p.global_position.y, "and carries the cart and motor", [p.global_basis.y.y, p.global_position.y])


func test_cart() -> void:
	var cart := item("Cart") as Cart
	var big := item("Motor")
	move(cart, Vector3(-8, 0.4, 36))
	await secs(1)
	move(big, Vector3(-8, 1.0, 36))
	await secs(1.5)
	ok(big.global_position.y > 0.6 and Vector2(big.global_position.x + 8, big.global_position.z - 36).length() < 0.4, "the motor sits on the cart", big.global_position)
	me.c.place(Vector3(-8, 0.05, 37.9))
	await secs(1)
	me.look(cart.to_global(Vector3(0.1, 0.85, 0.98)))
	me.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.4)
	me.look(me.at() + Vector3(0, 0, -4))
	me.c.in_move = Vector2(0, -1)
	await secs(4)
	ok(cart.global_position.z < 32.0, "one person pushes it, loaded", cart.global_position.z)
	ok(big.global_position.distance_to(cart.global_position) < 1.0, "and it stays on", big.global_position.distance_to(cart.global_position))
	ok(absf(cart.global_position.x + 8) < 1.2, "roughly straight", cart.global_position.x + 8)
	me.stop()


func test_haul_it_home() -> void:
	# A loaded cart, pushed by one: over the causeway at a run, then up into the truck with help.
	var cart := item("Cart") as Cart
	var big := item("Motor")
	var round_ := Basis(Vector3.UP, PI)
	move(cart, Vector3(0, 0.35, 10.2), round_)
	await secs(0.7)
	move(big, Vector3(0, 0.95, 10.2), round_)
	me.c.place(Vector3(0, 0.05, 8.3))
	await secs(1.2)
	me.look(cart.to_global(Vector3(0, 0.85, 0.98)))
	me.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.4)
	me.look(me.at() + Vector3(0, 0, 4))
	me.c.in_move = Vector2(0, -1)
	await until(func() -> bool: return cart.global_position.z > 24.6 or cart.global_position.y < -0.5, 14)
	ok(cart.global_position.z > 24.0 and cart.global_position.y > 0.1, "a loaded cart gets across if you keep moving", cart.global_position)
	ok(big.global_position.y > 0.5, "with the motor on it", big.global_position)
	me.stop()
	await secs(1)
	var b := mate(Vector3(-0.3, 0.05, 22.5))
	move(cart, Vector3(0, 0.35, 24.6), round_)
	await secs(0.5)
	move(big, Vector3(0, 0.95, 24.6), round_)
	me.c.place(Vector3(0.35, 0.05, 22.6))
	b.c.place(Vector3(-0.35, 0.05, 22.6))
	await secs(1.2)
	for q in [me, b]:
		q.look(cart.to_global(Vector3(0.3 if q == b else -0.3, 0.85, 0.98)))
		q.press(Crew.GRAB_L | Crew.GRAB_R)
	await secs(0.4)
	for q in [me, b]:
		q.c.in_yaw = PI
		q.c.in_pitch = 0.0
		q.c.in_move = Vector2(0, -1)
	await until(func() -> bool: return m.truck.in_bed(big.global_position), 14)
	ok(m.truck.in_bed(big.global_position), "two people push it up into the truck", [cart.global_position, big.global_position, me.at()])


func test_lean() -> void:
	var cart := item("Cart") as Cart
	move(cart, Vector3(-2, 0.4, 0), Basis(Vector3.UP, PI / 2.0))
	move(item("Motor"), Vector3(-2, 1.0, 0), Basis(Vector3.UP, PI / 2.0))
	me.c.place(Vector3(1.0, 0.05, 5))
	await secs(1.5)
	m.station._lean_to = Vector2(tan(deg_to_rad(7.5)), 0)
	var from := cart.global_position
	await secs(5)
	ok(from.distance_to(cart.global_position) > 1.0, "a loaded cart rolls away when the station leans", from.distance_to(cart.global_position))
	ok(me.c.up.angle_to(Vector3.UP) > deg_to_rad(6), "you stand with the lean", rad_to_deg(me.c.up.angle_to(Vector3.UP)))
	ok(me.c.grounded and not me.c.limp, "on your feet")
	m.station.add_trouble(0.5)
	await secs(0.5)
	ok(m.station.stage == 2 and m.station.shake > 0.3, "trouble makes it lurch", m.station.stage)


func test_blaster_and_jack_kick() -> void:
	var b := item("Blaster")
	var crate := item("Crate1")
	me.c.place(Vector3(-8, 0.05, 28))
	await secs(1)
	move(b, me.at() + Vector3(0, 0, -0.9))
	me.look(b.global_position)
	await steps(3)
	me.press(Crew.GRAB_R)
	await secs(0.6)
	ok(me.c.held(Crew.RIGHT) == b, "takes the blaster")
	move(crate, me.at() + Vector3(0, -0.4, -2.6))
	me.look(crate.global_position)
	await secs(0.5)
	var z := crate.global_position.z
	var mine := me.at().z
	me.press(Crew.USE)
	await secs(1.5)
	ok(crate.global_position.z < z - 0.5, "it blows a crate away", crate.global_position.z - z)
	ok(me.at().z > mine - 0.1, "and pushes back", me.at().z - mine)
	me.stop()
	var j := item("Jack1") as Jack
	me.c.place(Vector3(-11, 0.05, 30))
	move(j, Vector3(-11, 0.6, 33))
	await secs(1)
	var c2 := mate(Vector3(-11, 1.2, 33))
	await secs(0.3)
	var top := 0.0
	j._extend()
	for i in 60:
		await physics_frame
		top = maxf(top, c2.at().y)
	ok(top > 2.6, "a jack launches whoever stands on it", top)


func test_getting_paid() -> void:
	var g := item("Gauge1")
	move(g, m.truck.to_global(Vector3(0, 1.3, -1)))
	move(item("Motor"), m.truck.to_global(Vector3(0, 1.5, -0.5)))
	me.c.place(m.truck.to_global(Vector3(-2.6, 0, 1.2)))
	await secs(2)
	ok(m.truck.cargo().size() == 2, "the truck counts what's in it", m.truck.cargo().size())
	var horn := m.get_node("Shore/Truck/Horn") as Node3D
	me.look(horn.global_position)
	me.press(Crew.USE)
	await secs(1.5)
	ok(m.truck.leaving > 0.0, "the horn calls time", m.truck.leaving)
	me.stop()
	me.c.place(m.truck.to_global(Vector3(-0.6, 0.85, -2)))
	await until(func() -> bool: return m.over, 25)
	ok(m.over, "it drives off")
	ok(m.truck.global_position.z > 50, "for real", m.truck.global_position.z)
	var r := m.results()
	ok(r.outcome == "SUCCESSFUL RECOVERY", "with the motor aboard", [r.outcome, r.value_text, r.notes])
	ok(main.results.visible, "and shows the results")


func test_sinking_ends_it() -> void:
	m.started = true
	m.station.instability = 0.995
	m.station.minutes = 0.5
	await until(func() -> bool: return m.sinking, 5)
	ok(m.sinking and m.truck.leaving > 0.0, "when it goes down, the truck gets ready to go")
