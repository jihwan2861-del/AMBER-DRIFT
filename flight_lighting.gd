extends RefCounted

# Bind the sky's actual noise resources so the ground and aircraft see the same clouds.
static func apply(sky: ShaderMaterial, sun: DirectionalLight3D, materials: Array, twilight: float) -> void:
	var direct := Color("#ffdda4").lerp(Color("#ed8f65"),twilight)
	var fill := Color("#657da9").lerp(Color("#454972"),twilight)
	sky.set_shader_parameter("twilight",twilight)
	sun.light_color = direct
	sun.light_energy = lerpf(1.0,0.44,twilight)
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("sun_direction",sun.global_basis.z.normalized())
		material.set_shader_parameter("sun_color",direct*sun.light_energy)
		material.set_shader_parameter("sky_fill",fill)
		for field in ["weather","billows","cloud_base","thickness","twilight"]:
			material.set_shader_parameter(field,sky.get_shader_parameter(field))
