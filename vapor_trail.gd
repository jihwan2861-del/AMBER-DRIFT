extends MeshInstance3D

# A sibling of the moving effect, so the last bend can disperse in place.
var source: Node3D
var tint := Color.WHITE
var offset := 0.0
var lifetime := 0.0
var width := 0.0
var elapsed := 0.0
var points: Array[Vector4] = []
var strip := ImmediateMesh.new()

static func material() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://vapor_trail.gdshader")
	paint.render_priority = -1
	return paint

func _init(emitter: Node3D, paint: ShaderMaterial, behind: float, duration: float, radius: float) -> void:
	source = emitter
	offset = behind
	lifetime = duration
	width = radius
	mesh = strip
	material_override = paint
	layers = 2
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _physics_process(dt: float) -> void:
	elapsed += dt
	while not points.is_empty() and elapsed - points.front().w >= lifetime:
		points.pop_front()
	if is_instance_valid(source) and not source.is_queued_for_deletion():
		var at := source.position + source.basis.z * offset
		points.append(Vector4(at.x,at.y,at.z,elapsed))
	elif points.is_empty():
		queue_free()
		return
	strip.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if points.size() < 2 or not camera: return
	var eye := to_local(camera.global_position)
	var side := camera.basis.x
	strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	strip.surface_set_color(tint)
	for i in points.size():
		var key := points[i]
		var p := Vector3(key.x,key.y,key.z)
		var age := (elapsed-key.w)/lifetime
		var step := points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]
		var across := Vector3(step.x,step.y,step.z).cross(eye-p)
		# Preserve the edge order when crossing the camera's line of sight.
		if across.length_squared() > 0.00001:
			if across.dot(side) < 0.0: across = -across
			side = across.normalized()
		var extent := side * minf(width * (0.39 + age), eye.distance_to(p) * 0.065)
		p.y += age * age * width * 0.6
		for sign_x in [-1.0,1.0]:
			strip.surface_set_uv(Vector2(sign_x,age))
			strip.surface_set_uv2(Vector2(key.w,elapsed))
			strip.surface_add_vertex(p + extent * sign_x)
	strip.surface_end()
