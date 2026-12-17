extends RefCounted
## M01 uses the coast's per-sortie materials. Keep the original height field,
## post-processing, HUD and campaign skies in other missions.
const CloudLayer := preload("res://cloud_sea.gd")
const Squall := preload("res://maps/coast/occupation/dawn_squall.gdshader")
const LOW_CLOUDS := preload("res://maps/coast/occupation/scud.gdshader")
const SHAPES := preload("res://maps/coast/occupation/storm_detail.tres")
const LIGHT := preload("res://maps/coast/coast_layout.gd").RELAY_SUN

var _clouds: Array[ShaderMaterial] = []
var _receivers: Array[ShaderMaterial] = []

func apply(world: Node3D) -> void:
	var sky: ShaderMaterial = world.daylight
	var lobes: Texture3D = sky.get_shader_parameter("billows")
	sky.shader = Squall
	_clouds.append(sky)
	world.terrain.set_shader_parameter("canyon_face",preload("res://art/coast_sf/sandstone.png"))
	var sun: DirectionalLight3D = world.sun
	sun.global_basis = Basis.looking_at(-LIGHT.normalized(),Vector3.UP)
	sun.light_color = Color("ff9872")
	sun.light_energy = 0.73
	sun.light_specular = 0.37
	for child in world.get_children():
		if child is WorldEnvironment:
			var env: Environment = child.environment
			env.ambient_light_color = Color("8c8dba")
			env.ambient_light_energy = 0.64
			env.fog_light_color = Color("79839e")
			env.fog_depth_begin = 100.0
			env.fog_depth_end = 2850.0
	# Reuse the scene's depth-aware layer for the lower banks drifting over the carrier.
	for node in world.get_parent().get_children():
		if node is CloudLayer:
			var low: ShaderMaterial = node.material_override
			low.shader = LOW_CLOUDS
			_clouds.append(low)
	for layer in _clouds:
		layer.set_shader_parameter("sunrise",sun.global_basis.z)
		layer.set_shader_parameter("storm",SHAPES)
		layer.set_shader_parameter("lobes",lobes)
	# Replace the sunlight channel locally, preserving the coast's baked relief,
	# moisture and silt, with no additional samplers in the terrain shader.
	var map := _shadow_map(world.shade_image)
	var materials: Array = world._prop_materials()+[world.broadleaf_leaves, world.conifer_leaves,
		world.scrub_leaves,world.rocks,world.granite,world.terrain,world.ocean.material_override]
	for mat: ShaderMaterial in materials:
		if mat != world.ocean.material_override: mat.set_shader_parameter("shade_map",map)
		mat.set_shader_parameter("occupation_dawn",true)
		mat.set_shader_parameter("sun_color",Color("ff9262")*1.03)
		mat.set_shader_parameter("sky_fill",Color("544d72"))
		_receivers.append(mat)
	world.airframe_paint.set_shader_parameter("sun_color",Color("ff9666")*0.62)
	world.airframe_paint.set_shader_parameter("sky_fill",Color("696b9a"))
	_receivers.append(world.airframe_paint)
	for mat in _receivers:
		mat.set_shader_parameter("sun_direction",sun.global_basis.z)
		mat.set_shader_parameter("billows",SHAPES)

func _shadow_map(original: Image) -> ImageTexture:
	var mask: Image = preload("res://maps/coast/occupation/horizon.res")
	var light := mask.get_data()
	var pixels := original.get_data()
	for i in light.size():
		pixels[i*4] = light[i]
	return ImageTexture.create_from_image(Image.create_from_data(original.get_width(),original.get_height(),false,Image.FORMAT_RGBA8,pixels))

func advance(seconds: float) -> void:
	for layer in _clouds:
		layer.set_shader_parameter("seconds",seconds)
	for mat in _receivers:
		mat.set_shader_parameter("squall_time",seconds)
