class_name SupportJack
extends Prop
## Portable support jack. Carry it ([E]), stand it upright ([R] while
## carrying), let go, then [E] on it: the Ram extends up until it meets
## whatever is above it (up to `max_reach`), and it's fixed in place. On a
## JackPoint it holds that structure up (the damaged corridor); anywhere else
## it just stands there braced. [E] again retracts it. A big impact on what it holds can make it slip:
## it springs loose and falls over.
## Sounds, on every peer from the replicated `installed` and the ram it
## animates: RamSound runs while the ram moves, SeatSound clunks when it meets
## the structure, ReleaseSound springs when it lets go (retracted or slipped).

## The jack must stand within this angle of vertical to extend (radians).
@export var max_tilt := 0.5
## Ram speed (m/s) at which RamSound is at full level.
@export var ram_sound_speed := 2.0
## Off a jack point, how far the ram can reach up from the top of the jack (m).
@export var max_reach := 3.0

## How far the ram extends while installed (m): the jack point's, or up to what's above.
var _reach := 0.05

var installed := false
var _seated := false
var _was_installed := false

@onready var ram: Node3D = $Ram
@onready var ram_sound: LoopSound = $RamSound
@onready var seat_sound: AudioStreamPlayer3D = $SeatSound
@onready var release_sound: AudioStreamPlayer3D = $ReleaseSound


func _ready() -> void:
	super._ready()
	# Jolt areas don't see static-frozen bodies: freeze kinematic so the
	# JackPoint (and the corridor) still see an installed jack.
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	# Start retracted, so the ram doesn't run (and whir) at mission start.
	ram.scale.y = 0.05


## The JackPoint this jack is standing in, if any.
func jack_point_here() -> JackPoint:
	for jp in get_tree().get_nodes_in_group("jack_points"):
		if jp is JackPoint and mission.is_ancestor_of(jp) and jp.overlaps_body(self):
			return jp
	return null


func is_upright() -> bool:
	return global_basis.y.angle_to(Vector3.UP) < max_tilt


func is_grabbable() -> bool:
	return super.is_grabbable() and not installed


## What [E] does to this jack ("" = just grab it).
func use_prompt(_crew: CrewMember) -> String:
	if installed:
		return "[E] retract the support jack%s" % (" (it's holding the corridor up)" if jack_point_here() else "")
	if is_upright() and linear_velocity.length() < 0.5:
		return "[E] extend the support jack"
	return ""


func use(_player: CrewMember, _target: Node) -> String:
	if installed:
		installed = false
		freeze = false
		sleeping = false
		return "Jack retracted"
	if not is_upright():
		return "Stand the jack upright first ([R] while carrying turns it upright)"
	var jp := jack_point_here()
	installed = true
	freeze = true
	if jp:
		# Square it up on the point so the ram meets the structure.
		global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), Vector3(jp.global_position.x, global_position.y, jp.global_position.z))
		_reach = jp.ram_height
		mission.incident_log.incident("Support jack installed")
		return "Jack extended — it's holding the structure up"
	global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), global_position)
	_reach = _room_above()
	return "Jack extended"


## Host: how far the ram can go up before it meets something (or `max_reach`).
func _room_above() -> float:
	var top := global_position + Vector3.UP * height / 2.0
	var query := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 0.02, top + Vector3.UP * max_reach, 1 | 4)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return maxf((hit.position as Vector3).distance_to(top) if not hit.is_empty() else max_reach, 0.05)


## Host: knocked loose by an impact.
func slip() -> void:
	if not installed:
		return
	installed = false
	freeze = false
	sleeping = false
	apply_impulse(Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)).normalized() * mass * 2.5, global_basis.y * 0.5)
	mission.incident_log.incident("The support jack slipped")


func _process(delta: float) -> void:
	super._process(delta)
	var reach := maxf(_reach if installed else 0.05, 0.05)
	var was := ram.scale.y
	ram.scale.y = lerpf(ram.scale.y, reach, 1.0 - exp(-6.0 * delta))
	ram.position.y = height / 2.0 + ram.scale.y / 2.0
	_update_sound(absf(ram.scale.y - was) / delta, absf(ram.scale.y - reach) < 0.03)
	if installed:
		note = "EXTENDED · holding the corridor" if jack_point_here() else "EXTENDED"
	elif jack_point_here():
		note = "on the jack point · %s" % ("[E] extend" if is_upright() else "stand it upright ([R] while carrying)")
	else:
		note = "[E] extend" if is_upright() else "stand it upright ([R] while carrying)"


func _update_sound(ram_speed: float, ram_home: bool) -> void:
	ram_sound.level = clampf(ram_speed / ram_sound_speed, 0.0, 1.0)
	if installed and ram_home and not _seated:
		seat_sound.play()
	_seated = installed and (_seated or ram_home)
	if _was_installed and not installed:
		release_sound.play()
	_was_installed = installed


func net_get() -> Array:
	return super.net_get() + [installed, _reach]


func net_set(s: Array) -> void:
	super.net_set(s)
	installed = s[s.size() - 2]
	_reach = s[s.size() - 1]
