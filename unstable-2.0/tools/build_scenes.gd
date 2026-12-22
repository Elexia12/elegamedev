extends SceneTree
## Writes the first version of every game scene and material (art/, scenes/crew, scenes/items,
## scenes/station, scenes/ui/hud.tscn):
##   godot --headless --path . -s res://tools/build_scenes.gd
## The scenes are ordinary editor scenes afterwards. RUNNING THIS AGAIN OVERWRITES THEM, so
## once you've edited one by hand, edit it by hand from then on (or change this and re-run).
## Sizes are in metres. North is -Z: the truck is south, the station north of it.

const SFX := "res://audio/sfx/"
var mats := {}
var toon: Shader = load("res://shaders/toon.gdshader")
var ink: Shader = load("res://shaders/outline.gdshader")


func _initialize() -> void:
	for d in ["art", "scenes/crew", "scenes/items", "scenes/station"]:
		DirAccess.make_dir_recursive_absolute("res://" + d)
	_materials()
	_jet()
	_crew()
	_items()
	_hud()
	_station()
	print("built")
	quit()


# --- Helpers ----------------------------------------------------------------------------

func mat(id: String, color: String, o := {}) -> void:
	var m := ShaderMaterial.new()
	m.shader = toon
	m.set_shader_parameter("albedo", Color(color))
	for k in o:
		if k != "ink":
			m.set_shader_parameter(k, o[k])
	if o.get("ink", true):
		m.next_pass = mats["ink"]
	var path := "res://art/%s.tres" % id
	ResourceSaver.save(m, path)
	m.take_over_path(path)
	mats[id] = m


func _materials() -> void:
	var i := ShaderMaterial.new()
	i.shader = ink
	ResourceSaver.save(i, "res://art/ink.tres")
	i.take_over_path("res://art/ink.tres")
	mats["ink"] = i
	# Buildings: patches run across pieces in world space, no outline.
	var w := {"in_world": true, "ink": false, "patches": 0.13, "patch_size": 1.1}
	mat("concrete", "8f8a96", w)
	mat("floor", "6f7480", w)
	mat("wall", "3f8f8c", w)
	mat("wall_low", "2d5f6b", w)
	mat("roof", "39404f", w)
	mat("rust", "a8552f", w)
	mat("planks", "a9794a", w)
	mat("grass", "6da34d", w)
	mat("dirt", "8a6a48", w)
	mat("rock", "5b5a6b", w)
	mat("leaf", "3f8a5a", w)
	mat("road", "4a4a55", w)
	mat("hazard", "f2c230", {"in_world": true, "ink": false, "stripe_width": 0.7})
	mat("paint", "f2ead8", w)
	# Things.
	mat("skin", "e8a87c", {"patches": 0.05})
	mat("vest", "ff8a2a")
	mat("reflect", "f4f1c9", {"glow": Color("f4f1c9"), "glow_power": 0.15})
	mat("hat", "ffcf33", {"shine": 0.6})
	mat("overalls", "3d5a80")
	mat("glove", "f2e3c6")
	mat("boot", "5a3b2e")
	mat("belt", "7a4a2b")
	mat("dark", "2b2b36")
	mat("white", "fbfbf5", {"patches": 0.0, "shine": 0.7, "ink": false})
	mat("black", "15131c", {"patches": 0.0, "shine": 0.8, "ink": false})
	mat("mouth", "7a1f2e", {"patches": 0.0, "ink": false})
	mat("steel", "a9b4c2", {"shine": 0.5})
	mat("yellow", "f5b82e")
	mat("red", "d9483b")
	mat("teal", "2fa39a")
	mat("blue", "3f6fb5")
	mat("gold", "ffc933", {"shine": 1.0, "glow": Color("ffb000"), "glow_power": 0.12})
	mat("wood", "b98550")
	mat("brown", "6b4630")
	mat("lamp", "fff0c2", {"glow": Color("ffe3a0"), "glow_power": 2.4, "ink": false})
	mat("screen", "8dffcf", {"glow": Color("5dffb8"), "glow_power": 1.3, "ink": false})
	mat("siren", "ff4a3a", {"glow": Color("ff3a2a"), "glow_power": 3.0, "ink": false})


## A box with cut corners: catches the light along its edges, so big shapes look chunky.
func chunk(size: Vector3, cut := -1.0) -> ArrayMesh:
	var b := cut if cut >= 0.0 else clampf(minf(size.x, minf(size.y, size.z)) * 0.18, 0.004, 0.07)
	var h := size * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pt := func(s: Vector3, ax: int) -> Vector3:
		var v := Vector3(s.x * (h.x - b), s.y * (h.y - b), s.z * (h.z - b))
		v[ax] = s[ax] * h[ax]
		return v
	var tri := func(p: Vector3, q: Vector3, r: Vector3) -> void:
		var n := (r - p).cross(q - p).normalized()
		if n.dot(p + q + r) < 0.0:
			var t := q
			q = r
			r = t
			n = -n
		for v in [p, q, r]:
			st.set_normal(n)
			st.add_vertex(v)
	var quad := func(p: Vector3, q: Vector3, r: Vector3, s: Vector3) -> void:
		tri.call(p, q, r)
		tri.call(p, r, s)
	for ax in 3:
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		for s in [-1.0, 1.0]:
			var c: Array[Vector3] = []
			for uv in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var sg := Vector3.ZERO
				sg[ax] = s
				sg[u] = uv[0]
				sg[v] = uv[1]
				c.append(pt.call(sg, ax))
			quad.call(c[0], c[1], c[2], c[3])
			for s2 in [-1.0, 1.0]:  # the edge between face ax and face u, running along v
				var a := Vector3.ZERO
				a[ax] = s
				a[u] = s2
				a[v] = -1
				var a2 := a
				a2[v] = 1
				quad.call(pt.call(a, ax), pt.call(a, u), pt.call(a2, u), pt.call(a2, ax))
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var s := Vector3(x, y, z)
				tri.call(pt.call(s, 0), pt.call(s, 1), pt.call(s, 2))
	return st.commit()


func ball(r: float, tall := -1.0) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = tall if tall > 0.0 else r * 2.0
	m.radial_segments = 18
	m.rings = 9
	return m


func dome(r: float, tall: float) -> SphereMesh:
	var m := ball(r, tall)
	m.is_hemisphere = true
	return m


func can(r: float, h: float, r2 := -1.0, sides := 14) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r2 if r2 >= 0.0 else r
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return m


func ring(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 16
	m.ring_segments = 8
	return m


func add(parent: Node, n: Node, id: String, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node:
	n.name = id
	parent.add_child(n)
	if n is Node3D:
		n.position = pos
		n.rotation_degrees = rot
	return n


func mesh(parent: Node, id: String, m: Mesh, material: String, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mats[material]
	add(parent, i, id, pos, rot)
	return i


func shape(parent: Node, id: String, s: Shape3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.shape = s
	add(parent, c, id, pos, rot)
	return c


func bx(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


func cyl(r: float, h: float) -> CylinderShape3D:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	return s


func sph(r: float) -> SphereShape3D:
	var s := SphereShape3D.new()
	s.radius = r
	return s


func cap(r: float, h: float) -> CapsuleShape3D:
	var s := CapsuleShape3D.new()
	s.radius = r
	s.height = h
	return s


## A fixed block of the world: a body, its mesh and a matching shape.
func block(parent: Node, id: String, size: Vector3, pos: Vector3, material: String, rot := Vector3.ZERO, cut := -1.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	add(parent, b, id, pos, rot)
	mesh(b, "Mesh", chunk(size, cut), material)
	shape(b, "Shape", bx(size))
	return b


func group(parent: Node, id: String, pos := Vector3.ZERO, note := "") -> Node3D:
	var n := Node3D.new()
	n.editor_description = note
	return add(parent, n, id, pos) as Node3D


func loop(parent: Node, id: String, file: String, db := 0.0, low := 0.9, high := 1.1, size := 6.0) -> LoopSound:
	var l := LoopSound.new()
	l.stream = load(SFX + file)
	l.full_db = db
	l.pitch_low = low
	l.pitch_high = high
	l.unit_size = size
	return add(parent, l, id) as LoopSound


func noodle(parent: Node, id: String, color: String, cuff: String, r := 1.0) -> MeshInstance3D:
	var m := can(r, 1.0, -1.0, 9)
	m.rings = 14
	var i := MeshInstance3D.new()
	i.mesh = m
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/noodle.gdshader")
	sm.set_shader_parameter("albedo", Color(color))
	sm.set_shader_parameter("cuff", Color(cuff))
	i.material_override = sm
	i.custom_aabb = AABB(Vector3(-15, -15, -15), Vector3(30, 30, 30))
	i.top_level = true
	return add(parent, i, id) as MeshInstance3D


func save(root_node: Node, path: String) -> PackedScene:
	_own(root_node, root_node)
	var p := PackedScene.new()
	p.pack(root_node)
	var err := ResourceSaver.save(p, path)
	if err != OK:
		push_error("could not save %s: %d" % [path, err])
	p.take_over_path(path)
	root_node.free()
	return load(path)


func _own(n: Node, top: Node) -> void:
	for c in n.get_children():
		c.owner = top
		if c.scene_file_path == "":
			_own(c, top)


func put(parent: Node, scene: String, id: String, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := (load("res://scenes/%s.tscn" % scene) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	return add(parent, n, id, pos, rot) as Node3D


# --- The jet ----------------------------------------------------------------------------

func _jet() -> void:
	var j := Jet.new()
	j.name = "Jet"
	j.editor_description = "A blast of air or steam along -Z. Its owner sets `power`."
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.55
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 9.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 10.0
	pm.gravity = Vector3(0, 1.0, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(0.6, 1.0))
	grow.add_point(Vector2(1, 0.0))
	var ct := CurveTexture.new()
	ct.curve = grow
	pm.scale_curve = ct
	p.process_material = pm
	var puff := ball(0.14)
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = mats["white"]
	p.draw_pass_1 = puff
	add(j, p, "Puffs")
	loop(j, "Hiss", "spray_loop.wav", -4.0)
	save(j, "res://scenes/items/jet.tscn")


# --- The crew ---------------------------------------------------------------------------

func part(top: Node3D, id: String, kg: float, inertia: float, pos: Vector3, s: Shape3D, layer: int) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = kg
	b.inertia = Vector3.ONE * inertia  # the same about every axis: see Crew._turn
	b.collision_layer = layer
	b.collision_mask = Phys.SOLID if layer == Phys.CREW else 0
	b.can_sleep = false
	b.linear_damp = 0.05
	b.angular_damp = 0.6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.5
	b.physics_material_override = pm
	add(top, b, id, pos)
	shape(b, "Shape", s)
	return b


func joint(top: Node3D, id: String, a: String, b: String, pos: Vector3, swing: float, twist: float) -> void:
	var j := ConeTwistJoint3D.new()
	j.swing_span = deg_to_rad(swing)
	j.twist_span = deg_to_rad(twist)
	j.node_a = NodePath("../../" + a)
	j.node_b = NodePath("../../" + b)
	add(top.get_node("Joints"), j, id, pos, Vector3(0, 0, 90))  # its axis (X) down the limb


func hinge(top: Node3D, id: String, a: String, b: String, pos: Vector3, low: float, high: float) -> void:
	var j := HingeJoint3D.new()
	j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	j.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(low))
	j.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(high))
	j.node_a = NodePath("../../" + a)
	j.node_b = NodePath("../../" + b)
	add(top.get_node("Joints"), j, id, pos, Vector3(0, 90, 0))  # its axis (Z) across the limb


func _crew() -> void:
	var c := Crew.new()
	c.name = "Crew"
	c.editor_description = "One crew member, an active ragdoll: ten bodies on joints, held up by springs in crew.gd. The origin is at the feet. Looks (noodle limbs, hands, face) follow the bodies.\nDesigned from the sketches by the owner's girlfriend."
	add(c, Node3D.new(), "Joints")
	var torso := part(c, "Torso", 42, 2.2, Vector3(0, 0.95, 0), cap(0.23, 0.66), Phys.CREW)
	mesh(torso, "Belly", ball(0.25, 0.68), "overalls")
	mesh(torso, "Vest", ball(0.268, 0.5), "vest", Vector3(0, 0.07, 0))
	mesh(torso, "Stripe", ring(0.225, 0.28), "reflect", Vector3(0, 0.03, 0))
	mesh(torso, "Belt", ring(0.2, 0.275), "belt", Vector3(0, -0.15, 0))
	mesh(torso, "PouchL", chunk(Vector3(0.1, 0.13, 0.08), 0.02), "belt", Vector3(-0.17, -0.18, -0.19), Vector3(0, 35, 0))
	mesh(torso, "PouchR", chunk(Vector3(0.12, 0.11, 0.08), 0.02), "belt", Vector3(0.16, -0.18, -0.2), Vector3(0, -35, 0))
	mesh(torso, "Buckle", chunk(Vector3(0.08, 0.07, 0.03), 0.01), "yellow", Vector3(0, -0.15, -0.275))
	mesh(torso, "Screwdriver", can(0.018, 0.16), "red", Vector3(0.25, -0.1, 0), Vector3(0, 0, 8))
	var head := part(c, "Head", 5, 0.12, Vector3(0, 1.49, 0), sph(0.23), Phys.CREW)
	mesh(head, "Neck", can(0.08, 0.2), "skin", Vector3(0, -0.24, 0))
	mesh(head, "Skull", ball(0.24, 0.52), "skin")
	var hat := group(head, "Hat", Vector3(0, 0.06, 0.01), "Hard hat: coloured per player at runtime.")
	mesh(hat, "Dome", dome(0.268, 0.25), "hat")
	mesh(hat, "Brim", chunk(Vector3(0.4, 0.035, 0.2), 0.016), "hat", Vector3(0, 0.02, -0.26), Vector3(8, 0, 0))
	mesh(hat, "Ridge", chunk(Vector3(0.09, 0.05, 0.46), 0.02), "reflect", Vector3(0, 0.235, 0.0))
	mesh(hat, "Torch", can(0.05, 0.07), "dark", Vector3(0, 0.13, -0.26), Vector3(75, 0, 0))
	mesh(hat, "Bulb", can(0.036, 0.02), "lamp", Vector3(0, 0.14, -0.3), Vector3(75, 0, 0))
	var beam := SpotLight3D.new()
	beam.light_color = Color("ffe9b8")
	beam.light_energy = 2.2
	beam.spot_range = 13.0
	beam.spot_angle = 32.0
	beam.spot_attenuation = 1.2
	add(hat, beam, "Beam", Vector3(0, 0.12, -0.34), Vector3(-6, 0, 0))
	var face := group(head, "Face", Vector3(0, 0, -0.2))
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var eye := group(face, "Eye" + ("L" if side == 0 else "R"), Vector3(s * 0.095, 0.0, -0.015))
		eye.rotation_degrees.y = -s * 14.0
		mesh(eye, "Goggle", ring(0.066, 0.096), "dark", Vector3.ZERO, Vector3(90, 0, 0))
		mesh(eye, "White", ball(0.08, 0.16), "white", Vector3(0, 0, 0.022))
		mesh(eye, "Pupil", ball(0.028, 0.056), "black", Vector3(0, 0, -0.05)).scale = Vector3(1, 1, 0.5)
		var lid := mesh(eye, "Lid", ball(0.088, 0.176), "skin", Vector3(0, 0, 0.018))
		lid.visible = false
	mesh(face, "Mouth", ball(0.036, 0.072), "mouth", Vector3(0, -0.125, -0.005))
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var l := "L" if side == 0 else "R"
		part(c, "Arm" + l, 2.2, 0.05, Vector3(s * 0.27, 1.0, 0), cap(0.06, 0.3), Phys.LIMBS)
		part(c, "Fore" + l, 2.2, 0.05, Vector3(s * 0.27, 0.7, 0), cap(0.075, 0.34), Phys.LIMBS)
		part(c, "Thigh" + l, 3.4, 0.07, Vector3(s * 0.12, 0.5, 0), cap(0.08, 0.32), Phys.LIMBS)
		var shin := part(c, "Shin" + l, 3.4, 0.07, Vector3(s * 0.12, 0.2, 0), cap(0.09, 0.36), Phys.LIMBS)
		mesh(shin, "Cuff", can(0.115, 0.09), "boot", Vector3(0, -0.02, 0))
		mesh(shin, "Boot", chunk(Vector3(0.19, 0.17, 0.32), 0.05), "boot", Vector3(0, -0.11, -0.06))
		mesh(shin, "Sole", chunk(Vector3(0.21, 0.05, 0.35), 0.015), "dark", Vector3(0, -0.18, -0.06))
		joint(c, "Shoulder" + l, "Torso", "Arm" + l, Vector3(s * 0.27, 1.15, 0), 150, 60)
		hinge(c, "Elbow" + l, "Arm" + l, "Fore" + l, Vector3(s * 0.27, 0.85, 0), -140, 10)
		joint(c, "Hip" + l, "Torso", "Thigh" + l, Vector3(s * 0.12, 0.66, 0), 80, 25)
		hinge(c, "Knee" + l, "Thigh" + l, "Shin" + l, Vector3(s * 0.12, 0.35, 0), -5, 130)
	joint(c, "Neck", "Torso", "Head", Vector3(0, 1.27, 0), 55, 80)
	var looks := CrewLooks.new()
	add(c, looks, "Looks")
	for l in ["L", "R"]:
		noodle(looks, "Arm" + l, "e07a2f", "f2e3c6")
		noodle(looks, "Leg" + l, "3d5a80", "5a3b2e")
		var hand := Node3D.new()
		hand.top_level = true
		add(looks, hand, "Hand" + l)
		mesh(hand, "Cuff", can(0.085, 0.06), "glove", Vector3(0, 0.0, 0))
		mesh(hand, "Palm", ball(0.088, 0.17), "glove", Vector3(0, -0.08, 0))
		for f in 3:
			mesh(hand, "Finger%d" % f, ball(0.036, 0.11), "glove", Vector3((f - 1) * 0.05, -0.17, -0.01))
		mesh(hand, "Thumb", ball(0.034, 0.1), "glove", Vector3(0.09 if l == "L" else -0.09, -0.09, -0.03), Vector3(0, 0, 50 if l == "L" else -50))
	var steps := AudioStreamPlayer3D.new()
	steps.volume_db = -10.0
	add(looks, steps, "Steps")
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.top_level = true
	tag.pixel_size = 0.0035
	tag.outline_size = 14
	add(looks, tag, "Tag")
	var v := CrewVoice.new()
	add(c, v, "Voice")
	var sp := AudioStreamPlayer3D.new()
	sp.bus = "Voice"
	sp.unit_size = 9.0
	sp.max_distance = 80.0
	add(v, sp, "Speaker")
	var mic := AudioStreamPlayer.new()
	mic.stream = AudioStreamMicrophone.new()
	mic.bus = "Mic"
	add(v, mic, "Mic")
	var cam := Camera3D.new()
	cam.top_level = true
	cam.near = 0.04
	cam.far = 260.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add(c, cam, "Camera")
	save(c, "res://scenes/crew/crew.tscn")


# --- Things you can pick up ------------------------------------------------------------------

func prop(p: Prop, id: String, kg: float, note := "") -> Prop:
	p.name = id
	p.mass = kg
	p.editor_description = note
	p.collision_layer = Phys.PROPS
	p.collision_mask = Phys.SOLID
	p.continuous_cd = kg < 10.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.75
	p.physics_material_override = pm
	p.add_to_group("net", true)
	return p


func treasure(id: String, kg: float, title: String, value: int, o := {}) -> Prop:
	var p := prop(Prop.new(), id, kg)
	p.title = title
	p.value = value
	for k in o:
		p.set(k, o[k])
	return p


func done(p: Node, id: String) -> void:
	save(p, "res://scenes/items/%s.tscn" % id)


func _items() -> void:
	# Big Bertha: the job.
	var m := treasure("Motor", 250, "Big Bertha", 2000, {"is_target": true, "toughness": 3.2, "fragility": 5.0, "buoyancy": 0.35,
		"mount_strength": 3000.0, "sound": "heavy_metal", "water_damage": 0.03})
	m.editor_description = "The pump motor the crew came for. 250 kg: four people, a crane, a winch, or ideas."
	m.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	m.center_of_mass = Vector3(0, -0.12, 0)
	mesh(m, "Body", can(0.42, 1.0, -1.0, 16), "teal", Vector3(0, 0.08, 0), Vector3(0, 0, 90))
	for i in 5:
		mesh(m, "Rib%d" % i, can(0.46, 0.05, -1.0, 16), "wall_low", Vector3(-0.36 + i * 0.18, 0.08, 0), Vector3(0, 0, 90))
	mesh(m, "Cap", can(0.36, 0.14, 0.28), "yellow", Vector3(-0.55, 0.08, 0), Vector3(0, 0, 90))
	mesh(m, "Shaft", can(0.07, 0.3), "steel", Vector3(0.62, 0.08, 0), Vector3(0, 0, 90))
	mesh(m, "FootA", chunk(Vector3(0.2, 0.14, 0.95)), "dark", Vector3(-0.3, -0.38, 0))
	mesh(m, "FootB", chunk(Vector3(0.2, 0.14, 0.95)), "dark", Vector3(0.3, -0.38, 0))
	mesh(m, "Box", chunk(Vector3(0.3, 0.18, 0.26)), "yellow", Vector3(0.05, 0.56, 0))
	mesh(m, "Eye", ring(0.05, 0.1), "steel", Vector3(-0.25, 0.58, 0), Vector3(90, 0, 0))
	shape(m, "Shape", cyl(0.44, 1.1), Vector3(-0.03, 0.08, 0), Vector3(0, 0, 90))
	shape(m, "Feet", bx(Vector3(0.8, 0.14, 0.95)), Vector3(0, -0.38, 0))
	done(m, "motor")
	# The Brain.
	var b := treasure("Brain", 26, "The Brain", 1000, {"toughness": 2.2, "fragility": 9.0, "buoyancy": 0.7, "water_damage": 2.0, "mount_strength": 900.0})
	b.editor_description = "The station's drive controller. Fragile, hates water, watches you."
	mesh(b, "Case", chunk(Vector3(0.55, 0.62, 0.4), 0.05), "paint")
	mesh(b, "Face", chunk(Vector3(0.4, 0.26, 0.04), 0.01), "black", Vector3(0, 0.1, -0.2))
	mesh(b, "EyeL", ball(0.05), "screen", Vector3(-0.09, 0.12, -0.21))
	mesh(b, "EyeR", ball(0.05), "screen", Vector3(0.09, 0.12, -0.21))
	mesh(b, "Smile", chunk(Vector3(0.14, 0.025, 0.03), 0.005), "screen", Vector3(0, 0.02, -0.21))
	mesh(b, "Dial", can(0.05, 0.04), "red", Vector3(-0.14, -0.18, -0.21), Vector3(90, 0, 0))
	mesh(b, "Aerial", can(0.012, 0.3), "steel", Vector3(0.2, 0.42, 0.05), Vector3(0, 0, -12))
	mesh(b, "Bobble", ball(0.035), "red", Vector3(0.23, 0.57, 0.05))
	shape(b, "Shape", bx(Vector3(0.55, 0.62, 0.42)))
	done(b, "brain")
	# The Golden Duck.
	var d := treasure("Duck", 75, "Founder's Golden Duck", 1500, {"toughness": 4.0, "fragility": 3.0, "buoyancy": 1.7, "sound": "heavy_metal"})
	d.editor_description = "Solid-ish gold. It floats. Nobody knows why, and it's what the founder would have wanted."
	mesh(d, "Body", ball(0.42, 0.62), "gold", Vector3(0, -0.1, 0.05)).scale = Vector3(0.9, 1, 1.2)
	mesh(d, "Head", ball(0.24), "gold", Vector3(0, 0.36, -0.24))
	mesh(d, "Bill", chunk(Vector3(0.2, 0.07, 0.2), 0.03), "red", Vector3(0, 0.31, -0.5))
	mesh(d, "EyeL", ball(0.045), "black", Vector3(-0.14, 0.43, -0.4))
	mesh(d, "EyeR", ball(0.045), "black", Vector3(0.14, 0.43, -0.4))
	mesh(d, "Tail", can(0.14, 0.24, 0.0), "gold", Vector3(0, 0.12, 0.52), Vector3(50, 0, 0))
	mesh(d, "WingL", ball(0.2, 0.3), "gold", Vector3(-0.36, -0.05, 0.1)).scale = Vector3(0.4, 1, 1.3)
	mesh(d, "WingR", ball(0.2, 0.3), "gold", Vector3(0.36, -0.05, 0.1)).scale = Vector3(0.4, 1, 1.3)
	shape(d, "Shape", bx(Vector3(0.66, 0.52, 0.9)), Vector3(0, -0.13, 0.05))
	shape(d, "HeadShape", sph(0.24), Vector3(0, 0.36, -0.24))
	done(d, "duck")
	# Small and middling salvage.
	var g := treasure("Gauge", 4, "Pressure gauge", 150, {"toughness": 4.5, "fragility": 8.0, "buoyancy": 0.6})
	mesh(g, "Case", can(0.15, 0.1), "yellow", Vector3.ZERO, Vector3(90, 0, 0))
	mesh(g, "Dial", can(0.125, 0.02), "white", Vector3(0, 0, -0.05), Vector3(90, 0, 0))
	mesh(g, "Needle", chunk(Vector3(0.015, 0.1, 0.012), 0.002), "red", Vector3(0.02, 0.03, -0.065), Vector3(0, 0, -30))
	mesh(g, "Stem", can(0.04, 0.16), "steel", Vector3(0, -0.2, 0))
	shape(g, "Shape", bx(Vector3(0.28, 0.38, 0.12)), Vector3(0, -0.05, 0))
	done(g, "gauge")
	var k := treasure("Coffee", 34, "Coffee machine", 300, {"toughness": 3.0, "fragility": 6.0, "buoyancy": 0.9, "sound": "crate"})
	mesh(k, "Case", chunk(Vector3(0.5, 0.75, 0.45), 0.05), "red")
	mesh(k, "Niche", chunk(Vector3(0.34, 0.26, 0.06), 0.01), "black", Vector3(0, -0.12, -0.22))
	mesh(k, "Cup", can(0.05, 0.1, 0.065), "white", Vector3(0, -0.18, -0.26))
	mesh(k, "Light", ball(0.03), "screen", Vector3(0.14, 0.2, -0.23))
	mesh(k, "Plate", chunk(Vector3(0.3, 0.1, 0.03), 0.01), "steel", Vector3(-0.05, 0.2, -0.22))
	shape(k, "Shape", bx(Vector3(0.5, 0.75, 0.45)))
	done(k, "coffee")
	var e := treasure("Portrait", 9, "Employee of the Month", 250, {"toughness": 3.5, "fragility": 9.0, "buoyancy": 1.5, "sound": "crate"})
	mesh(e, "Frame", chunk(Vector3(0.7, 0.9, 0.07), 0.025), "gold")
	mesh(e, "Canvas", chunk(Vector3(0.56, 0.76, 0.02), 0.004), "teal", Vector3(0, 0, -0.035))
	mesh(e, "Sitter", ball(0.17, 0.4), "skin", Vector3(0, 0.02, -0.04)).scale = Vector3(1, 1, 0.15)
	mesh(e, "Hat", dome(0.18, 0.15), "red", Vector3(0, 0.13, -0.045)).scale = Vector3(1, 1, 0.2)
	mesh(e, "EyeL", ball(0.035), "black", Vector3(-0.06, 0.06, -0.068)).scale = Vector3(1, 1, 0.3)
	mesh(e, "EyeR", ball(0.05), "black", Vector3(0.07, 0.07, -0.068)).scale = Vector3(1, 1, 0.3)
	mesh(e, "Smirk", chunk(Vector3(0.12, 0.02, 0.01), 0.002), "mouth", Vector3(0.01, -0.07, -0.072), Vector3(0, 0, 10))
	shape(e, "Shape", bx(Vector3(0.7, 0.9, 0.08)))
	done(e, "portrait")
	# Junk.
	var cr := prop(Prop.new(), "Crate", 22)
	cr.buoyancy = 1.8
	cr.sound = "crate"
	mesh(cr, "Box", chunk(Vector3(0.7, 0.7, 0.7), 0.05), "wood")
	mesh(cr, "BandA", chunk(Vector3(0.74, 0.1, 0.74), 0.02), "brown", Vector3(0, 0.22, 0))
	mesh(cr, "BandB", chunk(Vector3(0.74, 0.1, 0.74), 0.02), "brown", Vector3(0, -0.22, 0))
	shape(cr, "Shape", bx(Vector3(0.72, 0.7, 0.72)))
	done(cr, "crate")
	var ba := prop(Prop.new(), "Barrel", 18)
	ba.buoyancy = 2.6
	ba.sound = "heavy_metal"
	mesh(ba, "Drum", can(0.3, 0.88), "blue")
	mesh(ba, "RimA", can(0.32, 0.05), "steel", Vector3(0, 0.2, 0))
	mesh(ba, "RimB", can(0.32, 0.05), "steel", Vector3(0, -0.2, 0))
	shape(ba, "Shape", cyl(0.31, 0.88))
	done(ba, "barrel")
	var ru := prop(Prop.new(), "Rubble", 32)
	ru.sound = "concrete"
	ru.buoyancy = 0.4
	ru.freeze = true
	ru.add_to_group("rubble", true)
	ru.editor_description = "A bit of ceiling. Hangs there until a tremor shakes it loose."
	mesh(ru, "Lump", chunk(Vector3(0.6, 0.36, 0.5), 0.1), "concrete")
	mesh(ru, "Rebar", can(0.015, 0.8, -1.0, 6), "rust", Vector3(0.05, 0.0, 0), Vector3(0, 0, 78))
	shape(ru, "Shape", bx(Vector3(0.58, 0.34, 0.48)))
	done(ru, "rubble")
	# Tools.
	var w := prop(Wrench.new(), "Wrench", 5) as Wrench
	w.title = "Wrench"
	mesh(w, "Handle", chunk(Vector3(0.07, 0.62, 0.05), 0.02), "red")
	mesh(w, "Head", chunk(Vector3(0.2, 0.14, 0.07), 0.03), "steel", Vector3(0, 0.36, 0))
	mesh(w, "JawA", chunk(Vector3(0.06, 0.13, 0.07), 0.02), "steel", Vector3(-0.08, 0.46, 0))
	mesh(w, "JawB", chunk(Vector3(0.06, 0.1, 0.07), 0.02), "steel", Vector3(0.08, 0.45, 0))
	shape(w, "Shape", bx(Vector3(0.1, 0.62, 0.07)))
	shape(w, "HeadShape", bx(Vector3(0.22, 0.24, 0.08)), Vector3(0, 0.41, 0))
	done(w, "wrench")
	var j := prop(Jack.new(), "Jack", 16) as Jack
	j.title = "Jack"
	j.sound = "heavy_metal"
	mesh(j, "Body", can(0.11, 0.95), "yellow")
	mesh(j, "Foot", can(0.21, 0.07), "dark", Vector3(0, -0.5, 0))
	mesh(j, "Collar", can(0.135, 0.09), "dark", Vector3(0, 0.45, 0))
	mesh(j, "Grip", chunk(Vector3(0.34, 0.05, 0.05), 0.015), "red", Vector3(0.1, 0.1, 0))
	var ram := group(j, "Ram", Vector3(0, 0.53, 0))
	mesh(ram, "Rod", can(0.065, 1.0), "steel", Vector3(0, 0.5, 0))
	var rh := group(j, "RamHead", Vector3(0, 0.53, 0))
	mesh(rh, "Plate", can(0.17, 0.05), "red", Vector3(0, 0.0, 0))
	shape(j, "Shape", cyl(0.17, 1.06))
	var rs := shape(j, "RamShape", cyl(0.08, 0.1), Vector3(0, 0.55, 0))
	rs.disabled = true
	done(j, "jack")
	var bl := prop(Blaster.new(), "Blaster", 8) as Blaster
	bl.title = "Blaster"
	mesh(bl, "Tank", can(0.12, 0.5), "red")
	mesh(bl, "Top", dome(0.12, 0.12), "red", Vector3(0, 0.25, 0))
	mesh(bl, "Valve", chunk(Vector3(0.1, 0.09, 0.14), 0.02), "dark", Vector3(0, 0.38, 0))
	mesh(bl, "Horn", can(0.03, 0.24, 0.1), "dark", Vector3(0, 0.38, -0.18), Vector3(-90, 0, 0))
	mesh(bl, "Label", chunk(Vector3(0.14, 0.14, 0.02), 0.005), "yellow", Vector3(0, 0, -0.115))
	shape(bl, "Shape", cyl(0.13, 0.82), Vector3(0, 0.1, 0))
	put(bl, "items/jet", "Jet", Vector3(0, 0.38, -0.3))
	done(bl, "blaster")
	var h := prop(Hook.new(), "Hook", 3) as Hook
	h.title = "Hook"
	mesh(h, "Ball", ball(0.08), "yellow", Vector3(0, 0.08, 0))
	mesh(h, "Bend", ring(0.06, 0.115), "steel", Vector3(0, -0.06, 0), Vector3(90, 0, 0))
	shape(h, "Shape", sph(0.12))
	done(h, "hook")
	var wi := prop(Winch.new(), "Winch", 30, "Set it down on solid floor and it clamps. Its hook is a separate item: see WinchSet in the station.") as Winch
	wi.title = "Winch"
	wi.sound = "heavy_metal"
	mesh(wi, "Base", chunk(Vector3(0.6, 0.12, 0.5), 0.03), "dark", Vector3(0, -0.24, 0))
	mesh(wi, "Drum", can(0.16, 0.34), "steel", Vector3(0, 0.0, 0), Vector3(0, 0, 90))
	mesh(wi, "SideA", chunk(Vector3(0.07, 0.46, 0.42), 0.03), "yellow", Vector3(-0.22, 0, 0))
	mesh(wi, "SideB", chunk(Vector3(0.07, 0.46, 0.42), 0.03), "yellow", Vector3(0.22, 0, 0))
	mesh(wi, "Bar", can(0.03, 0.5), "red", Vector3(0, 0.26, 0), Vector3(0, 0, 90))
	shape(wi, "Shape", bx(Vector3(0.6, 0.58, 0.5)))
	cable(wi, "Cable", Vector3(0, 0.05, -0.18), 16.0)
	done(wi, "winch")
	var ca := prop(Cart.new(), "Cart", 45) as Cart
	ca.title = ""
	ca.sound = "heavy_metal"
	ca.buoyancy = 0.6
	ca.toughness = 99.0
	ca.physics_material_override = PhysicsMaterial.new()
	ca.physics_material_override.friction = 0.02
	ca.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	ca.center_of_mass = Vector3(0, -0.1, 0)
	mesh(ca, "Deck", chunk(Vector3(1.15, 0.1, 1.7), 0.03), "yellow")
	shape(ca, "DeckShape", bx(Vector3(1.15, 0.1, 1.7)))
	for q in [["LipL", Vector3(0.07, 0.3, 1.7), Vector3(-0.54, 0.19, 0)], ["LipR", Vector3(0.07, 0.3, 1.7), Vector3(0.54, 0.19, 0)],
			["LipF", Vector3(1.0, 0.3, 0.07), Vector3(0, 0.19, -0.81)], ["LipB", Vector3(1.0, 0.3, 0.07), Vector3(0, 0.19, 0.81)]]:
		mesh(ca, q[0], chunk(q[1], 0.02), "dark", q[2])
		shape(ca, q[0] + "Shape", bx(q[1]), q[2])
	mesh(ca, "Bar", can(0.035, 0.9), "red", Vector3(0, 0.85, 0.98), Vector3(0, 0, 90))
	shape(ca, "BarShape", bx(Vector3(0.9, 0.07, 0.07)), Vector3(0, 0.85, 0.98))
	for s in [-1, 1]:
		var id := "L" if s < 0 else "R"
		mesh(ca, "Post" + id, can(0.03, 0.8), "red", Vector3(s * 0.42, 0.47, 0.9), Vector3(12, 0, 0))
		shape(ca, "Post%sShape" % id, bx(Vector3(0.06, 0.8, 0.06)), Vector3(s * 0.42, 0.47, 0.9), Vector3(12, 0, 0))
		for z in [-0.6, 0.6]:
			var n := "%s%s" % [id, "F" if z < 0 else "B"]
			mesh(ca, "Wheel" + n, can(0.14, 0.09), "dark", Vector3(s * 0.45, -0.14, z), Vector3(0, 0, 90))
			mesh(ca, "Hub" + n, can(0.06, 0.1), "steel", Vector3(s * 0.45, -0.14, z), Vector3(0, 0, 90))
			shape(ca, "Wheel%sShape" % n, sph(0.14), Vector3(s * 0.45, -0.14, z))
	loop(ca, "Roll", "trolley_roll_loop.wav", -6.0)
	done(ca, "cart")
	var po := prop(Prop.new(), "Pontoon", 260) as Prop
	po.editor_description = "A raft. It carries the cart and a motor, just about. Push it, pull it, winch it."
	po.buoyancy = 4.2
	po.sound = "heavy_metal"
	po.toughness = 99.0
	mesh(po, "Deck", chunk(Vector3(2.8, 0.14, 3.6), 0.04), "planks", Vector3(0, 0.2, 0))
	for s in [-1, 1]:
		mesh(po, "Float%d" % (s + 1), can(0.32, 3.5), "blue", Vector3(s * 0.95, -0.06, 0), Vector3(90, 0, 0))
	mesh(po, "Ring", ring(0.08, 0.15), "steel", Vector3(0, 0.3, 1.6))
	shape(po, "Shape", bx(Vector3(2.8, 0.6, 3.6)), Vector3(0, -0.03, 0))
	done(po, "pontoon")


func cable(parent: Node3D, id: String, pos: Vector3, longest: float) -> Cable:
	var c := Cable.new()
	c.max_length = longest
	c.add_to_group("net", true)
	add(parent, c, id, pos)
	noodle(c, "Line", "2b2b36", "2b2b36")
	loop(c, "Creak", "creak_loop.wav", -4.0, 0.8, 1.3)
	loop(c, "Motor", "hoist_motor_loop.wav", -6.0)
	return c


# --- HUD --------------------------------------------------------------------------------

func label(parent: Node, id: String, size: int, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.1, 0.85))
	l.horizontal_alignment = align
	l.unique_name_in_owner = true
	return add(parent, l, id) as Label


func anchor(c: Control, preset: int, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _hud() -> void:
	var h := Hud.new()
	h.name = "Hud"
	var r := Control.new()
	r.theme = load("res://scenes/ui/unstable_theme.tres")
	add(h, r, "Root")
	anchor(r, Control.PRESET_FULL_RECT, 0, 0, 0, 0)
	var dark := ColorRect.new()
	dark.color = Color(0.1, 0.0, 0.03, 0.0)
	dark.unique_name_in_owner = true
	add(r, dark, "Dark")
	anchor(dark, Control.PRESET_FULL_RECT, 0, 0, 0, 0)
	for s in 2:
		var dot := Panel.new()
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(5)
		st.bg_color = Color.WHITE
		dot.add_theme_stylebox_override("panel", st)
		dot.unique_name_in_owner = true
		add(r, dot, ["DotL", "DotR"][s])
		anchor(dot, Control.PRESET_CENTER, -8 + s * 10, -3, -2 + s * 10, 3)
	anchor(label(r, "Prompt", 22), Control.PRESET_CENTER, -400, 46, 400, 80)
	anchor(label(r, "Banner", 34), Control.PRESET_CENTER_TOP, -400, 30, 400, 80)
	(r.get_node("Banner") as Label).modulate = Color("ffb347")
	anchor(label(r, "Money", 34, HORIZONTAL_ALIGNMENT_RIGHT), Control.PRESET_TOP_RIGHT, -260, 22, -28, 70)
	(r.get_node("Money") as Label).modulate = Color("ffd166")
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.modulate = Color("ff6a5a")
	bar.unique_name_in_owner = true
	add(r, bar, "Health")
	anchor(bar, Control.PRESET_CENTER_BOTTOM, -120, -44, 120, -30)
	var sheet := PanelContainer.new()
	sheet.unique_name_in_owner = true
	add(r, sheet, "Sheet")
	anchor(sheet, Control.PRESET_TOP_LEFT, 24, 24, 520, 60)
	label(sheet, "Job", 18, HORIZONTAL_ALIGNMENT_LEFT)
	save(h, "res://scenes/ui/hud.tscn")


# --- Blackwater Station ---------------------------------------------------------------------

func _station() -> void:
	var m := Mission.new()
	m.name = "Blackwater"
	m.editor_description = "BLACKWATER STATION. A pumping station sinking into a black lake. Truck on the shore (south), a causeway of weak decks, then the pump hall with the pit, the control room up the stairs, the valve room under it, and the vault behind the gate."
	m.crew_scene = load("res://scenes/crew/crew.tscn")
	_sky(m)
	_shore(m)
	_causeway(m)
	_building(m)
	_machines(m)
	_loose(m)
	var crew := group(m, "Crew", Vector3.ZERO, "Crew members spawn here, one per player.")
	crew.unique_name_in_owner = true
	var sp := MultiplayerSpawner.new()
	add(m, sp, "CrewSpawner")
	sp.add_spawnable_scene("res://scenes/crew/crew.tscn")
	sp.spawn_path = NodePath("../Crew")
	var spawns := group(m, "Spawns", Vector3.ZERO, "Where the crew starts, and where they wash up.")
	spawns.unique_name_in_owner = true
	for i in 4:
		add(spawns, Marker3D.new(), "Spawn%d" % (i + 1), Vector3(-3.6 + (i % 2) * 1.0, 0.05, 25.0 + (i / 2) * 1.2))
	add(m, (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate(), "Hud")
	save(m, "res://scenes/station/blackwater.tscn")


func _sky(m: Node3D) -> void:
	var g := group(m, "Sky")
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("2b4a6b")
	sm.sky_horizon_color = Color("f2a878")
	sm.sky_curve = 0.18
	sm.ground_bottom_color = Color("c98a72")
	sm.ground_horizon_color = Color("f2a878")
	sm.sun_angle_max = 12.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8fa3d6")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.4
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color("d79a86")
	env.fog_density = 0.006
	env.fog_sky_affect = 0.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	add(g, we, "Environment")
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffd2a1")
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add(g, sun, "Sun", Vector3(0, 20, 0), Vector3(-38, 38, 0))


func _shore(m: Node3D) -> void:
	var g := group(m, "Shore", Vector3.ZERO, "Solid ground: the truck, and a beach to drag a raft up.")
	block(g, "Ground", Vector3(60, 4, 60), Vector3(0, -2, 54), "grass", Vector3.ZERO, 0.03)
	mesh(g, "Road", chunk(Vector3(6, 0.03, 58), 0.005), "road", Vector3(0, 0.0, 54.0))
	# The lake bed goes round the station, not through its pit.
	block(g, "LakeBedSouth", Vector3(140, 1, 17), Vector3(0, -3.1, 16.65), "dirt")
	block(g, "LakeBedNorth", Vector3(140, 1, 50), Vector3(0, -3.1, -35.15), "dirt")
	block(g, "LakeBedWest", Vector3(56, 1, 18.3), Vector3(-42.15, -3.1, -1), "dirt")
	block(g, "LakeBedEast", Vector3(56, 1, 18.3), Vector3(42.15, -3.1, -1), "dirt")
	block(g, "Beach", Vector3(9, 1, 7.5), Vector3(9, -1.4, 21.0), "dirt", Vector3(-14, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var a := rng.randf_range(0, TAU)
		var far := rng.randf_range(48, 75)
		var at := Vector3(cos(a) * far, 0, sin(a) * far)
		var tall := rng.randf_range(6, 20)
		mesh(g, "Hill%d" % i, can(rng.randf_range(9, 18), tall, rng.randf_range(1, 5), 7), "rock" if i % 3 else "leaf", at + Vector3.UP * (tall * 0.5 - 3.5), Vector3(0, rng.randf_range(0, 90), 0))
	for i in 16:
		var x := rng.randf_range(9, 27) * (1 if i % 2 else -1)
		var tree := StaticBody3D.new()
		add(g, tree, "Tree%d" % i, Vector3(x, 0, rng.randf_range(27, 60)), Vector3(0, rng.randf_range(0, 360), rng.randf_range(-5, 5)))
		mesh(tree, "Trunk", can(0.22, 2.4, 0.16, 7), "brown", Vector3(0, 1.1, 0))
		var s := rng.randf_range(0.8, 1.3)
		for l in 3:
			mesh(tree, "Leaves%d" % l, can(1.5 * s - l * 0.35, 1.5, 0.1, 7), "leaf", Vector3(0, 2.4 + l * 0.95, 0), Vector3(0, l * 25, 0))
		shape(tree, "Shape", cyl(0.25, 2.6), Vector3(0, 1.2, 0))
	for i in 9:
		block(g, "Rock%d" % i, Vector3(rng.randf_range(0.8, 2.2), rng.randf_range(0.7, 1.8), rng.randf_range(0.8, 2)), Vector3(rng.randf_range(-22, -5), rng.randf_range(-1.3, 0.1), rng.randf_range(21.5, 25)), "rock", Vector3(0, rng.randf_range(0, 90), rng.randf_range(-12, 12)), 0.25)
	var sign_ := block(g, "Sign", Vector3(2.6, 1.1, 0.12), Vector3(4.6, 1.7, 25.4), "paint", Vector3(0, 12, -3))
	mesh(sign_, "PostA", can(0.06, 1.8), "brown", Vector3(-0.9, -0.9, 0.1))
	mesh(sign_, "PostB", can(0.06, 1.8), "brown", Vector3(0.9, -0.9, 0.1))
	paint(sign_, "Text", "BLACKWATER\n0 days since last incident", Vector3(0, 0, -0.08), Vector3(0, 180, 0), 42, Color("2b2b36"))
	paint(sign_, "TextBack", "BLACKWATER\n0 days since last incident", Vector3(0, 0, 0.08), Vector3.ZERO, 42, Color("2b2b36"))
	# The truck.
	var t := Truck.new()
	t.unique_name_in_owner = true
	t.editor_description = "The way out. What's in the bed when it stops is what the crew gets paid for. `bed` is the space that counts."
	t.collision_layer = Phys.WORLD
	t.collision_mask = 0
	t.add_to_group("net", true)
	add(g, t, "Truck", Vector3(0, 0.05, 32))
	var parts := [["Bed", Vector3(2.7, 0.16, 4.2), Vector3(0, 0.72, -0.8), "planks"], ["SideL", Vector3(0.14, 0.7, 4.2), Vector3(-1.32, 1.1, -0.8), "red"],
		["SideR", Vector3(0.14, 0.7, 4.2), Vector3(1.32, 1.1, -0.8), "red"], ["Front", Vector3(2.7, 1.1, 0.16), Vector3(0, 1.3, 1.36), "red"],
		["Cab", Vector3(2.6, 1.9, 1.6), Vector3(0, 1.5, 2.4), "red"], ["Bonnet", Vector3(2.3, 0.9, 1.1), Vector3(0, 0.98, 3.7), "red"],
		["Chassis", Vector3(1.4, 0.3, 6.4), Vector3(0, 0.5, 0.7), "dark"]]
	for q in parts:
		mesh(t, q[0], chunk(q[1], 0.06), q[3], q[2])
		shape(t, q[0] + "Shape", bx(q[1]), q[2])
	# The tailgate is a ramp down behind.
	mesh(t, "Ramp", chunk(Vector3(2.4, 0.1, 3.13), 0.01), "steel", Vector3(0, 0.307, -4.4), Vector3(-16.5, 0, 0))
	shape(t, "RampShape", bx(Vector3(2.4, 0.1, 3.13)), Vector3(0, 0.307, -4.4), Vector3(-16.5, 0, 0))
	mesh(t, "Windscreen", chunk(Vector3(2.2, 0.75, 0.06), 0.02), "wall_low", Vector3(0, 1.95, 3.2))
	mesh(t, "Grille", chunk(Vector3(1.4, 0.4, 0.08), 0.02), "dark", Vector3(0, 0.95, 4.26))
	for s in [-1, 1]:
		mesh(t, "Lamp%d" % (s + 1), can(0.17, 0.1), "lamp", Vector3(s * 0.88, 1.0, 4.27), Vector3(90, 0, 0))
		for z in [-1.9, 3.3]:
			mesh(t, "Wheel%d%d" % [s + 1, int(z) + 5], can(0.48, 0.34), "dark", Vector3(s * 1.15, 0.46, z), Vector3(0, 0, 90))
			mesh(t, "Hub%d%d" % [s + 1, int(z) + 5], can(0.2, 0.36), "steel", Vector3(s * 1.15, 0.46, z), Vector3(0, 0, 90))
	var horn := StaticBody3D.new()
	horn.set_script(load("res://scripts/station/truck_horn.gd"))
	horn.collision_layer = Phys.MACHINES
	horn.collision_mask = 0
	horn.set("truck", t)
	add(t, horn, "Horn", Vector3(-1.55, 1.45, 1.2))
	mesh(horn, "Bell", can(0.05, 0.3, 0.17), "yellow", Vector3(0, 0, -0.1), Vector3(-90, 0, 0))
	mesh(horn, "Bulb", ball(0.12), "dark", Vector3(0, 0, 0.15))
	shape(horn, "Shape", bx(Vector3(0.36, 0.36, 0.6)))
	var lights := group(t, "Lights")
	for s in [-1, 1]:
		mesh(lights, "Flash%d" % (s + 1), ball(0.12), "siren", Vector3(s * 0.8, 2.55, 2.4))
	loop(t, "Engine", "truck_engine_loop.wav", 0.0, 0.8, 1.3, 9.0)


func paint(parent: Node, id: String, text: String, pos: Vector3, rot := Vector3.ZERO, size := 96, color := Color("f2ead8")) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.005
	l.outline_size = 0
	l.shaded = true
	l.modulate = color
	add(parent, l, id, pos, rot)


func deck(parent: Node3D, id: String, size: Vector3, pos: Vector3, limit: float) -> void:
	var d := Deck.new()
	d.limit = limit
	d.mass = 120
	d.collision_layer = Phys.WORLD
	d.collision_mask = Phys.SOLID
	d.add_to_group("net", true)
	add(parent, d, id, pos)
	var n := int(size.z / 0.42)
	for i in n:
		mesh(d, "Plank%d" % i, chunk(Vector3(size.x, size.y, size.z / n - 0.03), 0.03), "planks", Vector3(0, 0, -size.z * 0.5 + (i + 0.5) * size.z / n), Vector3(0, (i % 3 - 1) * 0.8, 0))
	shape(d, "Shape", bx(size))
	loop(d, "Creak", "creak_loop.wav", 0.0, 0.8, 1.2)
	var cr := group(d, "Cracks", Vector3(0, size.y * 0.5 + 0.004, 0))
	cr.visible = false
	for i in 5:
		mesh(cr, "Crack%d" % i, chunk(Vector3(0.05, 0.012, size.z * 0.42), 0.002), "black", Vector3(-size.x * 0.35 + i * size.x * 0.17, 0, sin(i * 2.4) * 0.35), Vector3(0, 28 - i * 23, 0))


func _causeway(m: Node3D) -> void:
	var g := group(m, "Causeway", Vector3.ZERO, "The way in: five weak decks over the lake. A loaded cart is too much for them unless a Jack stands under. The lake bed below is wadeable.")
	for i in 5:
		deck(g, "Deck%d" % (i + 1), Vector3(3.4, 0.16, 2.37), Vector3(0, -0.08, 22.8 - i * 2.4), 330.0 if i % 2 else 390.0)
	for i in 6:
		for s in [-1, 1]:
			block(g, "Pile%d%d" % [i, s + 1], Vector3(0.26, 3.4, 0.26), Vector3(s * 1.95, -1.3, 24.0 - i * 2.4), "brown")
	var porch := block(g, "Porch", Vector3(6, 0.4, 3.88), Vector3(0, -0.2, 10.04), "concrete")
	mesh(porch, "Edge", chunk(Vector3(6, 0.06, 0.25), 0.01), "hazard", Vector3(0, 0.19, 1.7))
	block(g, "Dock", Vector3(5.4, 0.4, 2.4), Vector3(9, -0.2, 9.3), "concrete")
	mesh(g, "DockEdge", chunk(Vector3(5.4, 0.06, 0.25), 0.01), "hazard", Vector3(9, 0.0, 10.4))
	put(g, "items/pontoon", "Pontoon", Vector3(9, -0.75, 12.6))


## A wall along x or z with door and window holes: [from, to, sill, head] along its length.
func wall(parent: Node3D, id: String, from: Vector3, to: Vector3, tall: float, holes := [], material := "wall") -> void:
	var g := group(parent, id)
	var along := (to - from).normalized()
	var length := from.distance_to(to)
	var turn := Vector3(0, 0, 0) if absf(along.x) > 0.5 else Vector3(0, 90, 0)
	var n := 0
	var at := 0.0
	var pieces := []
	for h in holes:
		pieces.append([at, h[0], 0.0, tall])
		if h[2] > 0.0:
			pieces.append([h[0], h[1], h[4] if h.size() > 4 else 0.0, h[2]])  # h[4]: a doorway under the window
		pieces.append([h[0], h[1], h[3], tall])
		at = h[1]
	pieces.append([at, length, 0.0, tall])
	for p in pieces:
		if p[1] - p[0] < 0.02 or p[3] - p[2] < 0.02:
			continue
		n += 1
		var mid: Vector3 = from + along * (float(p[0] + p[1]) * 0.5)
		block(g, "Piece%d" % n, Vector3(p[1] - p[0], p[3] - p[2], 0.3), Vector3(mid.x, from.y + (p[2] + p[3]) * 0.5, mid.z), material, turn, 0.03)


func ramp(parent: Node3D, id: String, from: Vector3, to: Vector3, wide: float, material: String, steps := true) -> void:
	var run := to - from
	var flat := Vector2(run.x, run.z).length()
	var b := StaticBody3D.new()
	add(parent, b, id, (from + to) * 0.5)
	b.basis = Basis.looking_at(run.normalized(), Vector3.UP)
	shape(b, "Shape", bx(Vector3(wide, 0.2, run.length())), Vector3(0, -0.1, 0))
	mesh(b, "Slab", chunk(Vector3(wide, 0.2, run.length()), 0.03), material, Vector3(0, -0.13, 0))
	if steps:
		var n := int(flat / 0.42)
		for i in n:
			mesh(b, "Tread%d" % i, chunk(Vector3(wide * 0.98, 0.05, 0.2), 0.015), "hazard" if i == 0 or i == n - 1 else "steel", Vector3(0, -0.012, run.length() * (0.5 - (i + 0.5) / n)))


func lamp(parent: Node3D, id: String, pos: Vector3, energy := 2.0, far := 10.0, color := "ffd9a0", cord := 1.2) -> void:
	var g := group(parent, id, pos)
	mesh(g, "Cord", can(0.015, cord, -1.0, 6), "dark", Vector3(0, 0.15 + cord * 0.5, 0))
	mesh(g, "Shade", can(0.32, 0.2, 0.09), "dark", Vector3(0, 0.12, 0))
	mesh(g, "Bulb", ball(0.1), "lamp")
	var l := OmniLight3D.new()
	l.light_color = Color(color)
	l.light_energy = energy
	l.omni_range = far
	l.shadow_enabled = energy > 2.5
	add(g, l, "Light", Vector3(0, -0.15, 0))


func pipe(parent: Node3D, id: String, points: Array, r: float, material: String) -> void:
	var g := group(parent, id)
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var p := mesh(g, "Run%d" % i, can(r, a.distance_to(b), -1.0, 10), material, (a + b) * 0.5)
		p.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized())) if absf((b - a).normalized().y) < 0.999 else Basis()
		mesh(g, "Knuckle%d" % i, ball(r * 1.35), material, b)


func _building(m: Node3D) -> void:
	var st := Station.new()
	st.unique_name_in_owner = true
	st.editor_description = "The building. `minutes` is how long it lasts; `leans` is how far it tips at each stage. LeanArea is the space where gravity tips with it."
	st.add_to_group("net", true)
	add(m, st, "Station")
	loop(st, "Rumble", "tremor_rumble.wav", 2.0, 0.8, 1.0, 30.0)
	var alarm := group(st, "Alarm", Vector3(4, 5.6, 0))
	alarm.visible = false
	for s in [0, 180]:
		var l := SpotLight3D.new()
		l.light_color = Color("ff4030")
		l.light_energy = 9.0
		l.spot_range = 16.0
		l.spot_angle = 38.0
		add(alarm, l, "Sweep%d" % s, Vector3.ZERO, Vector3(-12, s, 0))
	var a := Area3D.new()
	a.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	a.gravity = 9.8
	a.gravity_direction = Vector3.DOWN
	a.collision_layer = 0
	a.collision_mask = Phys.CREW | Phys.PROPS | Phys.LIMBS
	add(st, a, "LeanArea")
	shape(a, "Shape", bx(Vector3(28.6, 16, 19)), Vector3(0, 2, -1))
	st.inside = a

	var f := group(st, "Floors")
	block(f, "HallWest", Vector3(8, 0.5, 18), Vector3(-2, -0.25, -1), "floor")
	block(f, "HallSouth", Vector3(12, 0.5, 7), Vector3(8, -0.25, 4.5), "floor")
	block(f, "HallEast", Vector3(3, 0.5, 11), Vector3(12.5, -0.25, -4.5), "floor")
	block(f, "HallNorth", Vector3(9, 0.5, 2), Vector3(6.5, -0.25, -9), "floor")
	block(f, "ValveRoom", Vector3(8, 0.5, 10), Vector3(-10, -0.25, -5), "floor")
	block(f, "ControlRoom", Vector3(8, 0.25, 10), Vector3(-10, 2.875, -5), "planks")
	block(f, "VaultFloor", Vector3(8, 0.5, 8), Vector3(-10, -1.75, 4), "concrete")
	block(f, "PitFloor", Vector3(9.6, 0.5, 9.6), Vector3(6.5, -4.25, -3.5), "concrete")

	var p := group(st, "Pit", Vector3.ZERO, "Floods first. The motor is bolted down here.")
	wall(p, "South", Vector3(2, -4, 1.15), Vector3(11, -4, 1.15), 3.5, [], "concrete")
	wall(p, "North", Vector3(2, -4, -8.15), Vector3(11, -4, -8.15), 3.5, [], "concrete")
	wall(p, "West", Vector3(1.85, -4, -8.3), Vector3(1.85, -4, 1.3), 3.5, [], "concrete")
	wall(p, "East", Vector3(11.15, -4, -8.3), Vector3(11.15, -4, 1.3), 3.5, [], "concrete")
	ramp(p, "Stairs", Vector3(4.6, -4, -7.3), Vector3(11.05, 0, -7.3), 1.5, "concrete")
	block(p, "Plinth", Vector3(1.6, 0.3, 1.3), Vector3(5.5, -3.85, -3.5), "hazard")
	for s in [[Vector3(2.0, 0.5, -8.0), Vector3(8.4, 0.5, -8.0)], [Vector3(6.4, 0.5, 1.1), Vector3(11, 0.5, 1.1)], [Vector3(11.1, 0.5, -6.0), Vector3(11.1, 0.5, -1.6)]]:
		rail(p, "Rail%d" % p.get_child_count(), s[0], s[1])

	var w := group(st, "Walls")
	var tall := 6.2
	wall(w, "South", Vector3(-14, 0, 8), Vector3(14, 0, 8), tall, [[12.3, 15.7, 0.0, 3.0], [21.2, 24.8, 0.0, 3.0]])
	wall(w, "North", Vector3(-14, 0, -10), Vector3(14, 0, -10), tall, [[16.0, 19.0, 2.2, 4.6], [22.0, 25.0, 2.2, 4.6]])
	wall(w, "East", Vector3(14, 0, -10), Vector3(14, 0, 8), tall, [[3.0, 6.5, 2.0, 4.6], [10.0, 13.5, 2.0, 4.6]])
	wall(w, "West", Vector3(-14, 0, -10), Vector3(-14, 0, 8), tall, [[2.0, 7.0, 3.9, 5.4]])
	wall(w, "Middle", Vector3(-6, 0, -10), Vector3(-6, 0, 8), tall, [[1.0, 2.4, 3.95, 5.5], [2.4, 4.4, 3.95, 5.5, 2.45], [4.4, 5.6, 3.95, 5.5], [6.4, 7.9, 3.0, 5.4], [14.0, 17.0, 0.0, 2.75]], "wall_low")
	(w.get_node("Middle") as Node3D).editor_description = "Between the hall and the west rooms: control room window and door above; valve room door and gate below."
	wall(w, "Divider", Vector3(-14, 0, 0), Vector3(-6, 0, 0), tall, [], "wall_low")
	for q in [["WestLow", Vector3(-14, -2, -10.0), Vector3(-14, -2, 8)], ["SouthLow", Vector3(-14, -2, 8), Vector3(-6, -2, 8)], ["MiddleLow", Vector3(-6, -2, 0), Vector3(-6, -2, 8)], ["DividerLow", Vector3(-14, -2, 0), Vector3(-6, -2, 0)]]:
		wall(w, q[0], q[1], q[2], 2.0 - 0.02, [], "concrete")
	wall(w, "Skirt", Vector3(-14, -3, 8.0), Vector3(14, -3, 8.0), 2.9, [], "concrete")
	# Half a roof: the rest came down before you got here.
	block(st, "RoofWest", Vector3(9.5, 0.3, 18.6), Vector3(-9.6, 6.35, -1), "roof")
	block(st, "RoofEast", Vector3(6.5, 0.3, 9), Vector3(11, 6.35, 3.8), "roof", Vector3(0, 0, -2))
	for i in 4:
		block(st, "Beam%d" % i, Vector3(20.5, 0.35, 0.3), Vector3(4, 6.0, -8.5 + i * 5), "rust", Vector3(0, 0, [0, 1.5, 0, -1.5][i]))

	ramp(st, "ControlStairs", Vector3(-5.2, 0, 3.0), Vector3(-5.2, 3, -2.0), 1.3, "rust")
	block(st, "Landing", Vector3(1.6, 0.2, 1.7), Vector3(-5.1, 2.9, -2.84), "rust")
	rail(st, "LandingRail", Vector3(-4.35, 3.5, -3.6), Vector3(-4.35, 3.5, -2.1))
	ramp(st, "VaultRamp", Vector3(-6.0, 0, 5.5), Vector3(-10.0, -1.5, 5.5), 2.9, "concrete", false)

	var s := group(st, "Signs")
	paint(s, "Pumps", "PUMP HALL", Vector3(4.5, 4.9, -9.82))
	paint(s, "Control", "CONTROL", Vector3(-5.8, 5.75, -2.8), Vector3(0, 90, 0), 64)
	paint(s, "Vault", "ARCHIVE\nstrictly no ducks", Vector3(-5.8, 3.6, 5.5), Vector3(0, 90, 0), 60)
	paint(s, "Dock", "LOADING", Vector3(9, 3.8, 7.82), Vector3(0, 180, 0), 72)
	paint(s, "Front", "BLACKWATER\nPUMPING STATION", Vector3(0, 4.7, 8.18), Vector3.ZERO, 110)

	var l := group(st, "Lamps")
	lamp(l, "Hall", Vector3(-1.5, 4.4, 2.5), 3.0, 13)
	lamp(l, "Pit", Vector3(7.5, 3.6, -5.5), 3.2, 13, "ffc47a")
	lamp(l, "Loading", Vector3(9.5, 4.2, 5), 2.2, 9)
	lamp(l, "Control", Vector3(-10, 5.2, -5), 2.2, 9, "bfe8ff")
	lamp(l, "Valves", Vector3(-10, 2.25, -4.5), 1.8, 8, "a8ffd8", 0.35)
	lamp(l, "Vault", Vector3(-10.5, 2.0, 3.5), 1.6, 8, "ffb0c0")

	var d := group(st, "Dressing")
	block(d, "Desk", Vector3(1.0, 0.85, 3.4), Vector3(-7.2, 3.42, -7.0), "steel")
	for i in 3:
		mesh(d, "Monitor%d" % i, chunk(Vector3(0.1, 0.45, 0.6), 0.03), "dark", Vector3(-7.1, 4.12, -8.1 + i * 1.0), Vector3(0, 0, -10))
		mesh(d, "Glow%d" % i, chunk(Vector3(0.02, 0.35, 0.5), 0.005), "screen", Vector3(-7.17, 4.13, -8.1 + i * 1.0), Vector3(0, 0, -10))
	block(d, "BrainStand", Vector3(0.8, 0.8, 0.8), Vector3(-13.2, 3.4, -5), "dark")
	block(d, "Shelf", Vector3(3.2, 0.1, 0.6), Vector3(-11.5, -0.5, 7.5), "planks")
	block(d, "Plinth", Vector3(1.2, 0.5, 1.2), Vector3(-12.8, -1.25, 2.2), "paint")
	pipe(d, "MainPipe", [Vector3(13.4, 5.4, -9.3), Vector3(-5.6, 5.4, -9.3)], 0.22, "rust")
	pipe(d, "PitPipe", [Vector3(2.5, 5.4, -9.3), Vector3(2.5, -3.7, -9.3 + 1.7)], 0.16, "rust")
	pipe(d, "GatePipe", [Vector3(-13.5, 0.6, -9.5), Vector3(-13.5, 0.6, -0.4)], 0.13, "teal")
	pipe(d, "VentPipe", [Vector3(-13.2, 1.0, -9.6), Vector3(-6.4, 1.0, -9.6)], 0.1, "red")


func rail(parent: Node3D, id: String, a: Vector3, b: Vector3) -> void:
	var s := StaticBody3D.new()
	add(parent, s, id, (a + b) * 0.5)
	var run := b - a
	var long := run.length()
	var turn := Vector3(0, 0, 0) if absf(run.x) > absf(run.z) else Vector3(0, 90, 0)
	s.rotation_degrees = turn
	for y in [0.4, 0.0]:
		mesh(s, "Bar%d" % int(y * 10), can(0.035, long), "yellow", Vector3(0, y, 0), Vector3(0, 0, 90))
	for i in int(long / 1.5) + 2:
		mesh(s, "Post%d" % i, can(0.035, 1.0), "yellow", Vector3(-long * 0.5 + i * long / (int(long / 1.5) + 1), 0, 0))
	shape(s, "Shape", bx(Vector3(long, 0.95, 0.08)))


func valve(parent: Node3D, id: String, title: String, color: String, pos: Vector3, rot: Vector3, open: float) -> Valve:
	var v := Valve.new()
	v.axis = Vector3(0, 0, -1)
	v.inertia = 3.0
	v.friction = 14.0
	v.drag = 8.0
	v.min_angle = 0.0
	v.max_angle = TAU * 1.5
	v.label = title
	v.start_open = open
	v.collision_layer = Phys.MACHINES
	v.collision_mask = 0
	v.add_to_group("net", true)
	add(parent, v, id, pos, rot)
	mesh(v, "Rim", ring(0.27, 0.36), color, Vector3.ZERO, Vector3(90, 0, 0))
	for i in 3:
		mesh(v, "Spoke%d" % i, chunk(Vector3(0.6, 0.05, 0.05), 0.012), color, Vector3.ZERO, Vector3(0, 0, i * 60))
	mesh(v, "Hub", can(0.07, 0.14), "steel", Vector3.ZERO, Vector3(90, 0, 0))
	mesh(v, "Mark", ball(0.05), "white", Vector3(0, 0.32, -0.02))
	shape(v, "Shape", cyl(0.38, 0.12), Vector3.ZERO, Vector3(90, 0, 0))
	loop(v, "Squeak", "ratchet_loop.wav", -8.0)
	return v


func jet(parent: Node3D, id: String, pos: Vector3, rot: Vector3, length: float, force: float, scald: float) -> Jet:
	var j := put(parent, "items/jet", id, pos, rot) as Jet
	j.length = length
	j.force = force
	j.scald = scald
	return j


func flood(parent: Node3D, id: String, pos: Vector3, size: Vector2, o := {}) -> Flood:
	var f := Flood.new()
	f.size = size
	for k in o:
		f.set(k, o[k])
	f.add_to_group("net", true)
	f.add_to_group("floods", true)
	add(parent, f, id, pos)
	var s := group(f, "Surface")
	var wm := ShaderMaterial.new()
	wm.shader = load("res://shaders/water.gdshader")
	var quads := [[Vector2(size.x, size.y), Vector3.ZERO]]
	if not f.dry.is_empty():  # the lake: four sheets round the building
		var hole := f.dry[0]
		var x0 := -size.x * 0.5
		var x1 := size.x * 0.5
		var z0 := -size.y * 0.5
		var z1 := size.y * 0.5
		var a := hole.position - pos
		var b := hole.end - pos
		quads = []
		for q in [[x0, a.x, z0, z1], [b.x, x1, z0, z1], [a.x, b.x, z0, a.z], [a.x, b.x, b.z, z1]]:
			quads.append([Vector2(q[1] - q[0], q[3] - q[2]), Vector3((q[0] + q[1]) * 0.5, 0, (q[2] + q[3]) * 0.5)])
	for q in quads:
		var pm := PlaneMesh.new()
		pm.size = q[0]
		var i := MeshInstance3D.new()
		i.mesh = pm
		i.material_override = wm
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add(s, i, "Sheet%d" % s.get_child_count(), q[1])
	loop(f, "Rush", "water_gush_loop.wav", -6.0)
	return f


func _machines(m: Node3D) -> void:
	var g := group(m, "Machines")
	# Water.
	flood(g, "Lake", Vector3(0, 0, 0), Vector2(400, 400), {"bottom": -5.0, "top": -0.12, "start": -0.95, "inflow": 0.0005, "worsens": 1.5, "tilts": false,
		"dry": [AABB(Vector3(-14.15, -6, -10.15), Vector3(28.3, 20, 18.3))] as Array[AABB]})
	var pit := flood(g, "PitWater", Vector3(6.5, 0, -3.5), Vector2(9.2, 9.2), {"bottom": -4.0, "top": -0.3, "start": -3.75, "inflow": 0.0045, "worsens": 2.0})
	flood(g, "VaultWater", Vector3(-10, 0, 4), Vector2(7.9, 7.9), {"bottom": -1.5, "top": -0.05, "start": -1.5, "inflow": 0.0045, "worsens": 1.0, "starts_at": 0.22})
	# The gate.
	var gate := Gate.new()
	gate.editor_description = "Raised by pressure (the valve room), by hand (two people), by winch or by jack. It rests on whatever's under it."
	gate.collision_layer = Phys.WORLD | Phys.MACHINES
	gate.collision_mask = 0
	gate.add_to_group("net", true)
	add(g, gate, "Gate", Vector3(-6, 0, 5.5))
	mesh(gate, "Plate", chunk(Vector3(0.2, 2.75, 3.0), 0.05), "steel", Vector3(0, 1.375, 0))
	for i in 4:
		mesh(gate, "Slat%d" % i, chunk(Vector3(0.28, 0.14, 2.96), 0.04), "hazard" if i == 0 else "wall_low", Vector3(0, 0.12 + i * 0.72, 0))
	mesh(gate, "Handle", chunk(Vector3(0.1, 0.08, 1.2), 0.02), "red", Vector3(0.18, 0.5, 0))
	shape(gate, "Shape", bx(Vector3(0.24, 2.75, 3.0)), Vector3(0, 1.375, 0))
	loop(gate, "Grind", "grit_loop.wav", 0.0)
	# Valves and the main.
	var pm := PressureMain.new()
	pm.editor_description = "One pump shared by three valves. Shut them all and it bursts."
	pm.add_to_group("net", true)
	add(g, pm, "PressureMain", Vector3(-10, 0, -9.75))
	pm.gate_valve = valve(pm, "GateValve", "Gate", "yellow", Vector3(-2.4, 1.35, 0.25), Vector3(0, 180, 0), 0.0)
	pm.drain_valve = valve(pm, "DrainValve", "Pit drain", "blue", Vector3(0, 1.35, 0.25), Vector3(0, 180, 0), 0.0)
	pm.vent_valve = valve(pm, "VentValve", "Relief vent", "red", Vector3(2.4, 1.35, 0.25), Vector3(0, 180, 0), 1.0)
	for q in [["GATE", -2.4], ["DRAIN", 0.0], ["RELIEF", 2.4]]:
		paint(pm, "Sign" + q[0], q[0], Vector3(q[1], 2.0, 0.0), Vector3.ZERO, 44)
	var ga := group(pm, "Gauge", Vector3(1.2, 1.9, 0.06))
	mesh(ga, "Case", can(0.22, 0.1), "dark", Vector3.ZERO, Vector3(90, 0, 0))
	mesh(ga, "Dial", can(0.19, 0.02), "white", Vector3(0, 0, 0.05), Vector3(90, 0, 0))
	var needle := group(ga, "Needle", Vector3(0, 0, 0.07))
	mesh(needle, "Hand", chunk(Vector3(0.02, 0.15, 0.01), 0.002), "red", Vector3(0, 0.07, 0))
	loop(pm, "Groan", "hum_loop.wav", 4.0, 0.7, 1.6)
	pm.gate = gate
	pm.pit = pit
	pm.vent = jet(g, "ReliefVent", Vector3(-4.4, 4.0, -9.0), Vector3(0, 180, 0), 6.5, 330.0, 9.0)
	pm.vent.editor_description = "Steam across the landing to the control room while the relief valve is open."
	pm.vent.position = Vector3(-5.1, 3.7, -7.2)
	pm.burst_pipe = jet(g, "BurstPipe", Vector3(2.6, 2.2, -8.7), Vector3(-10, -125, 0), 6.0, 420.0, 0.0)
	# The crane.
	var cr := group(g, "Crane", Vector3(0.7, 0, -3.5), "A jib crane. The boom swings freely: push the capstan bars at its foot, or the load. The lever box runs the hoist.")
	block(cr, "Base", Vector3(0.9, 0.3, 0.9), Vector3(0, 0.15, 0), "hazard")
	block(cr, "Mast", Vector3(0.34, 4.3, 0.34), Vector3(0, 2.2, 0), "yellow")
	var boom := Swivel.new()
	boom.inertia = 420.0
	boom.friction = 60.0
	boom.drag = 260.0
	boom.collision_layer = Phys.MACHINES
	boom.collision_mask = 0
	boom.add_to_group("net", true)
	add(cr, boom, "Boom", Vector3(0, 4.3, 0))
	mesh(boom, "Arm", chunk(Vector3(5.4, 0.26, 0.24), 0.05), "yellow", Vector3(2.35, 0, 0))
	mesh(boom, "Weight", chunk(Vector3(0.8, 0.7, 0.7), 0.08), "dark", Vector3(-0.7, -0.05, 0))
	mesh(boom, "Tie", can(0.035, 3.7), "steel", Vector3(1.8, 0.52, 0), Vector3(0, 0, 76))
	mesh(boom, "Post", can(0.09, 1.1), "yellow", Vector3(0, 0.5, 0))
	mesh(boom, "Sleeve", can(0.27, 0.3), "dark", Vector3(0, -3.2, 0))
	mesh(boom, "CapstanA", can(0.05, 2.8), "red", Vector3(0, -3.2, 0), Vector3(0, 0, 90))
	shape(boom, "ArmShape", bx(Vector3(5.4, 0.26, 0.24)), Vector3(2.35, 0, 0))
	shape(boom, "CapstanShape", bx(Vector3(2.8, 0.14, 0.14)), Vector3(0, -3.2, 0))
	var hoist := cable(boom, "Hoist", Vector3(4.8, -0.2, 0), 9.0)
	hoist.base = boom
	hoist.reel_speed = 0.8
	var chook := put(cr, "items/hook", "CraneHook", Vector3(4.8, 1.6, 0)) as Hook
	hoist.hook = chook
	var box := CableControls.new()
	box.cable = hoist
	box.collision_layer = Phys.WORLD | Phys.MACHINES
	add(cr, box, "HoistControls", Vector3(-0.2, 0, 2.6))
	mesh(box, "Stand", can(0.06, 1.0), "dark", Vector3(0, 0.5, 0))
	mesh(box, "Box", chunk(Vector3(0.4, 0.3, 0.3), 0.04), "yellow", Vector3(0, 1.1, 0))
	mesh(box, "Lever", can(0.025, 0.3), "red", Vector3(0.05, 1.35, 0), Vector3(20, 0, 0))
	shape(box, "Shape", bx(Vector3(0.42, 1.3, 0.32)), Vector3(0, 0.65, 0))


func _loose(m: Node3D) -> void:
	var g := group(m, "Loose", Vector3.ZERO, "Everything that isn't nailed down.")
	put(g, "items/motor", "Motor", Vector3(5.5, -3.25, -3.5))
	put(g, "items/brain", "Brain", Vector3(-13.2, 4.11, -5), Vector3(0, -90, 0))
	put(g, "items/duck", "Duck", Vector3(-12.8, -0.6, 2.2), Vector3(0, -120, 0))
	put(g, "items/portrait", "Portrait", Vector3(-7.4, 3.5, -1.0), Vector3(-12, 180, 0))
	put(g, "items/coffee", "Coffee", Vector3(-12.6, 3.4, -9.2), Vector3(0, 180, 0))
	for i in 4:
		put(g, "items/gauge", "Gauge%d" % (i + 1), [Vector3(9.8, -3.7, -0.2), Vector3(3.0, -3.7, 0.3), Vector3(-12.4, -0.2, 7.5), Vector3(-7.2, 4.1, -5.7)][i], Vector3(0, i * 70, 0))
	# The crew's tools, by the truck.
	put(g, "items/wrench", "Wrench", Vector3(2.6, 0.9, 27.2), Vector3(0, 40, 90))
	put(g, "items/blaster", "Blaster", Vector3(3.6, 1.15, 27.2))
	for i in 3:
		put(g, "items/jack", "Jack%d" % (i + 1), Vector3(2.4 + i * 0.7, 0.6, 28.6))
	var rack := block(g, "ToolBench", Vector3(2.0, 0.7, 0.8), Vector3(3.1, 0.35, 27.2), "wood")
	rack.editor_description = "The tools start here."
	var win := put(g, "items/winch", "Winch", Vector3(-1.2, 0.35, 21.6 + 4.0)) as Winch
	var hk := put(g, "items/hook", "WinchHook", Vector3(-1.2, 0.2, 24.9)) as Hook
	m.set_editable_instance(win, true)
	(win.get_node("Cable") as Cable).hook = hk
	(win.get_node("Cable") as Cable).base = win
	put(g, "items/cart", "Cart", Vector3(1.4, 0.36, 25.6), Vector3(0, 0, 0))
	for i in 5:
		put(g, "items/crate", "Crate%d" % (i + 1), [Vector3(12.6, 0.4, 6.6), Vector3(12.5, 1.12, 6.7), Vector3(-8.0, -1.1, 1.2), Vector3(-12.9, 0.4, -1.4), Vector3(4.6, 0.4, 6.9)][i], Vector3(0, i * 23, 0))
	for i in 5:
		put(g, "items/barrel", "Barrel%d" % (i + 1), [Vector3(12.9, 0.5, -8.6), Vector3(12.1, 0.5, -9.1), Vector3(-9.0, -1.0, 1.3), Vector3(5.6, 0.5, 7.0), Vector3(9.9, -3.5, -5.0)][i])
	for i in 7:
		put(g, "items/rubble", "Rubble%d" % (i + 1), [Vector3(-3.0, 5.62, 1.5), Vector3(1.5, 5.65, 1.5), Vector3(8.0, 5.62, 6.5), Vector3(3.5, 5.62, -8.5), Vector3(10.0, 5.8, 1.5), Vector3(-3.0, 5.65, -3.5), Vector3(-9, 6.02, 5.0)][i], Vector3(0, i * 40, 0))
