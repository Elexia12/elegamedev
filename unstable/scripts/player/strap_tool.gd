class_name StrapTool
extends CrewTool
## Ratchet straps. Aim at the trolley (or the load on it) and hold LMB: after
## Trolley.strap_time of ratcheting, everything resting on the deck is
## strapped down. Strapped cargo doesn't slide, whatever happens to the
## trolley, until someone holds LMB on it again to undo the straps. Stay on it
## while you ratchet: look away and you stop (and start over). Two crew
## ratchet the same trolley twice as fast.

## Owner: the trolley we're ratcheting while the button is held.
var _target: Trolley = null
## Host: the trolley this player is ratcheting.
var _trolley: Trolley = null


func primary(_target_point: InteractPoint) -> void:
	var t := trolley_at(crew.aim_target)
	if t == null or not (t.has_load() or not t.strapped.is_empty()):
		return
	_target = t
	crew.start_hold("primary", "strap", t, 0.0)


func prop_prompt(p: Prop) -> String:
	var t := trolley_at(p)
	if t == null:
		return ""
	if not t.strapped.is_empty():
		return "hold LMB to undo the straps"
	if t.has_load():
		return "hold LMB to strap the load down"
	return ""


## The trolley `n` is (or whose handle it is), or the one it's sitting on
## (null if none).
func trolley_at(n: Node) -> Trolley:
	if n is InteractPoint:
		n = n.handler()
	if n is Trolley:
		return n
	if n is Prop:
		for t in crew.get_tree().get_nodes_in_group("pushables"):
			if t is Trolley and crew.mission.is_ancestor_of(t) and t.carries(n):
				return t
	return null


func deselected() -> void:
	_target = null


func hold_kinds() -> PackedStringArray:
	return ["strap"]


func _process(_delta: float) -> void:
	if not crew.is_multiplayer_authority() or _target == null:
		return
	# Owner: the straps only tighten while you stay on the trolley.
	if not crew.is_holding_button():
		_target = null
	elif trolley_at(crew.aim_target) != _target:
		_target = null
		crew.cancel_hold()


func host_start(path: String, _v: Vector3, _f: float) -> void:
	_trolley = crew.mission.get_node_or_null(path) as Trolley


func host_stop() -> void:
	_trolley = null


func _physics_process(delta: float) -> void:
	if _trolley == null or not multiplayer.is_server():
		return
	if crew.head.global_position.distance_to(_trolley.global_position) > CrewMember.AIM_REACH + 1.5:
		_end("Too far away")
		return
	if _trolley.work_straps(delta):
		_end("")


func _end(msg: String) -> void:
	_trolley = null
	crew.mission.incident_log.end_hold(crew.get_multiplayer_authority(), msg)
