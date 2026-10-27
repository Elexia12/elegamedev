class_name Bolt
extends Node3D
## One bolt of a Mounting (its grandparent: Mounting/Bolts/Bolt). Aim the
## wrench at it and hold LMB: it turns and backs out over the Mounting's
## `bolt_time`, then it's gone. One wrench per bolt, so two crew on two bolts
## work in parallel. Local +Z points out of the surface it's screwed into.
## `progress` is set by the Mounting (host) and replicated through it; every
## peer draws the bolt from it. The turning and backing out is the stand-in
## for a proper unscrew animation.

## How far the head backs out (m) by the time it's undone.
@export var backout := 0.03
## Turns of the head while it's undone (visual).
@export var turns := 3.0

## 0 = tight, 1 = out.
var progress := 0.0
## Host: the physics frame a wrench last worked it (one wrench per bolt).
var worked_frame := -1

@onready var mounting: Mounting = get_parent().get_parent() as Mounting
@onready var mesh: Node3D = $Mesh
@onready var point: InteractPoint = $Point
var _mesh_home := Transform3D.IDENTITY


func _ready() -> void:
	_mesh_home = mesh.transform


func is_out() -> bool:
	return progress >= 1.0


func _process(_delta: float) -> void:
	var out := is_out() or (mounting != null and mounting.released)
	visible = not out
	point.active = not out
	var spin := Basis(Vector3.BACK, -progress * TAU * turns)
	mesh.transform = Transform3D(spin * _mesh_home.basis, _mesh_home.origin + Vector3.BACK * backout * progress)
