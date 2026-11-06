class_name SalvageContract
extends Contract
## An insurance salvage contract (Blackwater Station, and 2.0).
##   CONTRACT  role primary: secure `contract_needed` of them (the VFD modules)
##   JACKPOT   role optional: any one of them (the pump motors)
##   BONUS     role salvage: as many as you can (sensors, spare parts)
## Salvage counts once it's secured at a DepositZone, at whatever condition
## it's in then. The run ends when the crew leaves in the truck (or when the
## station fails and the clock runs out). Partial extraction is the point:
## whatever is secured gets paid, minus a rescue fee for anyone left inside.

@export var station_name := "BLACKWATER STATION"
@export var deposit: DepositZone
@export var departure: TruckDeparture
@export var corridor: DamagedCorridor
## Extra water dumped into the station when it fails (flood level, m).
@export var failure_surge := 1.0
@export var flood_zone: FloodZone
## Charged per crew member left inside when the run ends.
@export var rescue_fee := 250
## Shown on screen until you first step inside the station.
@export_multiline var briefing_text := ""
@export_group("What the job is")
## How many of the contract items (role primary) must be secured for the contract.
@export var contract_needed := 1
## What the results call them: "Contract: <contract_name>", "Jackpot: <jackpot_name>",
## "Bonus: <bonus_name> (n/m)"; the HUD's bonus line says <bonus_short>.
@export var contract_name := "VFD power module"
@export var jackpot_name := "pump motor"
@export var bonus_name := "pressure transmitters"
@export var bonus_short := "sensors"
## The bonus line, by kind: display name -> what the HUD calls it ("Pressure
## transmitter" -> "sensors"). Empty: one line, `bonus_short`.
@export var bonus_kinds: Dictionary = {}
## More places that secure salvage (all load the same truck), and more damaged
## decks that come down when the station fails.
@export var more_deposits: Array[DepositZone] = []
@export var more_corridors: Array[DamagedCorridor] = []
@export_group("")

var _entered := false


func _ready() -> void:
	super._ready()
	for d in [deposit] + more_deposits:
		if d:
			d.secured.connect(_on_secured)


func money(amount: float) -> String:
	var n := roundi(amount)
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out + " cr"


func secured_tag() -> String:
	return "SECURED"


## The job, shown until you first step inside the station (then gone for
## good; [Tab] still shows the manifest).
func briefing() -> String:
	var me := mission.crew.local_member()
	if me and departure and not departure.contains(me.global_position):
		_entered = true
	if _entered:
		return ""
	return briefing_text


func controls_hint() -> String:
	return "WASD move · Shift sprint · Space jump/swim · E grab / use · LMB tool · RMB throw · R turn held item · Tab manifest · Esc menu"


func _salvage() -> Array[Prop]:
	var out: Array[Prop] = []
	for p in mission.props():
		if p.is_salvage():
			out.append(p)
	return out


func secured_value() -> float:
	var v := 0.0
	for p in _salvage():
		if p.secured:
			v += p.current_value
	return v


## Nothing. No countdown: the station coming apart is the clock (tremors come
## harder and more often, the water rises faster, the lights fail), and the
## water and the corridor are read from the world, not from numbers.
func status_text() -> String:
	return ""


func objective_lines(expanded: bool) -> Array[String]:
	var lines: Array[String] = []
	var bonus_total := 0
	var bonus_got := 0
	## kind -> [secured, total]
	var kinds := {}
	var jackpot: Array[String] = []
	for p in _salvage():
		match p.role:
			"primary":
				lines.append("CONTRACT  %s  %s" % [p.display_name, _state(p)])
			"optional":
				jackpot.append("JACKPOT  %s  %s" % [p.display_name, _state(p)])
			"salvage":
				bonus_total += 1
				if p.secured:
					bonus_got += 1
				var kind: String = bonus_kinds.get(p.display_name, bonus_short)
				var k: Array = kinds.get(kind, [0, 0])
				kinds[kind] = [k[0] + (1 if p.secured else 0), k[1] + 1]
	lines.append_array(jackpot)
	if kinds.size() > 1:
		var parts: Array[String] = []
		for kind in kinds:
			parts.append("%s %d/%d" % [kind, kinds[kind][0], kinds[kind][1]])
		lines.append("BONUS  " + "  ·  ".join(parts))
	elif bonus_total > 0:
		lines.append("BONUS  %s  %d/%d" % [bonus_short, bonus_got, bonus_total])
	lines.append("Secured: %s" % money(secured_value()))
	if expanded:
		lines.append("")
		lines.append("— SALVAGE MANIFEST —")
		for p in _salvage():
			lines.append("%s  %d%%  %s  %s" % [p.display_name, ceili(p.condition), money(p.current_value), _where(p)])
	else:
		lines.append("[Tab] manifest")
	return lines


func _state(p: Prop) -> String:
	if p.secured:
		return "✔ %s" % money(p.current_value)
	return "— %d%%" % ceili(p.condition)


func _where(p: Prop) -> String:
	if p.secured:
		return "SECURED"
	if p.dormant:
		return "bolted"
	if p.submerged > 0.5:
		return "UNDERWATER"
	return "loose"


func banner() -> Array:
	if departure and departure.is_counting():
		return ["TRUCK LEAVES IN %d — GET TO THE YARD" % ceili(departure.timer), Color(0.4, 1.0, 0.6)]
	return ["", Color.WHITE]


func departing() -> bool:
	return departure != null and departure.is_counting()


func _on_secured(p: Prop) -> void:
	var lost := p.value - p.current_value
	var how := "intact" if lost < 1.0 else "%d%% condition" % ceili(p.condition)
	mission.incident_log.broadcast("Secured: %s — %s (%s)" % [p.display_name, money(p.current_value), how], "phase")


func on_collapse() -> void:
	for c in [corridor] + more_corridors:
		if c:
			c.collapse()
	if flood_zone:
		flood_zone.add_water(failure_surge)


func results(collapsed: bool) -> Dictionary:
	var stamp := mission.clock.stamp()
	var incidents := mission.incident_log.incidents
	var value := 0.0
	var damage_lost := 0.0
	var cargo: Array[String] = []
	## display name -> [count, value]
	var missing := {}
	var primary := 0
	var primary_total := 0
	var optional := 0
	var optional_total := 0
	var bonus := 0
	var bonus_total := 0
	for p in _salvage():
		match p.role:
			"salvage": bonus_total += 1
			"primary": primary_total += 1
			"optional": optional_total += 1
		if p.secured:
			value += p.current_value
			damage_lost += p.value - p.current_value
			var dmg := "" if p.condition >= 99.5 else "  (−%s damage)" % money(p.value - p.current_value)
			cargo.append("%s  %d%%  %s%s" % [p.display_name, ceili(p.condition), money(p.current_value), dmg])
			match p.role:
				"primary": primary += 1
				"optional": optional += 1
				"salvage": bonus += 1
		else:
			var entry: Array = missing.get(p.display_name, [0, 0.0])
			missing[p.display_name] = [entry[0] + 1, entry[1] + p.value]
	var fees := 0
	for c in mission.crew.members():
		if departure and departure.contains(c.global_position) and not collapsed:
			continue
		fees += rescue_fee
		incidents.append("%s  %s %s" % [stamp, c.display_name,
			"was inside when the station failed" if collapsed else "was left behind when the truck left"])
	var payout := maxf(0.0, value - fees)
	var contract_done := primary >= mini(contract_needed, maxi(primary_total, 1))
	var outcome := "NOTHING RECOVERED"
	if contract_done and optional > 0:
		outcome = "CONTRACT COMPLETE + JACKPOT"
	elif contract_done:
		outcome = "CONTRACT COMPLETE"
	elif value > 0.0:
		outcome = "PARTIAL SALVAGE"
	var notes: Array[String] = []
	if damage_lost >= 1.0:
		notes.append("Lost to damage: %s" % money(damage_lost))
	if fees > 0:
		notes.append("Rescue fees: %s" % money(fees))
	if not missing.is_empty():
		var left: Array[String] = []
		for n in missing:
			left.append("%s%s (%s)" % ["%d× " % missing[n][0] if missing[n][0] > 1 else "", n, money(missing[n][1])])
		notes.append("Left in the station: " + ", ".join(left))
	return {
		"outcome": outcome,
		"outcome_color": {"CONTRACT COMPLETE + JACKPOT": "#5dff9a", "CONTRACT COMPLETE": "#9dff5d",
			"PARTIAL SALVAGE": "#ffd24d"}.get(outcome, "#ff6a55"),
		"subtitle": "The station failed before the truck left." if collapsed else "",
		"value_text": "Payout  %s" % money(payout),
		"duration": mission.clock.elapsed,
		"objectives": [
			["Contract: %s%s" % [contract_name, " (%d/%d of %d)" % [primary, contract_needed, primary_total] if contract_needed > 1 else ""], contract_done],
			["Jackpot: %s%s" % [jackpot_name, " (%d/%d)" % [optional, optional_total] if optional_total > 1 else ""], optional > 0],
			["Bonus: %s (%d/%d)" % [bonus_name, bonus, bonus_total], bonus > 0]],
		"cargo_title": "Secured salvage",
		"cargo": cargo,
		"notes": notes,
		"incidents": incidents,
	}
