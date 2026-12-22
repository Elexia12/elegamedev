class_name Prop
extends RigidBody3D
## Anything loose in the station: salvage, tools, junk. The host simulates it; clients draw
## a frozen copy that follows. Knocks (a sudden change of speed) cost salvage its condition.
## It floats or sinks by `buoyancy`. With a `mount_strength` it starts bolted down: undo it
## with a wrench, or pull harder than the bolts hold and rip it out.

signal broke_loose(ripped: bool)

@export var title := ""
## What it's worth undamaged. 0 = not salvage.
@export var value := 0
## The thing the crew was sent for.
@export var is_target := false
## Speed change (m/s) it shrugs off, and % lost for each m/s past that.
@export var toughness := 3.0
@export var fragility := 4.0
## Lift under water as a share of its weight: under 1 sinks, over 1 floats.
@export var buoyancy := 0.5
## Ruined by water, this many % a second.
@export var water_damage := 0.0
## Pull (N) that rips it off its mounting. 0 = loose from the start.
@export var mount_strength := 0.0
## What it sounds like: crate, light_metal, heavy_metal, concrete.
@export var sound := "light_metal"

var condition := 1.0
var mounted := false
var unscrewed := 0.0
## Hands on it (host).
var holders := 0
## Rough size: centre to corner.
var radius := 0.3

var mission: Mission
var half := Vector3.ONE * 0.2
var net_pos := Vector3.ZERO
var net_rot := Quaternion.IDENTITY
var _was := Vector3.ZERO
var _home := Transform3D()
var _tugged := 0.0
var _rip := 0.0
var _calm := 1.0
var _quiet := 0.0
var _label: Label3D


func _enter_tree() -> void:
	mission = Mission.of(self)


func _ready() -> void:
	_home = global_transform
	net_pos = global_position
	net_rot = quaternion
	var box := AABB()
	for c in find_children("*", "CollisionShape3D", false):
		var b: AABB = c.transform * (c.shape as Shape3D).get_debug_mesh().get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	half = box.size * 0.5
	radius = half.length()
	mounted = mount_strength > 0.0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	if mounted:
		freeze = true
	if mission and not multiplayer.is_server():
		freeze = true
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if value > 0:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.top_level = true
		_label.font_size = 40
		_label.pixel_size = 0.004
		_label.outline_size = 14
		_label.visible = false
		add_child(_label)


func on_grabbed(_by: Crew) -> void:
	sleeping = false


func on_released(_by: Crew) -> void:
	pass


## While it's bolted down, pulls add up on the bolts instead of moving it.
func tug(f: Vector3, _p: Vector3) -> bool:
	if mounted:
		_tugged += f.length()
	return mounted


func _physics_process(delta: float) -> void:
	if mission == null or not multiplayer.is_server():
		return
	if mounted:
		_rip = _rip + delta if _tugged > mount_strength else maxf(_rip - delta, 0.0)
		_tugged = 0.0
		if _rip > 0.4:
			damage(12.0)
			come_loose(true)
		return
	if freeze:
		_was = Vector3.ZERO
		return
	if not sleeping:
		_feel_knocks(delta)
	_float(delta)
	if global_position.y < -20.0:
		mission.incident("%s was lost, then found" % (title if title else "Something"))
		global_transform = _home
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		reset_physics_interpolation()
		_calm = 1.0


## The bolts are out (a wrench), or gave way.
func come_loose(ripped: bool) -> void:
	if not mounted:
		return
	mounted = false
	freeze = false
	_calm = 0.3
	mission.sound("snap" if ripped else "bolt", global_position)
	broke_loose.emit(ripped)


func _feel_knocks(delta: float) -> void:
	var hit := (linear_velocity - _was).length()
	_was = linear_velocity
	_calm = maxf(_calm - delta, 0.0)
	_quiet = maxf(_quiet - delta, 0.0)
	if _calm > 0.0 or hit < 1.0:
		return
	if _quiet <= 0.0:
		_quiet = 0.12
		mission.sound(sound, global_position, clampf(hit / 7.0, 0.1, 1.0))
	if hit > toughness:
		damage((hit - toughness) * fragility)
		mission.station.jolt(hit * mass)


func damage(percent: float) -> void:
	if value <= 0 or percent <= 0.0 or condition <= 0.0:
		return
	var before := worth()
	condition = maxf(condition - percent * 0.01, 0.0)
	if percent > 1.0:
		mission.loss(before - worth(), global_position)


func worth() -> int:
	return int(value * condition / 10.0) * 10


func _float(delta: float) -> void:
	var surface := mission.water_at(global_position)
	if surface == -INF or surface < global_position.y - radius:
		return
	if water_damage > 0.0 and surface > global_position.y:
		condition = maxf(condition - water_damage * 0.01 * delta, 0.0)
	var under := false
	# Lift at four corners, so a raft rocks and rights itself.
	for c in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		var at := to_global(c * half * 0.8)
		var tall := maxf(minf(half.y, radius) * 2.0, 0.15)
		var sub := clampf((surface - at.y + tall * 0.5) / tall, 0.0, 1.0)
		if sub <= 0.0:
			continue
		under = true
		var v := Phys.velocity_at(self, at)
		apply_force((Vector3.UP * 9.8 * buoyancy - v * 1.1) * sub * mass * 0.25, at - global_position)
	if under:
		sleeping = false


## The wrench: undo the bolts. 1 = out.
func unscrew(amount: float) -> void:
	if mounted:
		unscrewed += amount
		if unscrewed >= 1.0:
			come_loose(false)


func look_prompt() -> String:
	if mounted:
		return "Bolted down. Wrench it off, or pull really hard"
	if title == "":
		return ""
	return "%s  $%d" % [title, worth()] if value > 0 else title


func _process(delta: float) -> void:
	if mission == null:
		return
	if not multiplayer.is_server():
		var t := 1.0 - exp(-22.0 * delta)
		if global_position.distance_to(net_pos) > 5.0:
			global_position = net_pos
		global_position = global_position.lerp(net_pos, t)
		quaternion = quaternion.slerp(net_rot, t).normalized()
	if _label:
		var me := mission.local_member()
		var near := me != null and me.torso.global_position.distance_to(global_position) < 3.5 + radius
		_label.visible = near and not (me.held(0) == self or me.held(1) == self)
		if near:
			_label.global_position = global_position + Vector3.UP * (radius + 0.25)
			_label.text = "%s\n$%d" % [title, worth()]
			_label.modulate = Color("ffd166") if condition > 0.6 else Color("ff7a4d")


func net_get() -> Variant:
	return [snappedf(condition, 0.01), mounted, snappedf(unscrewed, 0.05)]


func net_set(s: Variant) -> void:
	condition = s[0]
	mounted = s[1]
	unscrewed = s[2]
