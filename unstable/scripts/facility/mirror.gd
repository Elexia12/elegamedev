class_name Mirror
extends Node3D
## A real mirror: a second camera, on the far side of the glass exactly as far back
## as you stand in front of it, renders what you'd see in it. It's the one place
## you see your own body. Its first-person arms and tool stay hidden: those are only
## drawn for your own view (CrewMember.FIRST_PERSON_LAYER).
##
## Local +Z is the side you look at. It only renders while someone is close enough
## to use it, since it draws the whole scene a second time.

## How much of the world it reflects (m).
@export var view_distance := 60.0
## Beyond this far away it stops rendering (and just shows the last picture).
@export var active_distance := 15.0
## Pixels per metre of glass.
@export var resolution := 400

@onready var glass: MeshInstance3D = $Glass
@onready var viewport: SubViewport = $View
@onready var camera: Camera3D = $View/Camera


func _ready() -> void:
	var size: Vector2 = (glass.mesh as QuadMesh).size
	viewport.size = Vector2i(size * resolution)
	var picture := StandardMaterial3D.new()
	picture.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	picture.albedo_texture = viewport.get_texture()
	# Left stays left in a mirror: what the camera behind it sees the other way round.
	picture.uv1_scale = Vector3(-1, 1, 1)
	picture.uv1_offset = Vector3(1, 0, 0)
	glass.material_override = picture


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return
	var at := to_local(eye.global_position)
	if at.z < 0.05 or at.length() > active_distance:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Behind the glass, looking straight through it. The frustum goes exactly through
	# the glass's edges, wherever you stand, and starts at the glass, so what's behind
	# the mirror doesn't show.
	camera.global_transform = global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(at.x, at.y, -at.z))
	var size: Vector2 = (glass.mesh as QuadMesh).size
	var centre := glass.position
	camera.set_frustum(size.y, Vector2(at.x - centre.x, centre.y - at.y), at.z, at.z + view_distance)
