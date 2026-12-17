extends Node3D
## The origin is the floating core. The caisson extends under the sea.
const CENTER_HEIGHT := 72.0
const CERAMIC := Color("e5e9e5")
const STEEL := Color("6d8191")
const SLATE := Color("29384a")
const CARBON := Color("111c2a")
const STRIPE := Color("ff691c")

var _online := true
var _destroyed := false
var _field := Node3D.new()
var _rotor := Node3D.new()
var _shell := SurfaceTool.new()
var _lights := SurfaceTool.new()

func set_online(enabled: bool) -> void:
	_online = enabled and not _destroyed
	_field.visible = _online
	set_process(_online)

func disable_site() -> void:
	_destroyed = true
	set_online(false)

func _ready() -> void:
	add_child(_field)
	_field.add_child(_rotor)
	for batch in [_shell,_lights]:
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batch.set_smooth_group(-1)
	_foundation()
	for i in 4:
		_spire((i+0.5)*PI*0.5)
	_shell.generate_normals()
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.56
	_mount(self,_shell.commit(),skin)
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.disable_fog = true
	lit.albedo_color = Color("ff9936")
	_mount(_field,_lights.commit(),lit)
	_shell = null
	_lights = null
	_plasma(lit)
	set_online(_online)

func _mount(parent: Node3D,mesh: Mesh,paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	if parent != self:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

# Batch all hard-surface geometry into one draw, and all light strips into another.
# Each pair of rings can vary in radius and offset for the swept ceramic fins.
func _band(at: Vector3,base: Vector2,top: Vector2,h: float,paint: Color,
		yaw := 0.0,lean := 0.0,sides := 8) -> void:
	var batch := _lights if paint == Color.WHITE else _shell
	batch.set_color(paint)
	var end := at + Vector3(lean,h,0).rotated(Vector3.UP,yaw)
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for i in sides+1:
		var t := (i+0.5)*TAU/sides
		var c := at + Vector3(cos(t)*base.x,0,sin(t)*base.y).rotated(Vector3.UP,yaw)
		var d := end + Vector3(cos(t)*top.x,0,sin(t)*top.y).rotated(Vector3.UP,yaw)
		if i > 0:
			for v in [a,c,d, a,d,b, b,d,end, c,a,at]:
				batch.add_vertex(v)
		a = c
		b = d

func _deck(y: float,r: float,r_top: float,h: float,paint: Color) -> void:
	_band(Vector3.UP*y,Vector2.ONE*r,Vector2.ONE*r_top,h,paint,0,0,12)

func _foundation() -> void:
	_deck(-110,36,32,42,SLATE)
	_deck(-68,33,29,5,CERAMIC)
	_deck(-63,29,28,2,STRIPE)
	_deck(-61,27,21,34,CARBON)
	for i in 8:
		var yaw := i*TAU/8
		var out := Vector3.RIGHT.rotated(Vector3.UP,yaw)
		_band(out*26-Vector3.UP*61,Vector2(3.5,7),Vector2(2.4,4.5),34,CERAMIC,yaw,-6)
		_band(out*29-Vector3.UP*59,Vector2(1,1.4),Vector2(1,1.1),28,Color.WHITE,yaw,-6)
	_deck(-27,22.6,20,3,CERAMIC)
	_deck(-24,19.5,19.5,6,CARBON)
	_deck(-18,20,20,1,STRIPE)
	_deck(-17,20,17.5,3,CERAMIC)
	_deck(-14,13.6,13.6,1,STEEL)
	_deck(-13,12.5,10,1.5,CARBON)
	_deck(-11.5,8.5,8.5,0.6,Color.WHITE)
	_deck(-10.9,7,6,0.8,SLATE)
	for i in 12:
		var yaw := TAU*i/12
		var out := Vector3.RIGHT.rotated(Vector3.UP,yaw)
		_band(out*19-Vector3.UP*24,Vector2(2,4.4),Vector2(1,4.4),5.9,CERAMIC,yaw)
		_band(out*19.5-Vector3.UP*22,Vector2(1.4,3),Vector2(1.4,3),1,CARBON,yaw)
		_band(out*20-Vector3.UP*21.8,Vector2(1,2.5),Vector2(1,2.5),0.5,Color.WHITE,yaw)

func _spire(yaw: float) -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var foot := out*17.5
	_band(foot-Vector3.UP*28,Vector2(4.9,5.8),Vector2(4,4),16,SLATE,yaw)
	_band(foot-Vector3.UP*13,Vector2(4.5,4.2),Vector2(3,3.2),13,CERAMIC,yaw,1)
	_band(foot-Vector3.UP*4,Vector2(3.8,3.8),Vector2(3.6,3.6),2,STRIPE,yaw,0.2)
	_band(foot-Vector3.UP*12,Vector2(2.8,2.4),Vector2(2,2),25,SLATE,yaw,-2.6)
	var bend := out*19
	_band(bend,Vector2(3,3.6),Vector2(2.6,3),11,CERAMIC,yaw,-3)
	_band(bend+Vector3.UP*11-out*3,Vector2(2.6,3),Vector2(1.2,2),4,CERAMIC,yaw,-3)
	_band(out*15+Vector3.UP*12,Vector2(1.7,1.7),Vector2(1.2,1.4),3.5,STRIPE,yaw,-2)
	_band(out*13+Vector3.UP*15.5,Vector2(1,1.2),Vector2(1,1.2),0.6,Color.WHITE,yaw)
	_band(out*15,Vector2(0.8,1),Vector2(0.7,1),11,Color.WHITE,yaw,-2)

func _plasma(lit: StandardMaterial3D) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 10.25
	sphere.height = 20.5
	sphere.radial_segments = 32
	sphere.rings = 16
	var plasma := ShaderMaterial.new()
	plasma.shader = Shader.new()
	plasma.shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
void fragment() {
	float wave = sin(UV.y*18.0 - TIME*2.4 + sin(UV.x*18.85 + TIME)*1.5);
	float focus = max(0.0,dot(NORMAL,VIEW));
	float heat = smoothstep(0.48,1.05,focus + 0.085*wave + 0.04*sin(TIME*3.0));
	ALBEDO = mix(vec3(1.0,0.065,0.016),vec3(1.0,0.86,0.25),heat*heat);
}
"""
	_mount(_field,sphere,plasma)
	var ring := TorusMesh.new()
	ring.inner_radius = 11.6
	ring.outer_radius = 12.45
	ring.rings = 48
	ring.ring_segments = 6
	for tilt in [-0.49,0.49]:
		_mount(_rotor,ring,lit).rotation.z = tilt
	var glow := OmniLight3D.new()
	glow.light_color = Color("ff4d14")
	glow.light_energy = 5.0
	glow.omni_range = 28.0
	glow.omni_attenuation = 0.5
	_field.add_child(glow)

func _process(delta: float) -> void:
	_rotor.rotate_y(delta*0.55)
