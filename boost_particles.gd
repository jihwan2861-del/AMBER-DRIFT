extends CPUParticles3D

func configure(length: float, sparks: bool, count: int) -> void:
	emitting = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	local_coords = true
	amount = count
	lifetime = 0.26 if sparks else 0.16
	lifetime_randomness = 0.32
	direction = Vector3.BACK
	gravity = Vector3.ZERO
	spread = 11.0 if sparks else 6.0
	emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	emission_sphere_radius = 0.34
	initial_velocity_min = length * 4.8
	initial_velocity_max = length * 7.4
	scale_amount_min = 0.045 if sparks else 0.10
	scale_amount_max = 0.085 if sparks else 0.21
	var taper := Curve.new()
	taper.add_point(Vector2(0,1))
	taper.add_point(Vector2(0.57,0.82))
	taper.add_point(Vector2(1,0))
	scale_amount_curve = taper
	var heat := Gradient.new()
	heat.offsets = PackedFloat32Array([0.0,0.21,0.52,1.0])
	heat.colors = PackedColorArray([Color("#fff5bcff"),Color("#ffca52ea"),Color("#ff711eaa"),Color("#ec391400")])
	color_ramp = heat
	var particle := BoxMesh.new()
	particle.size = Vector3(1,1,3.6 if sparks else 1.8)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if not sparks:
		paint.albedo_color = Color(1.0,0.93,0.83,0.48)
	paint.vertex_color_use_as_albedo = true
	particle.material = paint
	mesh = particle
