class_name Vitals
extends Node
## Stamina and passing out, run by the owning peer. Stamina is your health:
## sprinting, jumping, swimming, working a tool and straining against real
## weight drain it (CrewMember.exertion), hits take a bite, and with your head
## underwater it drains fast and doesn't come back, so a tired player has less
## air. At zero, whatever took it there, you pass out. A really hard hit flattens
## you whatever is left.
##
## You stay where you fell. You come round by yourself after `wake_time`, or
## sooner if a teammate revives you; alone in the mission, [R] gets you up.
## Underwater you don't come round: after `drown_time` you respawn at the start.
## `knocked` is replicated so everyone sees you go down.

signal knocked_out(reason: String)
## Respawned at the start.
signal recovered

@export var stamina_max := 100.0
## Regained per second once you've stopped exerting yourself.
@export var recover_rate := 14.0
## Seconds of no exertion before it starts coming back.
@export var recover_delay := 1.0
## While you exert yourself, the strain starts to show below this share of
## stamina, and it builds from there.
@export_range(0.0, 1.0) var strain_below := 0.6
## Below this share the strain gives way to heavy breathing, heaviest at zero.
@export_range(0.0, 1.0) var heavy_below := 0.3
## Resting below this share, you can be heard getting your breath back.
@export_range(0.0, 1.0) var recover_below := 0.6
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
var knocked := false
## How loud each breathing sound is, 0..1 in steps; only one plays at a time
## (replicated, so everyone near you hears it).
var strain := 0.0
var heavy := 0.0
var catching_breath := 0.0
var crew: CrewMember
var _rest := 0.0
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
	knocked_out.emit(reason)


## Owner: a one-off cost (a jump, a hit).
func spend(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)
	_rest = recover_delay


## Owner: a hit with this momentum.
func take_hit(momentum: float) -> void:
	spend(momentum * hit_cost)


## Owner: come round where you lie (by yourself, or a teammate revived you).
func wake_up() -> void:
	if not knocked:
		return
	knocked = false
	stamina = wake_stamina
	_rest = recover_delay


## Owner: which breathing sound fits right now. Heavy comes in strong as the
## strain stops.
func _update_breathing(under: bool, exerting: bool) -> void:
	var left := stamina / stamina_max
	if under:
		_set_breathing(0.0, 0.0, 0.0)
	elif not exerting:
		_set_breathing(0.0, 0.0, clampf((recover_below - left) / recover_below * 1.5, 0.0, 1.0))
	elif left < heavy_below:
		_set_breathing(0.0, lerpf(1.0, 0.6, left / heavy_below), 0.0)
	else:
		_set_breathing(clampf((strain_below - left) / (strain_below - heavy_below), 0.0, 1.0), 0.0, 0.0)


func _set_breathing(strain_level: float, heavy_level: float, catching_level: float) -> void:
	strain = snappedf(strain_level, 0.1)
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
		_set_breathing(0.0, 0.0, 0.0)
		_out_time += delta
		if under and _out_time >= drown_time:
			knocked = false
			stamina = stamina_max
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
	_update_breathing(under, effort > 0.0 or _rest > 0.0)
	if stamina <= 0.0:
		stamina = 0.0
		knock_out("%s blacked out underwater" % crew.display_name if under else "%s passed out" % crew.display_name)
