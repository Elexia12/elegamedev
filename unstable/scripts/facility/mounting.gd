class_name Mounting
extends Node3D
## Bolts holding a piece of salvage in place. The `item` stays dormant (frozen
## in its rack, on its pump base…) until every Bolt under Bolts is out. Each
## bolt is undone on its own: a crew member holds the wrench on it for
## `bolt_time` seconds and it's gone. One wrench per bolt, so two crew on two
## bolts get it off twice as fast. A tremor knocks the wrench off and undoes
## some of that bolt.

@export var item: Prop
@export var display_name := "Mounting bolts"
## Seconds for one wrench to undo one bolt.
@export var bolt_time := 1.0
## Share of a bolt's progress lost when a tremor knocks the wrench off it.
@export var slip_loss := 0.3
## Half-size of the bolt pattern (the 4 Bolts sit at the corners, in this
## node's XY plane, heads facing +Z).
@export var bolt_spread := Vector2(0.3, 0.2)
## How far out of the mounting's plane (its +Z) the bolt heads sit (m): put
## them on the surface they're screwed into, not inside it.
@export var bolt_depth := 0.02
## Size of the bolts (1 = the VFD cabinet's). Heavy hold-downs are bigger.
@export var bolt_scale := 1.0
## Aim radius around each bolt head (m). Keep it under half the gap between
## bolts, so the crosshair picks one.
@export var bolt_aim_radius := 0.1

var released := false
var mission: Mission
var bolts: Array[Bolt] = []

@onready var ratchet_sound: LoopSound = get_node_or_null("RatchetSound")
@onready var bolt_sound: AudioStreamPlayer3D = get_node_or_null("BoltSound")
var _heard_turned := 0.0
var _heard_out := 0
var _ratchet_hold := 0.0


func _ready() -> void:
	add_to_group("net")
	mission = Mission.of(self)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for c in $Bolts.get_children():
		var b := c as Bolt
		var i := bolts.size()
		if i < corners.size():
			b.position = Vector3(corners[i].x * bolt_spread.x, corners[i].y * bolt_spread.y, bolt_depth)
		b.scale = Vector3.ONE * bolt_scale
		var shape := b.get_node("Point/Shape") as CollisionShape3D
		shape.shape = shape.shape.duplicate()
		(shape.shape as SphereShape3D).radius = bolt_aim_radius
		bolts.append(b)
	_heard_out = bolts_out()


func bolts_out() -> int:
	var n := 0
	for b in bolts:
		if b.is_out():
			n += 1
	return n


func bolts_left() -> int:
	return bolts.size() - bolts_out()


## Host: one crew member's wrench works `bolt` for `delta` seconds. Returns
## false when the hold should end: the bolt is out, or the wrench slipped.
func work(bolt: Bolt, delta: float) -> bool:
	if released or bolt.is_out():
		return false
	if mission.tremors.shake > 0.45:
		bolt.progress = maxf(0.0, bolt.progress - slip_loss)
		return false
	var frame := Engine.get_physics_frames()
	if bolt.worked_frame == frame:
		return true  # someone else's wrench is already on this one
	bolt.worked_frame = frame
	bolt.progress = minf(1.0, bolt.progress + delta / bolt_time)
	if bolt.is_out():
		if bolts_left() == 0:
			_release()
		return false
	return true


func _release() -> void:
	released = true
	if item:
		item.wake()
		mission.incident_log.incident("%s unbolted" % item.display_name)


func _process(delta: float) -> void:
	_update_sound(delta)
	if item and not item.is_locked():
		item.note = "" if released else "bolted · %d bolts left (WRENCH)" % bolts_left()


## Every peer: the wrench ratchets while a bolt is turning (replicated
## progress arrives in steps, so it holds on briefly), and each bolt clinks
## as it comes out.
func _update_sound(delta: float) -> void:
	var turned := 0.0
	for b in bolts:
		turned += b.progress
	if turned > _heard_turned + 0.0001:
		_ratchet_hold = 0.25
	_heard_turned = turned
	_ratchet_hold -= delta
	if ratchet_sound:
		ratchet_sound.level = 1.0 if _ratchet_hold > 0.0 and not released else 0.0
	var out := bolts_out()
	if out > _heard_out and bolt_sound:
		bolt_sound.play()
	_heard_out = out


func net_get() -> Array:
	var p := PackedFloat32Array()
	for b in bolts:
		p.append(b.progress)
	return [p, released]


func net_set(s: Array) -> void:
	var p: PackedFloat32Array = s[0]
	for i in mini(p.size(), bolts.size()):
		bolts[i].progress = p[i]
	released = s[1]
