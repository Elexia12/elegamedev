class_name Wrench
extends Prop
## A big wrench. Hold [E] on something bolted down to undo it cleanly. Also a wrench:
## swing it into things.

@export var seconds := 3.0


func work(_by: Crew, _dir: int, just: bool, delta: float, hit: Dictionary) -> void:
	var p := hit.get("collider") as Prop
	if p and p.mounted:
		if just:
			mission.sound("ratchet", p.global_position)
		p.unscrew(delta / seconds)


func work_prompt(_by: Crew, hit: Dictionary) -> String:
	var p := hit.get("collider") as Prop
	if p and p.mounted:
		return "Hold [E]  unbolt  %d%%" % int(p.unscrewed * 100.0)
	return ""
