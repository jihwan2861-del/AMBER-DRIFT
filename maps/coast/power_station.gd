extends Node3D
## M02 offshore power station. Local origin is the waterline, +Y is up.
const CORE_HEIGHT := 43.0
const RING_HEIGHT := 76.0
const DECK_HEIGHT := 10.0
const WHITE := Color("e6edf0")
const TRIM := Color("afbfc9")
const STEEL := Color("64778a")
const FRAME := Color("34465b")
const DARK := Color("122439")
const ORANGE := Color("ff7822")
const YELLOW := Color("ffad24")
const WINDOW := Color("24536c")
const LAMP := Color("40ffff")

# Assemble the rigid and emissive geometry once. Instances share the meshes
# but have separate light materials so they can lose power independently.
static var _structure: ArrayMesh
static var _strips: ArrayMesh
static var _beam: CylinderMesh
var _shell := SurfaceTool.new()
var _lights := SurfaceTool.new()
var _integrity := 1.0
var _beam_node: MeshInstance3D
var _glow := StandardMaterial3D.new()
var _energy := ShaderMaterial.new()
var _pool := OmniLight3D.new()

func _ready() -> void:
	if not _structure:
		for surface in [_shell,_lights]:
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface.set_smooth_group(-1)
		_island()
		_generator()
		_shell.generate_normals()
		_structure = _shell.commit()
		_strips = _lights.commit()
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.roughness = 0.61
		_structure.surface_set_material(0,paint)
		_beam = CylinderMesh.new()
		_beam.top_radius = 6.5
		_beam.bottom_radius = 6.5
		_beam.height = 51.0
		_beam.radial_segments = 40
	_shell = null
	_lights = null
	_mount(_structure)
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mount(_strips,_glow)
	_energy.shader = Shader.new()
	_energy.shader.code = """
shader_type spatial;
render_mode unshaded;
uniform vec3 tint : source_color;
void fragment() {
	float center = pow(max(dot(NORMAL, VIEW), 0.0), 6.0);
	float strand = pow(abs(cos(37.699*UV.x + TIME*0.75)), 16.0);
	float flow = pow(max(0.0, sin(UV.y*32.0 + TIME*4.0)), 6.0);
	ALBEDO = mix(tint, vec3(1.0), 0.6*center + 0.24*strand + 0.16*flow);
}
"""
	_beam_node = _mount(_beam,_energy)
	_beam_node.position.y = CORE_HEIGHT
	_pool.position.y = 24.0
	_pool.omni_range = 38.0
	_pool.omni_attenuation = 0.65
	add_child(_pool)
	set_integrity(_integrity)

func set_integrity(ratio: float) -> void:
	_integrity = clampf(ratio,0.0,1.0)
	if not _beam_node: return
	var tint := Color("0beaff")
	if _integrity <= 0.55: tint = Color("ffad30")
	if _integrity <= 0.25: tint = Color("ff4d35")
	_beam_node.visible = _integrity > 0.0
	_beam_node.scale = Vector3(1,0,1)*(0.35+0.65*_integrity)+Vector3.UP
	_energy.set_shader_parameter("tint",tint)
	_glow.albedo_color = tint if _integrity > 0.0 else DARK
	_pool.light_color = tint
	_pool.light_energy = 6.0*_integrity

func _mount(geometry: Mesh, paint: Material = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = geometry
	if paint:
		part.material_override = paint
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,paint: Color) -> void:
	var batch := _lights if paint == LAMP else _shell
	batch.set_color(paint)
	for v in [a,b,c,a,c,d]: batch.add_vertex(v)

# The lower footprint of a block is centred at base. Its roof may shift
# radially to form the sloping white pylons and the seawall armour.
func _block(base: Vector3, dims: Vector3, paint: Color, yaw := 0.0, sweep := 0.0) -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var x := out*dims.x*0.5
	var z := Vector3.BACK.rotated(Vector3.UP,yaw)*dims.z*0.5
	var lift := Vector3.UP*dims.y+out*sweep
	var rim := [base-x-z,base+x-z,base+x+z,base-x+z]
	for i in 4:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i+1)%4]
		_quad(a,b,b+lift,a+lift,paint)
	_quad(rim[0]+lift,rim[1]+lift,rim[2]+lift,rim[3]+lift,paint)
	_quad(rim[3],rim[2],rim[1],rim[0],paint)

func _ring(y: float, h: float, inner: float, outer: float, paint: Color, sides := 48) -> void:
	var rise := Vector3.UP*h
	var floor_at := Vector3.UP*y
	for i in sides:
		var u := Vector3.RIGHT.rotated(Vector3.UP,-TAU*(i-0.5)/sides)
		var v := Vector3.RIGHT.rotated(Vector3.UP,-TAU*(i+0.5)/sides)
		var a := floor_at+u*outer
		var b := floor_at+v*outer
		var c := floor_at+v*inner
		var d := floor_at+u*inner
		_quad(a,b,b+rise,a+rise,paint)
		if inner > 0:
			_quad(c,d,d+rise,c+rise,paint)
			_quad(a+rise,b+rise,c+rise,d+rise,paint)
			_quad(d,c,b,a,paint)
		else:
			_shell.set_color(paint)
			for p in [a+rise,b+rise,floor_at+rise,b,a,floor_at]: _shell.add_vertex(p)

func _island() -> void:
	_ring(-28,32,0,90,FRAME,6)
	_ring(4,4,0,87,STEEL,6)
	_ring(8,2,0,84,TRIM,6)
	_ring(10,0.15,46,51,FRAME)
	_ring(10.16,0.08,48,48.5,WHITE)
	for side in 6:
		var yaw := TAU*side/6
		var out := Vector3.RIGHT.rotated(Vector3.UP,yaw)
		var along := Vector3.BACK.rotated(Vector3.UP,yaw)
		# Sloped ceramic seawall, recessed bays and painted safety markers.
		for j in range(-3,4):
			var edge := out*76.5 + along*j*11.9 + Vector3.UP*3.0
			_block(edge,Vector3(4,7.2,11.6),WHITE if j%2 else TRIM,yaw,-4)
			if abs(j)==2:
				_block(edge+out*2.1,Vector3(0.3,7.3,3.6),ORANGE,yaw,-4)
			if abs(j)==1:
				_block(edge+out*2.1+Vector3.UP,Vector3(0.4,3,10),DARK,yaw,-1.7)
				_block(edge+out*2+Vector3.UP*2.4,Vector3(0.5,0.6,8),LAMP,yaw,-0.35)
		for j in range(-5,6):
			var wall := out*78.5 + along*j*8.0
			_block(wall-Vector3.UP*4,Vector3(5,6,4),STEEL,yaw, -2)
		if side%2 == 0:
			_dock(yaw,out,along)
		else:
			_utilities(yaw,out,along)

func _dock(yaw: float, out: Vector3, along: Vector3) -> void:
	for sign_z: float in [-1.0,1.0]:
		var dock := out*88 + along*sign_z*13
		_block(dock+Vector3.UP*5.8,Vector3(38,2.2,9),FRAME,yaw)
		_block(dock+Vector3.UP*8,Vector3(38,2,9.6),WHITE,yaw)
		_block(dock+Vector3.UP*10,Vector3(37,0.2,3.7),STEEL,yaw)
		for j: int in [-7,5,16]:
			var support := dock + out*j
			_block(support-Vector3.UP*8,Vector3(3,14,6),FRAME,yaw)
			_block(support+Vector3.UP*10,Vector3(1,1.7,1),ORANGE,yaw)
			_block(support+Vector3.UP*11.7,Vector3(1,0.5,1),LAMP,yaw)
	# Small yellow gantry with its suspended hook.
	var pad := out*63+Vector3.UP*10
	_block(pad,Vector3(10,2,10),FRAME,yaw)
	_block(pad+Vector3.UP*2,Vector3(3,9,3),YELLOW,yaw)
	_block(pad+Vector3.UP*10,Vector3(10,3,5),YELLOW,yaw)
	_block(pad+Vector3.UP*11+out*4,Vector3(3,2.5,5.4),WINDOW,yaw)
	_block(pad+Vector3.UP*13+out*8,Vector3(31,1.5,2),YELLOW,yaw)
	_block(pad+Vector3.UP*14,Vector3(1.7,9,1.7),YELLOW,yaw,-3)
	_block(pad+Vector3.UP*14+out*21,Vector3(0.5,8.5,0.5),DARK,yaw,-24)
	_block(pad+Vector3.UP*7+out*21,Vector3(0.4,7,0.4),DARK,yaw)
	_block(pad+Vector3.UP*6+out*21,Vector3(1.4,1.5,1.4),YELLOW,yaw)

func _utilities(yaw: float, out: Vector3, along: Vector3) -> void:
	for side: int in [-1,1]:
		var slab := out*60 + along*side*18 + Vector3.UP*10
		_block(slab,Vector3(17,8,22),FRAME,yaw)
		_block(slab+Vector3.UP*2,Vector3(17.5,4,22.5),WINDOW,yaw)
		_block(slab+Vector3.UP*6,Vector3(18,3,23),WHITE,yaw)
		for i in range(-2,3):
			_block(slab+along*i*5,Vector3(18,7,1),WHITE,yaw)
			_block(slab+along*i*3+Vector3.UP*9,Vector3(8,1,1.8),STEEL,yaw)
	for i: int in [-1,1]:
		var tower := out*60 + along*i*4 + Vector3.UP*10
		_block(tower,Vector3(8,13,5),TRIM,yaw)
		_block(tower+Vector3.UP*13,Vector3(8.5,1,5.5),ORANGE,yaw)
		_block(tower+Vector3.UP*14,Vector3(7,1,4),DARK,yaw)

func _generator() -> void:
	_ring(10,3,0,24,WHITE)
	_ring(13,1.6,0,22,DARK)
	_ring(14.6,3,0,18,STEEL)
	_ring(17.6,1.5,7,15,LAMP)
	_ring(19.1,1,9,13,FRAME)
	# Split annular crown, braced from the outer pylons into the beam collector.
	_ring(64,2,27,35,FRAME)
	_ring(66,1.1,26,36,LAMP)
	_ring(67.1,6.9,26,36,WHITE)
	_ring(69,3,35.9,36.4,DARK)
	_ring(74,2,27,35,TRIM)
	_ring(75.9,0.1,29,30,LAMP)
	_ring(64,2,0,12,FRAME)
	_ring(66,4,0,14,WHITE)
	_ring(70,1,0,10,STEEL)
	_ring(63,1.2,7,11,LAMP)
	for i in 6:
		var yaw := (i+0.5)*TAU/6
		var out := Vector3.RIGHT.rotated(Vector3.UP,yaw)
		_block(out*20+Vector3.UP*66,Vector3(19,4,5),FRAME,yaw)
		_block(out*20+Vector3.UP*70,Vector3(18,1,3.5),WHITE,yaw)
		_block(out*34+Vector3.UP*10,Vector3(13,6,15),FRAME,yaw)
		_block(out*34+Vector3.UP*16,Vector3(12,4,14),WHITE,yaw)
		var knee := out*25+Vector3.UP*43
		_block(out*34+Vector3.UP*20,Vector3(10,23,10),WHITE,yaw,-9)
		_block(out*39+Vector3.UP*20,Vector3(0.5,23,4),FRAME,yaw,-9)
		_block(out*39.4+Vector3.UP*21,Vector3(0.4,18,1.5),ORANGE,yaw,-7)
		_block(knee,Vector3(10,23,10),WHITE,yaw,7)
		_block(knee+out*5,Vector3(0.6,23,4),FRAME,yaw,7)
		_block(knee+out*5.4,Vector3(0.3,18,1.6),LAMP,yaw,5.5)
		_block(knee-Vector3.UP*3,Vector3(11,6,11),STEEL,yaw)
		_block(knee-Vector3.UP,Vector3(11.4,2,11.4),ORANGE,yaw)
		_block(out*32+Vector3.UP*63,Vector3(10,13,9),WHITE,yaw)
		_block(out*37+Vector3.UP*65,Vector3(0.4,9,3),ORANGE,yaw)
		_block(out*32+Vector3.UP*75.9,Vector3(10,0.12,3),ORANGE,yaw)
