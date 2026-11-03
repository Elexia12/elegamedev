class_name WrenchTool
extends CrewTool
## Adjustable wrench. Hold LMB on a bolt to undo it (stay on it: look away
## and you stop). Keep LMB held and move onto the next bolt: it picks up
## without a fresh click. One wrench per bolt, so two crew on two bolts work
## in parallel. Hold LMB on a valve wheel to crank it shut, RMB to crank it
## open. A tremor knocks the wrench off.

## Owner: the point we're working on while the button is held.
var _target: InteractPoint = null
## Host: what this player's wrench is on, and which way a valve turns.
var _point: InteractPoint = null
var _dir := 0.0


func primary(target: InteractPoint) -> void:
	if not handles_point(target):
		return
	var b := target.get_parent() as Bolt
	if b and (b.is_out() or b.mounting.released):
		return
	_target = target
	crew.start_hold("primary", "wrench", target, -1.0)


func secondary(target: InteractPoint) -> void:
	if not handles_point(target) or not target.get_parent() is Valve:
		return
	_target = target
	crew.start_hold("secondary", "wrench", target, 1.0)


func prompt(target: InteractPoint) -> String:
	var b := target.get_parent() as Bolt
	if b:
		return "%s · hold LMB to unscrew this one (%d of %d left)" % [
			b.mounting.display_name, b.mounting.bolts_left(), b.mounting.bolts.size()]
	var v := target.get_parent() as Valve
	if v:
		var drives := " (drives %s)" % v.feeds if v.feeds != "" else ""
		return "%s%s · hold LMB crank shut · hold RMB crank open" % [v.display_name, drives]
	return ""


func deselected() -> void:
	_target = null


func hold_kinds() -> PackedStringArray:
	return ["wrench"]


func _process(_delta: float) -> void:
	if not crew.is_multiplayer_authority():
		return
	# Owner: the wrench only works while you keep it on the bolt.
	if _target:
		if not crew.is_holding_button():
			_target = null
		elif crew.aim_target != _target:
			_target = null
			crew.cancel_hold()
	# LMB still down and the crosshair on another bolt: carry on with it
	# (not while dazed: a hit knocked it off, so you have to find it again).
	if _target == null and not crew.helpless() and crew.can_use_tool() and crew.current_tool() == self and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED 			and Input.is_action_pressed("tool_primary") and crew.aim_target is InteractPoint 			and crew.aim_target.get_parent() is Bolt:
		primary(crew.aim_target)


func host_start(path: String, v: Vector3, _f: float) -> void:
	_point = crew.mission.get_node_or_null(path) as InteractPoint
	_dir = v.x


func host_stop() -> void:
	_point = null


func _physics_process(delta: float) -> void:
	if _point == null or not multiplayer.is_server():
		return
	if crew.head.global_position.distance_to(_point.global_position) > CrewMember.AIM_REACH + 1.0:
		_end("Too far away")
		return
	var owner_node := _point.get_parent()
	if owner_node is Bolt:
		if not owner_node.mounting.work(owner_node, delta):
			_end("" if owner_node.is_out() or owner_node.mounting.released else "The wrench slipped off the bolt!")
	elif owner_node is Valve:
		owner_node.crank(_dir, delta)


func _end(msg: String) -> void:
	_point = null
	crew.mission.incident_log.end_hold(crew.get_multiplayer_authority(), msg)
