class_name Winch
extends Prop
## The industrial winch: a heavy box with a drum, a cable and a hook. Set it down and its feet
## clamp to solid floor; then it pulls whatever the hook's on. Set down on something loose, it
## can't clamp, and pulls itself instead.

@onready var cable: Cable = $Cable


func work(_by: Crew, dir: int, _just: bool, delta: float, _hit: Dictionary) -> void:
	cable.reel(dir, delta)


func work_prompt(_by: Crew, _hit: Dictionary) -> String:
	return "Hold [E]  reel in      Hold [R]  let out"


func on_grabbed(by: Crew) -> void:
	super(by)
	freeze = false


func _physics_process(delta: float) -> void:
	super(delta)
	if mission == null or not multiplayer.is_server() or freeze or holders > 0 or linear_velocity.length() > 0.3:
		return
	var ray := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * (half.y + 0.12), Phys.WORLD, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and hit.collider is StaticBody3D:
		freeze = true
		mission.sound("clamp", global_position)
