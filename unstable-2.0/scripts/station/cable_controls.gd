class_name CableControls
extends StaticBody3D
## A lever box that runs a Cable from a distance (the crane's hoist).

@export var cable: Cable


func work(_by: Crew, dir: int, _just: bool, delta: float, _hit: Dictionary) -> void:
	cable.reel(dir, delta)


func work_prompt(_by: Crew, _hit: Dictionary) -> String:
	return "Hold [E]  hoist up      Hold [R]  hoist down"
