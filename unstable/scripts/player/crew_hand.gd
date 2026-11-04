class_name CrewHand
extends Node3D
## A hand whose fingers close. `curl` is how far: 0 flat, 1 a fist. Whoever holds
## something sets it (Hands), and the fingers ease there. The same scene is your
## first-person hand and your body's.

## How quickly the fingers close and open (1/s).
@export var curl_response := 14.0
## Each finger's two joints at a full curl (radians).
@export var knuckle_bend := 1.45
@export var middle_bend := 1.55
## The thumb's joint at a full curl (radians).
@export var thumb_bend := 0.9

## Where the fingers are going. Relaxed, they're a little closed.
var curl := 0.25
var _shown := 0.25

@onready var fingers: Array[Node3D] = [$Finger1, $Finger2, $Finger3, $Finger4]
@onready var thumb: Node3D = $Thumb


func _ready() -> void:
	_pose()


func _process(delta: float) -> void:
	_shown = lerpf(_shown, curl, 1.0 - exp(-curl_response * delta))
	_pose()


func _pose() -> void:
	for f in fingers:
		f.rotation.x = _shown * knuckle_bend
		(f.get_node("Middle") as Node3D).rotation.x = _shown * middle_bend
	thumb.rotation.x = _shown * thumb_bend
