class_name Vitals
extends Node
## Stamina and passing out, run by the owning peer. There's no health: one
## stamina bar pays for everything. Sprinting, jumping, swimming, working a
## tool and straining against real weight drain it (CrewMember.exertion), hits
## take a bite, and with your head underwater it drains fast and doesn't come
## back, so a tired player has less air.
##
## At zero your hands give out first (`spent`): you drop what you carry and let
## go of the trolley, and can't sprint or jump until you've got some back. You
## pass out if you're hit or go underwater while empty, or keep straining
## (`faint_time`). A really hard hit flattens you whatever is left.
##
## You stay where you fell. You come round by yourself after `wake_time`, or
## sooner if a teammate revives you; alone in the mission, [R] gets you up.
## Underwater you don't come round: after `drown_time` you respawn at the start.
## `knocked` is replicated so everyone sees you go down.

signal knocked_out(reason: String)
## Respawned at the start.
signal recovered
## Your hands just gave out.
signal gave_out

@export var stamina_max := 100.0
## Regained per second once you've stopped exerting yourself.
@export var recover_rate := 14.0
## Seconds of no exertion before it starts coming back.
@export var recover_delay := 1.0
## Needed before you can sprint and jump again after running out.
@export var spent_until := 25.0
## Straining this long (s) with nothing left makes you pass out.
@export var faint_time := 2.0
@export_group("Costs")
## Per second of sprinting.
@export var sprint_cost := 9.0
## Per jump.
@export var jump_cost := 8.0
## Per second of swimming upward.
@export var swim_cost := 6.0
## Per second with a tool working (wrench, straps, winch).
@export var tool_cost := 3.0
## Per second at the most your hands can carry: a share of what you lift, squared.
@export var carry_cost := 11.0
## Per second at the most your hands can push: a share of push_force, squared.
## A pair pushing the motor up the tunnel ramp sit near this for ~10 s: about 60%
## of a full bar, so tired from trying it alone first, they may not make it.
@export var push_cost := 6.0
## Efforts below this share of your strength cost nothing (you can walk a crate).
@export_range(0.0, 1.0) var easy_share := 0.4
## Per second with your head underwater (100 / 10 = 10 s of air when fresh).
@export var drown_cost := 10.0
## Per kg·m/s of a hit's momentum.
@export var hit_cost := 0.1
@export_group("Passed out")
## Seconds until you come round by yourself.
@export var wake_time := 30.0
## Seconds underwater until you respawn at the start.
@export var drown_time := 30.0
## What you come round with.
@export var wake_stamina := 35.0

var stamina := 100.0
var spent := false
var knocked := false
var crew: CrewMember
var _rest := 0.0
var _faint := 0.0
var _out_time := 0.0


func _ready() -> void:
	crew = get_parent() as CrewMember
	stamina = stamina_max


## Owner: pass out now.
func knock_out(reason: String) -> void:
	if knocked:
		return
	knocked = true
	_out_time = 0.0
	_faint = 0.0
	knocked_out.emit(reason)


## Owner: a one-off cost (a jump).
func spend(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)
	_rest = recover_delay


## Owner: a hit with this momentum. Hit while empty, you pass out.
func take_hit(momentum: float) -> void:
	if stamina <= 0.0:
		knock_out("%s passed out" % crew.display_name)
	spend(momentum * hit_cost)


## Owner: come round where you lie (by yourself, or a teammate revived you).
func wake_up() -> void:
	if not knocked:
		return
	knocked = false
	stamina = wake_stamina
	spent = stamina < spent_until
	_rest = recover_delay


func _head_underwater() -> bool:
	var head := crew.head.global_position
	return crew.mission.water_surface_at(head) > head.y


func _physics_process(delta: float) -> void:
	if crew.mission == null or not crew.is_multiplayer_authority():
		return
	var under := _head_underwater()
	if knocked:
		_out_time += delta
		if under and _out_time >= drown_time:
			knocked = false
			stamina = stamina_max
			spent = false
			recovered.emit()
		elif not under and _out_time >= wake_time:
			wake_up()
		return
	var effort := crew.exertion() + (drown_cost if under else 0.0)
	if effort > 0.0:
		stamina -= effort * delta
		_rest = recover_delay
	else:
		_rest -= delta
		if _rest <= 0.0:
			stamina = minf(stamina_max, stamina + recover_rate * delta)
	if stamina <= 0.0:
		stamina = 0.0
		if not spent:
			spent = true
			gave_out.emit()
		if under:
			knock_out("%s blacked out underwater" % crew.display_name)
		elif effort > 0.0:
			_faint += delta
			if _faint >= faint_time:
				knock_out("%s passed out" % crew.display_name)
		else:
			_faint = 0.0
	else:
		_faint = 0.0
		if spent and stamina >= spent_until:
			spent = false
