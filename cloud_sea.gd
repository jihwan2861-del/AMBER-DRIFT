extends MeshInstance3D
# The cloud layer over the map: only the highest peaks reach it, and the boss flies above it. Drawn by cloud_sea.gdshader.

const BASE := 360.0
const TOP := 500.0

func setup(world: Node3D) -> void:
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2,2)
	mesh = sheet
	var paint: ShaderMaterial = preload("res://cloud_sea.tres").duplicate()
	paint.set_shader_parameter("base",BASE)
	paint.set_shader_parameter("top",TOP)
	if world.get("sun"): paint.set_shader_parameter("sun_direction",world.sun.global_basis.z.normalized())
	if world.get("twilight") != null: paint.set_shader_parameter("twilight",world.twilight)
	# Behind every flame, beam and trail, which do not write the depth it stops at.
	paint.render_priority = -10
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE*-1e5,Vector3.ONE*2e5)

func configure_layer(cloud_top: float, storm := false, center := Vector2.ZERO) -> void:
	var paint: ShaderMaterial = material_override
	paint.set_shader_parameter("base",cloud_top-(TOP-BASE))
	paint.set_shader_parameter("top",cloud_top)
	if storm: paint.set_shader_parameter("cover",0.78)
	paint.set_shader_parameter("storm",storm)
	paint.set_shader_parameter("eye_center",center)
