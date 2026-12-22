class_name Cart
extends Prop
## A flat cart with a lip round the edge. No special pushing mode: grab the bar (or any part)
## and walk. It rolls freely along its length and resists going sideways, so it steers when
## you push one side. Nobody holding it, a brake drags; loaded and on a lean, that isn't enough.

@export var brake_force := 150.0
## Most the wheels resist going sideways (N).
@export var side_grip := 900.0

## Grip of the tray on what's in it. (The body itself has to be slippery, for its wheels.)
@export var tray_grip := 0.55
@export var tray := AABB(Vector3(-0.55, 0.0, -0.82), Vector3(1.1, 1.2, 1.64))

@onready var roll_sound: LoopSound = $Roll


func _physics_process(delta: float) -> void:
	super(delta)
	if mission == null:
		return
	if multiplayer.is_server():
		var up := global_basis.y
		if not sleeping and not freeze and up.dot(mission.up_at(global_position)) > 0.7 and _on_wheels():
			var across := global_basis.x
			for end in [[0.62, 1.0], [-0.62, 0.3]]:  # fixed wheels at the bar, casters in front
				var at: Vector3 = to_global(Vector3(0, -0.2, end[0]))
				var v := Phys.velocity_at(self, at)
				var stop := clampf(-v.dot(across) * mass * 14.0 * end[1], -side_grip * end[1], side_grip * end[1])
				apply_force(across * stop, at - global_position)
			var along := linear_velocity.dot(global_basis.z)
			var drag := (brake_force if holders == 0 else 14.0)
			apply_central_force(global_basis.z * clampf(-along * mass * 20.0, -drag, drag))
		if not sleeping and not freeze and up.y > 0.6:
			_hold_load()
	roll_sound.level = clampf(((global_position - net_pos).length() if not multiplayer.is_server() else linear_velocity.length() * 0.3), 0.0, 1.0)


func _on_wheels() -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position, global_position - global_basis.y * 0.55, Phys.WORLD | Phys.PROPS, [get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Rubber matting: whatever rides in the tray is dragged along with it, up to its grip.
func _hold_load() -> void:
	for p in mission.synced:
		if p == self or p.freeze or p.holders > 0 or not tray.has_point(to_local(p.global_position)):
			continue
		var foot := p.global_position - global_basis.y * p.half.y
		var slip := p.linear_velocity - Phys.velocity_at(self, foot)
		slip -= global_basis.y * slip.dot(global_basis.y)
		var both := 1.0 / (1.0 / p.mass + 1.0 / mass)
		var hold := (-slip * both * 22.0 - _downhill() * p.mass).limit_length(p.mass * 9.8 * tray_grip)
		p.apply_central_force(hold)
		apply_force(-hold, foot - global_position)


## Gravity along the tray, per kg: what the grip has to beat on a slope.
func _downhill() -> Vector3:
	var down := -mission.up_at(global_position) * 9.8
	return down - global_basis.y * down.dot(global_basis.y)
