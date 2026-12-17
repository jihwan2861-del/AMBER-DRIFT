extends Node3D

const SIDES := 20
const SECTIONS := 160
var stream := MeshInstance3D.new()
var flow := ShaderMaterial.new()

func _ready() -> void:
	var tube := SurfaceTool.new()
	tube.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The shader shapes a single continuous surface along the normalized ray.
	for section in SECTIONS:
		for side in SIDES:
			var a := Vector2i(side, section)
			var b := a + Vector2i.RIGHT
			var c := a + Vector2i.DOWN
			var d := b + Vector2i.DOWN
			for corner: Vector2i in [a,b,c,b,d,c]:
				var angle := TAU * corner.x / SIDES
				var radial := Vector3(cos(angle), sin(angle), 0)
				tube.set_normal(radial)
				tube.add_vertex(radial + Vector3.FORWARD * (float(corner.y) / SECTIONS))
	tube.index()
	stream.mesh = tube.commit()
	stream.custom_aabb = AABB(Vector3(-3.1,-3.1,-1), Vector3(6.2,6.2,1))
	flow.shader = preload("res://arc_beam_flow.gdshader")
	stream.material_override = flow
	stream.layers = 2
	add_child(stream)

func draw_ray(origin: Vector3, direction: Vector3, length: float, age: float, width_scale: float, fire_time: float) -> void:
	position = origin
	basis = Basis(Quaternion(Vector3.FORWARD,direction))
	stream.scale = Vector3(width_scale,width_scale,length)
	flow.set_shader_parameter("beam_age",age)
	flow.set_shader_parameter("beam_length",length)
	flow.set_shader_parameter("fire_time",fire_time)
	show()
