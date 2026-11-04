class_name CrewHand
extends Node3D
## A right hand that closes like one: four fingers of three joints each, and a thumb
## that swings across the palm to meet them. `curl` is how far: 0 open, 1 a fist.
## Whoever holds something sets it (Hands), and the fingers ease there, little finger
## a touch ahead of the index, as a real grip closes. The same scene is your
## first-person hand and your body's; a left hand is this with its X scale at -1.
##
## Fingers run down -Y, the palm faces -Z, and the thumb is on the +X side.

## How quickly the fingers close and open (1/s).
@export var curl_response := 14.0
## Each finger's three joints at a full curl, from the knuckle out (radians).
@export var knuckle_bend := 1.45
@export var middle_bend := 1.7
@export var tip_bend := 1.0
## How much sooner the little finger closes than the index.
@export_range(0.0, 0.5) var finger_stagger := 0.12
## The thumb open and closed: out to the side, and across the palm (radians).
@export var thumb_open := Vector3(0.15, -0.35, 0.65)
@export var thumb_closed := Vector3(0.95, -0.95, -0.15)
@export var thumb_tip_bend := 0.9

## Where the fingers are going. Relaxed, they're a little closed.
var curl := 0.3
var _shown := 0.3

@onready var fingers: Array[Node3D] = [$Index, $Middle, $Ring, $Pinky]
@onready var thumb: Node3D = $Thumb
@onready var thumb_tip: Node3D = $Thumb/Tip


func _ready() -> void:
	_pose()


func _process(delta: float) -> void:
	_shown = lerpf(_shown, curl, 1.0 - exp(-curl_response * delta))
	_pose()


func _pose() -> void:
	for i in fingers.size():
		var finger := fingers[i]
		var c := clampf(_shown * (1.0 + finger_stagger * (float(i) - 1.5)), 0.0, 1.0)
		finger.rotation.x = c * knuckle_bend
		var second := finger.get_node("Second") as Node3D
		second.rotation.x = c * middle_bend
		(second.get_node("Third") as Node3D).rotation.x = c * tip_bend
	thumb.rotation = thumb_open.lerp(thumb_closed, _shown)
	thumb_tip.rotation.x = _shown * thumb_tip_bend
