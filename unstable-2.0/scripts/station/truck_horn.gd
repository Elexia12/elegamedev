class_name TruckHorn
extends StaticBody3D
## The horn on the truck's side: hold [E] to call time.

@export var truck: Truck


func work(by: Crew, dir: int, just: bool, delta: float, hit: Dictionary) -> void:
	truck.work(by, dir, just, delta, hit)


func work_prompt(by: Crew, hit: Dictionary) -> String:
	return truck.work_prompt(by, hit)
