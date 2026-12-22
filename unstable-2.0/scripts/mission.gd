class_name Mission
extends Node3D
## Root of the level: one run of the job. It spawns the crew, sends the host's world to the
## clients, plays one-off sounds, and works out how it went.
##
## Replication, host to clients:
##   - poses (crew parts and props) 30 times a second, unreliable: a late one is worthless;
##   - everything else, each node in group "net" through net_get()/net_set(), only when it
##     changes, reliable;
##   - one-off sounds and "-$120" pops, unreliable.
## Clients send nothing but their input (Crew._send_input).

const CONTROLS := "WASD move · Shift sprint · Space jump
LMB / RMB left / right hand (hold) · [E] [R] use what you hold or look at
[F] throw or shove · [Z] go limp · [C] camera · [Tab] job sheet"
const SEND_EVERY := 2
const SOUNDS := {
	"crate": "impact_crate.tres", "light_metal": "impact_light_metal.tres", "heavy_metal": "impact_heavy_metal.tres",
	"concrete": "impact_concrete.tres", "crunch": "damage_crunch.tres", "hurt": "hurt_hit.tres", "shove": "footstep_concrete.tres",
	"snap": "crack_snap.tres", "crack": "crack_snap.tres", "bolt": "bolt_free.wav", "ratchet": "brake_clunk.wav", "jack": "jack_seat.wav",
	"hook": "jack_seat.wav", "clamp": "brake_clunk.wav", "collapse": "collapse.wav", "burst": "pipe_burst.wav",
	"tremor": "tremor_rumble.wav", "groan": "deck_groan.tres", "horn": "jack_release.wav",
}

@export var crew_scene: PackedScene

var synced: Array[Prop] = []
var decks: Array[Deck] = []
var net_nodes: Array[Node] = []
var incidents: Array[String] = []
var clock := 0.0
## Somebody has set foot in the station: the clock runs.
var started := false
var over := false
var sinking := false
var _tick := 0
var _sent := {}
var _streams := {}

var shake: float:
	get: return station.shake

@onready var station: Station = %Station
@onready var truck: Truck = %Truck
@onready var crew_root: Node3D = %Crew
@onready var spawns: Node3D = %Spawns


static func of(n: Node) -> Mission:
	var p := n
	while p and not p is Mission:
		p = p.get_parent()
	return p as Mission


static func clock_text(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


func _ready() -> void:
	for n in find_children("*", "", true, false):
		if n is Prop:
			synced.append(n)
		elif n is Deck:
			decks.append(n)
		if n.has_method("net_get"):
			net_nodes.append(n)
	for k in SOUNDS:
		_streams[k] = load("res://audio/sfx/" + SOUNDS[k])
	if multiplayer.is_server():
		truck.gone.connect(_finish)
		multiplayer.peer_disconnected.connect(_on_peer_left)
		_add_member(1)
	else:
		_hello.rpc_id(1)


# --- The crew ---------------------------------------------------------------------------

## A client has the level: give them a body and everything they missed.
@rpc("any_peer", "call_remote", "reliable")
func _hello() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	_add_member(id)
	var all := {}
	for i in net_nodes.size():
		all[i] = net_nodes[i].net_get()
	_state.rpc_id(id, all)


func _add_member(id: int) -> void:
	if crew_root.has_node(str(id)):
		return
	var c := crew_scene.instantiate() as Crew
	c.name = str(id)
	c.position = spawn_point(crew_root.get_child_count())
	crew_root.add_child(c, true)


func _on_peer_left(id: int) -> void:
	var c := crew_root.get_node_or_null(str(id)) as Crew
	if c:
		c.release(Crew.LEFT)
		c.release(Crew.RIGHT)
		for p in synced:
			c._collide_with(p, true)
		incident("%s disconnected" % c.title())
		c.queue_free()


func spawn_point(i: int) -> Vector3:
	return (spawns.get_child(i % spawns.get_child_count()) as Node3D).global_position


func members() -> Array[Crew]:
	var out: Array[Crew] = []
	for c in crew_root.get_children():
		if c is Crew and not c.is_queued_for_deletion():
			out.append(c)
	return out


func local_member() -> Crew:
	return crew_root.get_node_or_null(str(multiplayer.get_unique_id())) as Crew


# --- What the world is like at a point ----------------------------------------------------

func running() -> bool:
	return not over


func up_at(p: Vector3) -> Vector3:
	return station.up_at(p)


func water_at(p: Vector3) -> float:
	var y := -INF
	for f: Flood in get_tree().get_nodes_in_group("floods"):
		if is_ancestor_of(f):
			y = maxf(y, f.surface_at(p))
	return y


func depth_at(p: Vector3) -> float:
	return water_at(p) - p.y


# --- One-offs ---------------------------------------------------------------------------

func incident(text: String) -> void:
	if multiplayer.is_server() and incidents.size() < 12:
		incidents.append("%s  %s" % [clock_text(clock), text])


func sound(kind: String, at: Vector3, loud := 1.0) -> void:
	_sound.rpc(kind, at, loud)


@rpc("authority", "call_local", "unreliable")
func _sound(kind: String, at: Vector3, loud: float) -> void:
	var s := AudioStreamPlayer3D.new()
	s.stream = _streams.get(kind)
	s.volume_db = linear_to_db(clampf(loud, 0.05, 1.0)) + (6.0 if kind in ["collapse", "tremor", "groan", "horn"] else 0.0)
	s.unit_size = 25.0 if kind in ["collapse", "tremor", "groan", "horn", "burst"] else 6.0
	add_child(s)
	s.global_position = at
	s.finished.connect(s.queue_free)
	s.play()


## Salvage got knocked: say what it cost, where it happened.
func loss(cost: int, at: Vector3) -> void:
	if cost > 0:
		_loss.rpc(cost, at)


@rpc("authority", "call_local", "unreliable")
func _loss(cost: int, at: Vector3) -> void:
	_sound("crunch", at, 0.8)
	var l := Label3D.new()
	l.text = "-$%d" % cost
	l.modulate = Color("ff5a4d")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 72
	l.outline_size = 20
	l.pixel_size = 0.004
	add_child(l)
	l.global_position = at + Vector3.UP * 0.5
	var t := l.create_tween()
	t.tween_property(l, "global_position:y", at.y + 1.6, 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	t.tween_property(l, "modulate:a", 0.0, 0.4)
	t.tween_callback(l.queue_free)


# --- Running ----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or over:
		return
	if not started:
		for c in members():
			if c.torso.global_position.z < 12.0:
				started = true
	else:
		clock += delta
	_tick += 1
	if _tick % SEND_EVERY == 0 and not multiplayer.get_peers().is_empty():
		_send()


## Host: the station's lost. The truck goes, ready or not.
func sink() -> void:
	sinking = true
	truck.hurry(40.0)


func _finish() -> void:
	if over:
		return
	over = true
	var main := get_tree().root.get_node_or_null("Main")
	if main:
		main.show_results.rpc(results())


func results() -> Dictionary:
	var got := truck.cargo()
	var total := 0
	var worth := 0
	var lines: Array[String] = []
	var target: Prop
	var all_got := true
	for p in synced:
		if p.value <= 0:
			continue
		worth += p.value
		if p.is_target:
			target = p
		if p in got:
			total += p.worth()
			lines.append("%s  $%d  (%d%%)" % [p.title, p.worth(), roundi(p.condition * 100.0)])
		elif p.value >= 700:
			all_got = false
	var main_job := target in got
	var notes: Array[String] = []
	var left := 0
	for c in members():
		if not truck.aboard(c):
			left += 1
			notes.append("%s was left behind" % c.title())
	var outcome := "FULL RECOVERY" if main_job and all_got else "SUCCESSFUL RECOVERY" if main_job else "PARTIAL RECOVERY" if total > 0 else "FAILURE"
	return {
		"outcome": outcome,
		"outcome_color": {"FULL RECOVERY": "#ffd166", "SUCCESSFUL RECOVERY": "#7ddf8a", "PARTIAL RECOVERY": "#ffb347"}.get(outcome, "#ff6a55"),
		"subtitle": "Nobody made it to the truck" if left > 0 and left == members().size() else "",
		"value_text": "$%d of $%d" % [total, worth], "duration": clock,
		"objectives": [["Bring back %s" % (target.title if target else "cargo"), main_job]],
		"cargo": lines, "cargo_title": "In the truck", "notes": notes, "incidents": incidents,
	}


# --- Replication ------------------------------------------------------------------------

static func put_pos(b: StreamPeerBuffer, p: Vector3) -> void:
	for i in 3:
		b.put_16(clampi(roundi(p[i] * 400.0), -32767, 32767))


static func get_pos(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_16(), b.get_16(), b.get_16()) / 400.0


static func put_rot(b: StreamPeerBuffer, q: Quaternion) -> void:
	q = q.normalized()
	if q.w < 0.0:
		q = -q
	b.put_16(roundi(q.x * 32767.0))
	b.put_16(roundi(q.y * 32767.0))
	b.put_16(roundi(q.z * 32767.0))


static func get_rot(b: StreamPeerBuffer) -> Quaternion:
	var v := Vector3(b.get_16(), b.get_16(), b.get_16()) / 32767.0
	return Quaternion(v.x, v.y, v.z, sqrt(maxf(1.0 - v.length_squared(), 0.0))).normalized()


func _send() -> void:
	var crew := StreamPeerBuffer.new()
	var all := members()
	crew.put_u8(all.size())
	for c in all:
		c.pack(crew)
	_crew.rpc(crew.data_array)
	var b := StreamPeerBuffer.new()
	b.put_half(clock)
	for p in synced:
		put_pos(b, p.global_position)
		put_rot(b, p.quaternion)
	for d in decks:
		put_pos(b, d.global_position)
		put_rot(b, d.quaternion)
	_props.rpc(b.data_array)
	var changed := {}
	for i in net_nodes.size():
		var s: Variant = net_nodes[i].net_get()
		if not _sent.has(i) or _sent[i] != s:
			_sent[i] = s
			changed[i] = s
	if not changed.is_empty():
		_state.rpc(changed)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _crew(data: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	for i in b.get_u8():
		Crew.unpack(b, crew_root.get_node_or_null(str(b.get_32())) as Crew)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _props(data: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	clock = b.get_half()
	for p in synced:
		p.net_pos = get_pos(b)
		p.net_rot = get_rot(b)
	for d in decks:
		d.net_pos = get_pos(b)
		d.net_rot = get_rot(b)


@rpc("authority", "call_remote", "reliable")
func _state(changed: Dictionary) -> void:
	for i: int in changed:
		if i < net_nodes.size():
			net_nodes[i].net_set(changed[i])
