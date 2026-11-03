class_name CrewBody
extends Node3D
## A crew member's body. Its joints are pivots, so it can be posed and animated.
## You don't see your own (its layer is hidden from every camera); everyone else
## does. The vest takes the crew member's colour, so a team can tell each other
## apart.

## On this layer, the player cameras don't draw it.
const HIDDEN_LAYER := 2
## How quickly the arms swing to where they're going (1/s).
const ARM_RESPONSE := 12.0

@export var hips: Node3D
@export var head: Node3D
@export var arm_l: Node3D
@export var arm_r: Node3D

var _rest_l := Quaternion.IDENTITY
var _rest_r := Quaternion.IDENTITY


func _ready() -> void:
	_rest_l = arm_l.quaternion
	_rest_r = arm_r.quaternion


## Set who this body is: their vest colour, and whether it's your own.
func setup(colour: Color, mine: bool) -> void:
	var vest := StandardMaterial3D.new()
	vest.albedo_color = colour
	vest.roughness = 0.8
	_setup_meshes(self, vest, mine)


func _setup_meshes(n: Node, vest: Material, mine: bool) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			c.layers = HIDDEN_LAYER if mine else 1
			if c.name.begins_with("Vest"):
				c.material_override = vest
		_setup_meshes(c, vest, mine)


## Swing one arm to point at `at` (world), or back down at its side when not `reaching`.
func reach(right: bool, reaching: bool, at: Vector3, delta: float) -> void:
	var arm := arm_r if right else arm_l
	var want := _rest_r if right else _rest_l
	if reaching:
		var to: Vector3 = (arm.get_parent() as Node3D).to_local(at) - arm.position
		if to.length() > 0.01:
			want = Quaternion(Vector3.DOWN, to.normalized())
	arm.quaternion = arm.quaternion.slerp(want, 1.0 - exp(-ARM_RESPONSE * delta))


## Lying on the floor where the crew member passed out, or up on their feet.
func lie_down(down: bool) -> void:
	rotation.z = PI / 2.0 if down else 0.0
	position = Vector3(0.9, 0.12, 0.0) if down else Vector3.ZERO
