class_name Dangle
extends Node3D
## A loose end that swings: the hook on a strap, a cable end, a tag on a keyring.
## Put the parts that hang under this node, with the node where they're attached.
## It doesn't hang under gravity (the pose it rests in is the one in the scene);
## it lags behind when what it hangs from moves or turns, swings past, and settles.
## Looks only: nothing it touches feels it.

## Which way the loose end points from where it's attached, and how far (m).
@export var tip := Vector3(0, 0, -0.08)
## How hard it springs back to its rest pose, and how quickly the swing dies down.
@export var stiffness := 220.0
@export var damping := 10.0
## How much a jolt swings it: higher, it's floppier.
@export var looseness := 0.6
## It won't swing further than this (radians).
@export var max_angle := 0.7

var _rest := Basis.IDENTITY
var _angle := Vector3.ZERO
var _spin := Vector3.ZERO
var _last := Vector3.ZERO
var _last_v := Vector3.ZERO
var _started := false


func _ready() -> void:
	_rest = basis


func _process(delta: float) -> void:
	var parent := get_parent() as Node3D
	if parent == null or delta <= 0.0:
		return
	# Where the end would be if it moved stiffly with what it hangs from.
	var at := parent.global_transform * (position + _rest * tip)
	if not _started or not is_visible_in_tree():
		_started = is_visible_in_tree()
		_last = at
		_last_v = Vector3.ZERO
		_angle = Vector3.ZERO
		_spin = Vector3.ZERO
		basis = _rest
		return
	var dt := minf(delta, 1.0 / 30.0)
	var v := (at - _last) / dt
	var a := (v - _last_v) / dt
	_last = at
	_last_v = v
	# What it hangs from speeds up: the end, left behind, turns the other way.
	var local_a := parent.global_basis.orthonormalized().inverse() * a
	var arm := _rest * tip
	var push := arm.cross(-local_a) / maxf(arm.length_squared(), 0.0001) * looseness
	_spin += (push - _angle * stiffness - _spin * damping) * dt
	_angle += _spin * dt
	if _angle.length() > max_angle:
		_angle = _angle.normalized() * max_angle
		_spin *= 0.5
	basis = Basis(_angle.normalized(), _angle.length()) * _rest if _angle.length() > 0.0001 else _rest
