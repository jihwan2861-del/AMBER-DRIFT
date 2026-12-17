extends RefCounted
## M04 has its own lighting pass. Coast creates these resources per sortie.
const Storm := preload("res://maps/coast/elevator_storm.gdshader")

func setup(world: Node3D) -> void:
	var sun: DirectionalLight3D = world.sun
	sun.light_color = Color("cee3ff")
	sun.light_energy = 0.72
	var sky: ShaderMaterial = world.daylight
	var field: Texture2D = sky.get_shader_parameter("weather")
	var detail: Texture3D = sky.get_shader_parameter("billows")
	sky.shader = Storm
	sky.set_shader_parameter("weather",field)
	sky.set_shader_parameter("billows",detail)
	for node in world.get_children():
		if node is WorldEnvironment:
			var env: Environment = node.environment
			env.ambient_light_color = Color("97b4e1")
			env.ambient_light_energy = 0.72
			env.fog_light_color = Color("849dbb")
			env.fog_depth_end = 3050.0
	var materials: Array = world._prop_materials()+[world.broadleaf_leaves,world.conifer_leaves,
		world.scrub_leaves,world.rocks,world.granite,world.terrain,world.ocean.material_override,world.airframe_paint]
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("sun_color",Color("95b8e4")*0.78)
		material.set_shader_parameter("sky_fill",Color("566f98"))
		material.set_shader_parameter("twilight",0.03)
