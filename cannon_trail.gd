extends Node3D

# Only the child stretches, so the parent's basis stays independent of the artwork.
var ribbon := MeshInstance3D.new()

func _init(mesh: QuadMesh) -> void:
	ribbon.name = "Trail"
	ribbon.mesh = mesh
	ribbon.layers = 2
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.custom_aabb = AABB(Vector3(-3,-3,-0.25),Vector3(6,6,1.5))
	add_child(ribbon)

static func tracer(radius: float, hostile: bool) -> QuadMesh:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://tracer.gdshader")
	paint.set_shader_parameter("radius",radius)
	paint.set_shader_parameter("min_angle",0.0047 if hostile else 0.0029)
	paint.set_shader_parameter("max_angle",0.013 if hostile else 0.009)
	paint.set_shader_parameter("hot",Color("#ff4122") if hostile else Color("#ffcb46"))
	paint.set_shader_parameter("edge",Color("#bb1039") if hostile else Color("#fa6616"))
	var quad := QuadMesh.new()
	quad.material = paint
	return quad

static func flash_mesh(diameter: float, tint: Color) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * diameter
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shot_flash.gdshader")
	paint.set_shader_parameter("tint",tint)
	quad.material = paint
	return quad

static func flash_node(mesh: QuadMesh) -> MeshInstance3D:
	var flash := MeshInstance3D.new()
	flash.mesh = mesh
	flash.layers = 2
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return flash

# A separate 3D exhaust cone for the diving drones.
static func build(radius: float, head: Color, tail: Color) -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for i in 8:
		var a := Vector2.RIGHT.rotated(TAU*i/8.0)*radius
		var b := a.rotated(TAU/8.0)
		surface.set_color(head)
		surface.add_vertex(Vector3(a.x,a.y,0))
		surface.add_vertex(Vector3(b.x,b.y,0))
		surface.set_color(tail)
		surface.add_vertex(Vector3.BACK)
	return surface.commit()

static func attach(shot: MeshInstance3D, mesh: Mesh) -> MeshInstance3D:
	var trail := MeshInstance3D.new()
	trail.name = "Trail"
	trail.mesh = mesh
	trail.layers = shot.layers
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shot.add_child(trail)
	return trail
