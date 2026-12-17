extends Node3D
## M03 waterfront in the coast map's rotated, 46 m street grid. Each numbered
## block replaces one cluster of low roofs with a podium and terraced tower.
const L := preload("res://maps/coast/coast_layout.gd")
const GRID := Basis(Vector3.UP,-0.5)
const ORIGIN := Vector3(L.TOWN.x,0,L.TOWN.y)
const STREET := 46.0
const ALTITUDE_LIMIT := 110.0
const WHITE := Color("f7f3e9")
const STEEL := Color("a2b3c4")
const DARK := Color("344055")
const GLASS := Color("203343")
const SIGNAL := Color("ff4018")
const GARDEN := Color("476831")
const ORANGE := Color("f87c32")
# Roof altitudes. Leave streets, the church, water tower and inlet clear.
# The two tallest buildings stand on the eastern seawall.
const ROOFS := [
	[0,0,0,32,0,41,33,0,0,0,0,0,0],
	[0,0,34,45,0,54,68,46,0,35,0,0,0],
	[0,28,42,0,51,0,38,55,62,0,38,31,0],
	[0,35,0,74,87,46,0,0,42,51,0,37,30],
	[34,48,52,41,54,0,0,0,40,101,0,106,32],
	[0,36,60,77,48,43,0,0,26,0,0,0,0],
	[0,0,34,46,35,62,73,46,0,0,0,0,0],
	[0,26,44,39,48,0,43,33,0,0,0,0,0],
	[0,0,0,0,30,33,29,0,0,0,0,0,0],
	[0,27,0,36,0,0,0,0,0,0,0,0,0],
]
var _signals := StandardMaterial3D.new()
var _blocks: Array[AABB] = []
var _track := PackedVector3Array()
var _skin := SurfaceTool.new()
var _facades := SurfaceTool.new()
var _beacons := SurfaceTool.new()
var _trees: Array[Transform3D] = []

func setup(world: Node3D) -> void:
	for surface in [_skin,_facades,_beacons]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)
	for row in ROOFS.size():
		for col in ROOFS[row].size():
			var top: float = ROOFS[row][col]
			if top == 0: continue
			var center := Vector3(col-5.5,0,row-5.5)*STREET
			var at := ORIGIN+GRID*center
			var ground: float = world.height_at(at.x,at.z)
			_tower(center,ground,top,(row*7+col*3)%5)
	_skybridge()
	_viaduct()
	_signals.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_signals.albedo_color = SIGNAL
	var glass := ShaderMaterial.new()
	glass.shader = Shader.new()
	glass.shader.code = WINDOWS
	var ceramic := StandardMaterial3D.new()
	ceramic.vertex_color_use_as_albedo = true
	ceramic.vertex_color_is_srgb = true
	ceramic.roughness = 0.55
	_mount(_skin,ceramic,true)
	_mount(_facades,glass,true)
	_mount(_beacons,_signals,false)
	_skin = null
	_facades = null
	_beacons = null
	var grove := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = world.broadleaf_tree
	batch.instance_count = _trees.size()
	for i in _trees.size(): batch.set_instance_transform(i,_trees[i])
	_trees.clear()
	grove.multimesh = batch
	grove.transform = Transform3D(GRID,ORIGIN)
	grove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grove.visibility_range_end = 900
	add_child(grove)

func liberate() -> void:
	_signals.albedo_color = Color("2efcea")

func collides(at: Vector3) -> bool:
	if at.y > ALTITUDE_LIMIT: return false
	var p := GRID.transposed()*(at-ORIGIN)
	if absf(p.x)>370 or absf(p.z)>280: return false
	for box in _blocks:
		if box.has_point(p): return true
	# Use the curved line itself so the empty space beside a bend stays flyable.
	if p.y >= 19.0 and p.y <= 21.85:
		p.y = 19.0
		for i in range(1,_track.size()):
			if p.distance_squared_to(Geometry3D.get_closest_point_to_segment(p,_track[i-1],_track[i])) < 12.25:
				return true
	return false

func _mount(surface: SurfaceTool, paint: Material, shadows: bool) -> void:
	var node := MeshInstance3D.new()
	node.transform = Transform3D(GRID,ORIGIN)
	if shadows: surface.generate_normals()
	node.mesh = surface.commit()
	node.material_override = paint
	if not shadows: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _solid(base: Vector3, size: Vector3) -> void:
	_blocks.append(AABB(base-Vector3(size.x,0,size.z)*0.5,size))

# Offset upper edge for sweeping fins, bracing and tapered crowns.
func _block(base: Vector3, size: Vector3, tint: Color, slant := 0.0, taper := 1.0, facing := Basis.IDENTITY) -> void:
	var mesh := _facades if tint == GLASS else (_beacons if tint == SIGNAL else _skin)
	var x := facing.x*size.x*0.5
	var z := facing.z*size.z*0.5
	var cap := base+facing.x*slant+Vector3.UP*size.y
	var low := [base-x-z,base+x-z,base+x+z,base-x+z]
	x *= taper
	z *= taper
	var high := [cap-x-z,cap+x-z,cap+x+z,cap-x+z]
	mesh.set_color(tint)
	for i in 4:
		var j := (i+1)%4
		for p in [low[i],low[j],high[j],low[i],high[j],high[i]]: mesh.add_vertex(p)
	for i in [0,1,2,0,2,3]:
		mesh.add_vertex(high[i])
	for i in [3,2,1,3,1,0]:
		mesh.add_vertex(low[i])

func _tower(c: Vector3, ground: float, top: float, style: int) -> void:
	var twin := top > 95
	var deck := ceilf(ground)+(20.0 if c.length() < 134 else 10.0)
	var base := c+Vector3.UP*deck
	# The podium completely wraps the old houses beneath it.
	_solid(c-Vector3.UP*3,Vector3(40,deck+3,40))
	_block(c-Vector3.UP*3,Vector3(40,deck+2,40),STEEL)
	_block(base-Vector3.UP*5,Vector3(40.2,4,40.2),GLASS)
	_block(base-Vector3.UP*8,Vector3(40.1,3,40.1),DARK)
	if deck > 20: _block(base-Vector3.UP*15,Vector3(40.2,6,40.2),GLASS)
	for sign_x: int in [-1,1]:
		_block(base+Vector3(sign_x*15,-8,0),Vector3(4,8,40.6),WHITE,-sign_x*4.0)
	_block(base-Vector3.UP,Vector3(40.5,1,40.5),WHITE)
	_block(base,Vector3(37,0.35,37),DARK)
	var h := top-deck
	var side := 1 if style%2 else -1
	if twin: side = 1 if c.x > 200 else -1
	var width := 19.0 if twin else 14.0+style*2
	var depth := 16.0 if twin else 22.0-style*2
	var roof := base+Vector3.UP*h
	_solid(base,Vector3(width+3,h+2,depth+2))
	_solid(base+Vector3.RIGHT*side*(width*0.5+3),Vector3(5,h*0.55,depth))
	_block(base,Vector3(width,h,depth),GLASS)
	# The asymmetric ceramic sheathing creates tall diagonal silhouettes.
	var rib := base+Vector3.RIGHT*side*(width*0.5+3)
	_block(rib,Vector3(8,h+1,depth+1.8),WHITE,-side*7.0,0.72)
	_block(rib+Vector3.RIGHT*side*4,Vector3(0.5,h-1,depth*0.26),DARK,-side*8.0,0.8)
	_block(base-Vector3.RIGHT*side*(width*0.5-1),Vector3(2,h,depth+1.4),STEEL)
	_block(roof,Vector3(width+1,1,depth+1),WHITE)
	_block(roof+Vector3.UP,Vector3(width-2,0.45,depth-2),DARK)
	_block(roof+Vector3(-side*2,1.45,0),Vector3(5,1.6,7),STEEL)
	# Projected mullions frame the glass and break the front elevation into bays.
	var blade := base+Vector3.RIGHT*side*(width*0.5-1.4)
	_block(blade,Vector3(4,h+1,depth+2.1),WHITE,-side*(5 if twin else style))
	_block(blade,Vector3(0.55,h,depth+2.4),STEEL,-side*(5 if twin else style))
	if style == 1 or style == 3 or twin:
		var ledge := base+Vector3.UP*(h*0.63)
		_block(ledge,Vector3(width+6,1.8,depth+3),WHITE)
		_block(ledge-Vector3.UP*1.5,Vector3(width+5,1.6,depth+2),DARK)
	elif style == 2:
		_block(roof+Vector3.UP,Vector3(width-2,7,depth),STEEL,-2,0.65)
		_solid(roof,Vector3(width-2,8,depth))
	if twin:
		var crown := roof-Vector3.RIGHT*side*4
		_block(crown-Vector3.UP*16,Vector3(8,18,depth+2),WHITE,-side*2.0,0.85)
		_block(crown-Vector3.UP*19,Vector3(1.7,22,depth+2.3),SIGNAL,-side*2.0)
		_block(base+Vector3.UP*(h*0.36),Vector3(width+3,1.1,depth+2),SIGNAL)
		_block(roof+Vector3(-side*9,-15,0),Vector3(1.5,18,depth+2.7),WHITE,side*2.0)
	elif top >= 60:
		_block(roof-Vector3.UP*2,Vector3(width+1,0.85,depth+1),SIGNAL)
		_block(roof+Vector3(3,1,2),Vector3(0.9,6,0.9),DARK)
		_block(roof+Vector3(3,7,2),Vector3(1,1.2,1),SIGNAL)
	# Layered garden terraces facing the waterfront.
	for sign_z: int in [-1,1]:
		var tier := h*(0.26 if sign_z<0 else 0.43)
		var wing := base+Vector3(0,0,sign_z*13.2)
		_block(wing,Vector3(29,tier,10),GLASS)
		_solid(wing,Vector3(30,tier+1.95,11))
		for n: int in [-1,1]:
			_block(wing+Vector3.RIGHT*n*13,Vector3(4,tier,11),WHITE,side*1.6)
		var plaza := wing+Vector3.UP*tier
		_block(plaza,Vector3(31,1.4,12),WHITE)
		_block(plaza+Vector3.UP*1.4,Vector3(29,0.55,10),GARDEN)
		for k in 3:
			_block(plaza+Vector3(8+1.8*k,0,0),Vector3(1,1.4,12.2),ORANGE,0.65)
		for k in 4:
			var s := 0.31+0.07*((k+style)%3)
			var tree := plaza+Vector3(-10+6*k,1.8,sign_z*(2+k%2))
			_trees.append(Transform3D(Basis(Vector3.UP,k).scaled(Vector3.ONE*s),tree))

func _skybridge() -> void:
	var at := Vector3(4.5*STREET,60,-1.5*STREET)
	_block(at,Vector3(78,1.3,8),DARK)
	_block(at+Vector3.UP*1.3,Vector3(78,5,6),GLASS)
	_block(at+Vector3.UP*6.3,Vector3(78,1,8),WHITE)
	_block(at+Vector3.UP*5.6,Vector3(78,0.7,8.1),SIGNAL)
	for i in 14:
		_block(at+Vector3(-35+(i/2)*10,1,0),Vector3(0.85,5.3,7),STEEL,5 if i%2 else -5)
	_solid(at,Vector3(78,7.3,8))
	# Waterfront promenade, built on the lower coastal blocks in front of the towers.
	var shore := Vector3(4.5*STREET,0,-0.5*STREET)
	_block(shore-Vector3.UP*6,Vector3(132,11,41),STEEL)
	_block(shore+Vector3.UP*5,Vector3(132,1,42),WHITE)
	_solid(shore-Vector3.UP*6,Vector3(132,12,42))
	for side: int in [-1,1]:
		var terrace := shore+Vector3(37*side,6,0)
		_block(terrace,Vector3(49,7,31),GLASS)
		_block(terrace+Vector3.UP*7,Vector3(51,1.2,33),WHITE)
		_block(terrace+Vector3.UP*8.2,Vector3(47,0.6,29),GARDEN)
		_solid(terrace,Vector3(50,8.8,32))
		for i in 12:
			var tree := terrace+Vector3(i%6*7-17,8.8,(i/6*2-1)*9)
			_trees.append(Transform3D(Basis(Vector3.UP,i).scaled(Vector3.ONE*0.7),tree))
	for i in 5:
		var step := shore+Vector3(0,6+i*0.64,0)
		_block(step,Vector3(21-i*2,0.64,35-i*3),DARK if i%2 == 0 else STEEL)
	_solid(shore+Vector3.UP*6,Vector3(18,3.2,34))
	_block(shore+Vector3.UP*9.2,Vector3(8,0.6,20),SIGNAL)

func _viaduct() -> void:
	var stops := [Vector3(-305,19,208),Vector3(-260,19,260),Vector3(-173,19,252),
		Vector3(-62,19,190),Vector3(99,19,141),Vector3(177,19,62),
		Vector3(320,19,10),Vector3(355,19,-64),Vector3(350,19,-112)]
	_terminal(stops.front())
	_terminal(stops.back())
	var prev: Vector3 = stops[0]
	_track.append(prev)
	for k in range(stops.size()-1):
		for j in range(1,7):
			var end: Vector3 = stops[k].cubic_interpolate(stops[k+1],stops[maxi(0,k-1)],stops[mini(stops.size()-1,k+2)],j/6.0)
			var center := (prev+end)*0.5
			var span := prev.distance_to(end)+0.55
			var facing := Basis.looking_at((prev-end).normalized(),Vector3.UP)
			_block(center,Vector3(7,1.9,span),WHITE,0,1,facing)
			_block(center+Vector3.UP*1.9,Vector3(6.8,0.5,span),DARK,0,1,facing)
			for side: int in [-1,1]:
				var rail := center+Vector3.UP*2.4+facing.x*2.75*side
				_block(rail,Vector3(0.85,0.42,span),STEEL,0,1,facing)
			_block(center+Vector3.UP*0.6,Vector3(7.2,0.65,span),SIGNAL,0,1,facing)
			_track.append(end)
			if j%3 == 0:
				_block(end-Vector3.UP*24,Vector3(3,24,3),STEEL,0,1.9)
				_solid(end-Vector3.UP*24,Vector3(4,24,4))
			prev = end

func _terminal(at: Vector3) -> void:
	_solid(at-Vector3.UP*22,Vector3(34,31,33))
	_block(at-Vector3.UP*22,Vector3(34,22,33),STEEL)
	_block(at-Vector3.UP*5,Vector3(34.4,4,33.4),GLASS)
	_block(at,Vector3(36,2.5,35),WHITE)
	for side: int in [-1,1]:
		_block(at+Vector3(side*12,2.5,0),Vector3(5,6,30),GLASS)
	_block(at+Vector3.UP*8.5,Vector3(35,1.5,33),WHITE)
	_block(at+Vector3.UP*10,Vector3(25,0.4,29),DARK)

# Fade the lit window grid to its average before it becomes subpixel.
const WINDOWS := """
shader_type spatial;
render_mode unshaded;
varying vec2 grid;
void vertex(){
	grid = vec2((VERTEX.x+VERTEX.z)/1.9,VERTEX.y/3.2);
}
void fragment(){
	vec2 cell = floor(grid);
	vec2 uv = abs(fract(grid)-0.5);
	vec2 width = max(fwidth(grid),vec2(0.01));
	vec2 pane = 1.0-smoothstep(vec2(0.43,0.22)-width*0.4,vec2(0.43,0.22)+width*0.4,uv);
	vec3 q = fract(vec3(cell.xyx)*0.1031);
	q += dot(q,q.yzx+33.33);
	float lit = smoothstep(0.50,0.87,fract((q.x+q.y)*q.z));
	float far = smoothstep(0.23,0.72,max(width.x,width.y));
	vec3 glass = vec3(0.085,0.115,0.17)+vec3(0.34,0.21,0.19)*pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.0);
	float mullion = mix(pane.x*pane.y,0.38,far);
	ALBEDO = glass + mullion*vec3(0.08,0.09,0.12) + vec3(0.94,0.51,0.15)*mix(lit*pane.x*pane.y,0.12,far);
}
"""
