class_name Hud
extends CanvasLayer
## In-game HUD, kept to a minimum: what [E] would do, how you're doing, what's in the truck,
## and the job for the first moments (or on [Tab]). The rest is in the world.

var _sheet := true

@onready var mission: Mission = Mission.of(self)
@onready var prompt: Label = %Prompt
@onready var health: ProgressBar = %Health
@onready var money: Label = %Money
@onready var sheet: Control = %Sheet
@onready var job: Label = %Job
@onready var dark: ColorRect = %Dark
@onready var banner: Label = %Banner
@onready var dots: Array[Control] = [%DotL, %DotR]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("manifest"):
		_sheet = not _sheet


func _process(delta: float) -> void:
	var me := mission.local_member()
	visible = me != null and mission.running()
	if not visible:
		return
	if me.torso.global_position.z < 12.0 and mission.clock < 3.0:
		_sheet = false
	prompt.text = GameSettings.current.keys(me.prompt())
	health.value = me.health
	health.visible = me.health < 99.0
	var total := 0
	for p in mission.truck.cargo():
		total += p.worth()
	money.text = "$%d" % total
	sheet.visible = _sheet
	if _sheet:
		job.text = GameSettings.current.keys(_job())
	dark.color.a = move_toward(dark.color.a, 0.55 if me.down else clampf(0.3 - me.health * 0.01, 0.0, 0.3), delta)
	for s in 2:
		dots[s].modulate = Color("ffd166") if me.gripping[s] else Color(1, 1, 1, 0.35)
	var left := mission.truck.leaving
	banner.text = "Truck leaves in %d" % ceili(left) if left > 0.0 else "She's going down!" if mission.sinking or mission.station.stage >= 4 else ""


## The job in a few lines: what's worth taking, and what's already in the truck (✔).
func _job() -> String:
	var t := "Get it in the truck, then honk\n"
	var seen := {}
	for p in mission.synced:
		if p.value <= 0:
			continue
		if not seen.has(p.title):
			seen[p.title] = [0, 0, p.value, p.is_target]
		seen[p.title][0] += 1
		seen[p.title][1] += int(mission.truck.in_bed(p.global_position))
	for n in seen:
		var i: Array = seen[n]
		t += "\n%s  %s%s  $%d" % ["✔" if i[0] == i[1] else "★" if i[3] else "·", n, " %d/%d" % [i[1], i[0]] if i[0] > 1 else "", i[2]]
	return t + "\n\nLMB / RMB: your hands    [Tab] hide"
