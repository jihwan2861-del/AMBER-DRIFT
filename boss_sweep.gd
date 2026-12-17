extends Node3D

# Three strips share one draw call and one clock. The outer node supplies
# the centre of the sweep. The shader turns only the beam about that axis.
var paint := ShaderMaterial.new()

func setup(reach: float, arc: float) -> void:
	paint.shader = preload("res://boss_sweep.gdshader")
	paint.set_shader_parameter("reach",reach)
	paint.set_shader_parameter("arc",arc)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(paint)
	for layer in 3:
		# Subdivide the curved guide and the beam's camera-distance taper.
		var steps := [40,48,1][layer] as int
		for i in steps:
			for corner in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
				var uv := Vector2((i+corner.x)/steps,corner.y)
				surface.set_uv(uv)
				surface.set_uv2(Vector2(layer,0))
				surface.add_vertex(Vector3(uv.x,uv.y,0))
	var effect := MeshInstance3D.new()
	effect.mesh = surface.commit()
	effect.layers = 2
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effect.custom_aabb = AABB(Vector3(-reach,-12,-reach),Vector3(reach*2.0,24,reach+12.0))
	add_child(effect)

func display(charge: float, live: bool, angle: float, side: float, progress: float) -> void:
	paint.set_shader_parameter("angle",angle)
	paint.set_shader_parameter("direction",side)
	paint.set_shader_parameter("charge",charge)
	paint.set_shader_parameter("sweep",progress if live else -1.0)
