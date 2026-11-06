class_name Vitals
extends Node
## Health and passing out, run by the owning peer. Hits and falls hurt, and so does
## water over your head (you run out of air). After `regen_delay` without getting hurt,
## it slowly comes back. At zero, whatever took it there, you pass out. A really hard
## hit flattens you whatever is left (CrewMember._receive_knock).
## (It used to be stamina, drained by every effort: sprinting, carrying, pushing. The
## owner found that too punishing and it was removed on 2026-11-05; git log has it.)
##
## You stay where you fell. You come round by yourself after `wake_time`, or
## sooner if a teammate revives you; alone in the mission, [R] gets you up.
## Underwater you don't come round: after `drown_time` you respawn at the start.
## `knocked` is replicated so everyone sees you go down, and `hurts` so everyone
## hears it when you get hurt.

signal knocked_out(reason: String)
## Respawned at the start.
signal recovered

@export var health_max := 100.0
## Healed per second, once you've gone `regen_delay` seconds without getting hurt.
@export var regen_rate := 3.0
@export var regen_delay := 6.0
## Badly hurt (below this share), you breathe hard and the view starts to swim.
@export_range(0.0, 1.0) var heavy_below := 0.3
## Healing below this share, you can be heard getting your breath back.
@export_range(0.0, 1.0) var recover_below := 0.6
@export_group("Damage")
## Per kg·m/s of a hit's momentum (60 kg of rubble falling 2 m: about 37).
@export var hit_damage := 0.1
## Landing faster than this hurts (m/s): 7 is about a 2.5 m drop.
@export var fall_safe_speed := 7.0
## Per m/s faster than that (off the 3.5 m mezzanine: about 16; 6 m: about 46).
@export var fall_damage := 12.0
## Landing in water at least this deep (m) doesn't hurt.
@export var fall_water_depth := 0.8
## Per second with your head underwater (10 s of air from full health).
@export var drown_damage := 10.0
## Hurt by less than this, nobody hears it (a scrape, a breath of water).
@export var hurt_sound_from := 3.0
@export_group("Passed out")
## Seconds until you come round by yourself.
@export var wake_time := 30.0
## Seconds underwater until you respawn at the start.
@export var drown_time := 30.0
## What you come round with.
@export var wake_health := 35.0

var health := 100.0
var knocked := false
## How loud each breathing sound is, 0..1 in steps; only one plays at a time
## (replicated, so everyone near you hears it).
var heavy := 0.0
var catching_breath := 0.0
## How many times this crew member has been hurt (replicated: each peer plays the
## hit sound when it goes up).
var hurts := 0
var crew: CrewMember
var _since_hurt := 0.0
var _out_time := 0.0


func _ready() -> void:
	crew = get_parent() as CrewMember
	health = health_max
	_since_hurt = regen_delay


## Owner: pass out now.
func knock_out(reason: String) -> void:
	if knocked:
		return
	knocked = true
	_out_time = 0.0
	knocked_out.emit(reason)


## Owner: get hurt by this much.
func damage(amount: float, reason := "") -> void:
	if knocked or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	_since_hurt = 0.0
	if amount >= hurt_sound_from:
		hurts += 1
	if health <= 0.0:
		knock_out(reason if reason != "" else "%s passed out" % crew.display_name)


## Owner: a hit with this momentum (kg·m/s).
func take_hit(momentum: float) -> void:
	damage(momentum * hit_damage, "%s was knocked out" % crew.display_name)


## Owner: landed at this speed (m/s, downward) in water this deep (m).
func land(speed: float, water_depth: float) -> void:
	if water_depth >= fall_water_depth or speed <= fall_safe_speed:
		return
	damage((speed - fall_safe_speed) * fall_damage, "%s fell and passed out" % crew.display_name)


## Owner: come round where you lie (by yourself, or a teammate revived you).
func wake_up() -> void:
	if not knocked:
		return
	knocked = false
	health = wake_health
	_since_hurt = 0.0


## Owner: which breathing sound fits right now.
func _update_breathing(under: bool) -> void:
	var left := health / health_max
	if under:
		_set_breathing(0.0, 0.0)
	elif left < heavy_below:
		_set_breathing(lerpf(1.0, 0.6, left / heavy_below), 0.0)
	elif _since_hurt >= regen_delay and left < recover_below:
		_set_breathing(0.0, clampf((recover_below - left) / recover_below * 1.5, 0.0, 1.0))
	else:
		_set_breathing(0.0, 0.0)


func _set_breathing(heavy_level: float, catching_level: float) -> void:
	heavy = snappedf(heavy_level, 0.1)
	catching_breath = snappedf(catching_level, 0.1)


func _head_underwater() -> bool:
	var head := crew.head.global_position
	return crew.mission.water_surface_at(head) > head.y


func _physics_process(delta: float) -> void:
	if crew.mission == null or not crew.is_multiplayer_authority():
		return
	var under := _head_underwater()
	if knocked:
		_set_breathing(0.0, 0.0)
		_out_time += delta
		if under and _out_time >= drown_time:
			knocked = false
			health = health_max
			recovered.emit()
		elif not under and _out_time >= wake_time:
			wake_up()
		return
	if under:
		damage(drown_damage * delta, "%s blacked out underwater" % crew.display_name)
	else:
		_since_hurt += delta
		if _since_hurt >= regen_delay:
			health = minf(health_max, health + regen_rate * delta)
	_update_breathing(under)
