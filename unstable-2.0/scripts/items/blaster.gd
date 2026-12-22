class_name Blaster
extends Prop
## The pressure tool: a canister of far too much compressed air. Hold [E] and it blows a jet
## where you look that shoves cargo, water-borne junk and colleagues. It shoves you back just
## as hard. Refills by itself.

@export var thrust := 330.0
@export var seconds := 5.0

var charge := 1.0
var _on := 0.0

@onready var jet: Jet = $Jet


func work(by: Crew, dir: int, _just: bool, delta: float, _hit: Dictionary) -> void:
	if dir < 0 or charge <= 0.02:
		return
	_on = 0.12
	charge = maxf(charge - delta / seconds, 0.0)
	var way := -by.look_basis(by.in_yaw, by.in_pitch, by.up).z
	jet.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT), global_position + way * 0.3)
	jet.skip = by
	for p in by.parts:
		p.apply_central_force(-way * thrust * p.mass / 70.0 * 1.6)


func work_prompt(_by: Crew, _hit: Dictionary) -> String:
	return "Hold [E]  blast  %d%%" % int(charge * 100.0)


func _physics_process(delta: float) -> void:
	super(delta)
	if multiplayer.is_server():
		_on = maxf(_on - delta, 0.0)
		jet.power = 1.0 if _on > 0.0 else 0.0
		if _on <= 0.0:
			charge = minf(charge + delta * 0.12, 1.0)


func net_get() -> Variant:
	return super() + [snappedf(charge, 0.05), jet.power]


func net_set(s: Variant) -> void:
	super(s)
	charge = s[3]
	jet.power = s[4]
