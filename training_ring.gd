extends Node3D

var normal := Vector3.FORWARD
var radius := 18.0
var tint := Color("#ffca70")
var paint := StandardMaterial3D.new()

func _ready() -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.944
	mesh.outer_radius = 1.025
	mesh.rings = 44
	mesh.ring_segments = 8
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = tint
	var rim := MeshInstance3D.new()
	rim.mesh = mesh
	rim.material_override = paint
	rim.rotation.x = PI*0.5
	rim.layers = 2
	add_child(rim)
	hide()

func place(center: Vector3, heading: Vector3, aperture: float) -> void:
	position = center
	normal = heading.normalized()
	radius = aperture
	basis = Basis.looking_at(normal,Vector3.UP).scaled(Vector3.ONE*radius)
	show()

func crossed(from: Vector3, to: Vector3) -> bool:
	if not visible: return false
	var start := normal.dot(from-position)
	var finish := normal.dot(to-position)
	if start >= 0.0 or finish < 0.0: return false
	var intercept := from.lerp(to,-start/(finish-start))
	return intercept.distance_squared_to(position) <= radius*radius
