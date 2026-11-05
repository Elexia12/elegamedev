class_name CrewTool
extends Node
## Base class for the hand tools. They are children of the player's Tools node,
## and their order there is the hotkey order.
##
## Owner side: primary() and secondary() turn clicks into Mission requests.
## Host side: host_start() and host_stop() run continuous effects (reeling,
## blasting) using the crew member's replicated aim.

@export var display_name := "TOOL"
@export var color := Color.WHITE
## This tool's own model (a child of Head/Camera3D/ToolModel), shown while it's selected.
@export var model: Node3D
## How far from the model's centre the palm rests on it (m).
@export var grip_radius := 0.05
## Without one, the player holds a box of this size, in `color`.
@export var model_size := Vector3(0.1, 0.1, 0.3)
## InteractPoint kinds this tool works on (used for "switch to …" hints).
@export var handles: PackedStringArray = []

@export_group("Working it")
## How the tool moves while you work with it (holding the button on something),
## back and forth around `work_pivot` (in ToolModel's space): a wrench swings around
## the bolt it's on. Swing is a turn in radians (x, y, z), push a move in metres.
@export var work_pivot := Vector3.ZERO
@export var work_swing := Vector3.ZERO
@export var work_push := Vector3.ZERO
## Strokes per second.
@export var work_rate := 1.5
## A part of the model that moves on its own as you work it (the ratchet's lever),
## turning by `work_part_swing` (radians) each stroke.
@export var work_part: Node3D
@export var work_part_swing := Vector3.ZERO
@export_group("")

var crew: CrewMember


func _ready() -> void:
	crew = get_parent().get_parent() as CrewMember


func handles_point(target: InteractPoint) -> bool:
	return target != null and target.kind in handles


## Owner: LMB pressed. `target` is the aimed InteractPoint or null.
func primary(_target: InteractPoint) -> void:
	pass


## Owner: RMB pressed.
func secondary(_target: InteractPoint) -> void:
	pass


## Owner: HUD text for an InteractPoint this tool handles.
func prompt(_target: InteractPoint) -> String:
	return ""


## Owner: HUD text for whatever surface the crosshair is on (no InteractPoint).
func surface_prompt() -> String:
	return ""


## Owner: HUD text for what this tool does to the aimed Prop ("" = nothing).
## Shown after the Prop's own [E] prompt.
func prop_prompt(_p: Prop) -> String:
	return ""


## Owner: the player switched to another tool.
func deselected() -> void:
	pass


## The "hold" kinds this tool runs on the host (see CrewMember.set_hold).
func hold_kinds() -> PackedStringArray:
	return []


## Host: begin a continuous effect requested by this player.
func host_start(_path: String, _v: Vector3, _f: float) -> void:
	pass


## Host: end it.
func host_stop() -> void:
	pass
