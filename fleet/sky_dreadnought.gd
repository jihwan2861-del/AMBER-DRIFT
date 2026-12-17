extends "res://fleet/boss_hull.gd"

const BODY := preload("res://fleet/models/dreadnought_sf70.glb")
const CORE := Vector3(-1.65,0.45,15.1)
# The generated hull is slightly asymmetric. Follow its four actual outlets.
const NOZZLES := [
	Vector3(-13.85,-0.1,15.1),Vector3(-9.8,-0.1,15.6),
	Vector3(6.45,-0.1,15.65),Vector3(10.8,-0.1,15.35),
]

var plating: ShaderMaterial
var plumes: Array[MeshInstance3D] = []
var nozzles: Array[Vector3] = []

func build(_paint: StandardMaterial3D) -> void:
	var hull := mount(BODY,Vector3(51,39,38),4.8)
	plating.set_shader_parameter("hull_map",hull.get_active_material(0).albedo_texture)
	hull.material_override = plating
	for socket in NOZZLES:
		_engine(socket,2.25)
	update_lights(Color.WHITE,0.,0.,1)

func _engine(at: Vector3, radius: float) -> void:
	var cone := CylinderMesh.new()
	cone.bottom_radius = .49
	cone.top_radius = .025
	cone.height = 1.
	cone.radial_segments = 8
	cone.rings = 7
	var fire := ShaderMaterial.new()
	fire.shader = preload("res://exhaust.gdshader")
	fire.set_shader_parameter("phase",at.x)
	var plume := MeshInstance3D.new()
	plume.mesh = cone
	plume.material_override = fire
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.rotation.x = PI*.5
	plume.scale = Vector3(radius,1.,radius)
	plume.layers = 2
	plumes.append(plume)
	nozzles.append(at)
	add_child(plume)

func update_lights(tint: Color, strength: float, heat: float, phase: int, throttle := 0.0, flash := 0.0) -> void:
	var idle := Color("#58dceb").lerp(Color("#ff6434"),clampf((phase-1)*.32+heat,0.,1.))
	plating.set_shader_parameter("core_color",idle.lerp(tint,clampf(strength,0.,1.)))
	var color := Color.WHITE.lerp(Color(1.55,.94,.79),heat)
	plating.set_shader_parameter("paint_tint",color.lerp(Color(1.72,1.32,1.12),flash*8.0))
	for i in plumes.size():
		var plume := plumes[i]
		var length := plume.scale.x * lerpf(1.5,6.5,throttle) * (1.0-.6*heat)
		plume.scale.y = length
		plume.position = nozzles[i] + Vector3.BACK * (.05+length*.5)
