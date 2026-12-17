extends Node3D
## The spaceport's origin is at sea level. All measurements are local metres.
const DECK_RADIUS := 193.0
const LOWER_RING := 190.0
const UPPER_RING := 400.0
const LIFT_START := 64.0
const LIFT_END := 685.0
const DOCK_END := 263.5
const IVORY := Color("e4eaf1")
const SILVER := Color("a7b9cc")
const FRAME := Color("465973")
const GLASS := Color("213c57")
const STEEL := Color("2a374b")
const BLACK := Color("111e2e")
const STRIPE := Color("f67d22")
const AMBER := Color("ffbc6e")
const WHITE := Color("fff1bf")
const CYAN := Color("49f5ff")
const RED := Color("ff4230")
const UP := Vector3.UP
const EIGHTH := PI/4

# Four draw calls. Static port and moving cars each have a lit and unlit batch.
static var _port: Array[ArrayMesh] = []
static var _cars: Array[ArrayMesh] = []
var _hull: SurfaceTool
var _lights: SurfaceTool
var _basis := Basis.IDENTITY
var carriage := Node3D.new()

func setup() -> void:
	carriage.name = "EvacuationCabins"
	add_child(carriage)
	if _port.is_empty():
		_begin()
		_terminal()
		_shaft()
		_collar(LOWER_RING,75)
		_collar(UPPER_RING,57)
		_finish(_port)
		_begin()
		_cabins()
		_finish(_cars)
	_mount(self,_port)
	_mount(carriage,_cars)
	set_progress(0.0)

func set_progress(fraction: float) -> void:
	carriage.position.y = lerpf(LIFT_START,LIFT_END,clampf(fraction,0,1))

# Only the solid central shaft interrupts tracking. The open truss and
# collars can stop a projectile without hiding an aircraft behind them.
func occludes(start: Vector3, end: Vector3) -> bool:
	var a := Vector2(start.x,start.z)
	var b := Vector2(end.x,end.z)
	return Geometry2D.get_closest_point_to_segment(Vector2.ZERO,a,b).length_squared()<18.0*18.0

func collides(local_point: Vector3) -> bool:
	var p := local_point.abs()
	if p.y>54 and maxf(p.x,p.z)>95: return false
	if maxf(p.x,p.z)>DOCK_END: return false
	# Fold eight identical sides into one octant. Thin guy wires and lamps
	# are decorative. The open space between the shaft and rings is flyable.
	var a := maxf(p.x,p.z)
	var b := minf(p.x,p.z)
	var oct := maxf(a,(a+b)*0.707107)
	var d := absf(a-b)*0.707107
	if p.y<=9 and oct<=DOCK_END and minf(b,d)<(13 if oct>250 else 7): return true
	if p.y<=26 and oct<=DECK_RADIUS*cos(PI/8): return true
	if p.y<=47 and absf(a*0.92388+b*0.38268-166)<8 and absf(a*0.38268-b*0.92388)<7: return true
	if p.y<=32 and oct<153 and absf(minf(b,d)-32)<10: return true
	if p.y<=45 and oct<clampf(119-2.35*(p.y-31),90,119): return true
	if p.y<=54 and a*a+b*b<35*35: return true
	if (a<18 and a+b<=25) or (a<20.5 and b<7): return true
	if absf(p.y-carriage.position.y)<17 and a<=30 and b<8: return true
	var r := Vector2(a,b).length()
	if _hits_collar(p.y,r,d,LOWER_RING,75) or _hits_collar(p.y,r,d,UPPER_RING,57): return true
	if p.y<185 and d<17:
		var diagonal := (a+b)*0.707107
		if p.y<149 and d>=4 and d<10 and absf(diagonal-(85-(p.y-45)*0.673))<6: return true
		var reach := 55.0-(p.y-67)*0.58 if p.y<105 else 33.0-(p.y-105)*0.15
		if p.y<67: reach = 82.0-(p.y-44)*1.17
		if diagonal<reach and d<clampf(18-(p.y-44)*0.084,7,18): return true
	return false

func _hits_collar(y: float, r: float, diagonal: float, level: float, radius: float) -> bool:
	if absf(y-level)>7.5 or r>radius+2: return false
	return r>=radius-14 or diagonal<4.5

func _begin() -> void:
	_hull = SurfaceTool.new()
	_lights = SurfaceTool.new()
	for surface in [_hull,_lights]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)

func _finish(batch: Array[ArrayMesh]) -> void:
	_hull.generate_normals()
	for surface in [_hull,_lights]:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_is_srgb = true
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.57
		mat.metallic = 0.12
		if surface==_lights: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var mesh: ArrayMesh = surface.commit()
		mesh.surface_set_material(0,mat)
		batch.append(mesh)
	_hull = null
	_lights = null

func _mount(parent: Node3D, batch: Array[ArrayMesh]) -> void:
	for i in batch.size():
		var part := MeshInstance3D.new()
		part.mesh = batch[i]
		if i==1: part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(part)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	var surface := _lights if tint==AMBER or tint==WHITE or tint==RED or tint==CYAN else _hull
	surface.set_color(tint)
	for p in [a,b,c,a,c,d]: surface.add_vertex(p)

# A local span sits on each side, +X along the edge and +Z away from centre.
func _block(x: float,y: float,z: float,w: float,h: float,length: float,tint: Color,shift := 0.0,taper := 1.0) -> void:
	var foot := _basis*Vector3(x,y,z)
	_prism(foot,foot+_basis*Vector3(0,h,shift),_basis.x*w*0.5,_basis.z*length*0.5,tint,taper)

func _beam(start: Vector3,end: Vector3,width: float,tint: Color) -> void:
	var axis := (end-start).normalized()
	var x := axis.cross(Vector3.RIGHT if absf(axis.x)<0.9 else UP).normalized()
	var z := x.cross(axis)
	_prism(_basis*start,_basis*end,_basis*x*width*0.5,_basis*z*width*0.5,tint,1)

func _prism(foot: Vector3,cap: Vector3,x: Vector3,z: Vector3,tint: Color,taper: float) -> void:
	var bottom := [foot-x-z,foot+x-z,foot+x+z,foot-x+z]
	x *= taper
	z *= taper
	var top := [cap-x-z,cap+x-z,cap+x+z,cap-x+z]
	for i in 4:
		var j := (i+1)%4
		_quad(bottom[i],bottom[j],top[j],top[i],tint)
	_quad(top[0],top[1],top[2],top[3],tint)
	_quad(bottom[3],bottom[2],bottom[1],bottom[0],tint)

func _ring(y: float,h: float,inner: float,outer: float,tint: Color,sides := 48,inset := 0.0) -> void:
	for i in sides:
		var u := Vector3.RIGHT.rotated(UP,-TAU*(i-0.5)/sides)
		var v := Vector3.RIGHT.rotated(UP,-TAU*(i+0.5)/sides)
		var a := UP*y+u*outer
		var b := UP*y+v*outer
		var c := UP*y+v*inner
		var d := UP*y+u*inner
		var e := a+UP*h-u*inset
		var f := b+UP*h-v*inset
		_quad(a,b,f,e,tint)
		if inner>0:
			_quad(c,d,d+UP*h,c+UP*h,tint)
			_quad(e,f,c+UP*h,d+UP*h,tint)
			_quad(d,c,b,a,tint)
		else:
			_hull.set_color(tint)
			for p in [e,f,UP*(y+h),b,a,UP*y]: _hull.add_vertex(p)

func _terminal() -> void:
	_ring(-22,26,0,DECK_RADIUS,STEEL,8)
	_ring(4,18,0,179,BLACK,8)
	_ring(21,4,0,185,FRAME,8,5)
	_ring(25,1,0,180,SILVER,8)
	_ring(26,5,0,120,STEEL,16)
	_ring(31,8,0,118,IVORY,16,18)
	_ring(39,3,0,101,FRAME,16)
	_ring(42,3,0,95,SILVER,16,6)
	_ring(45,0.4,31,76,STEEL)
	_ring(45.5,0.3,50,51.5,AMBER)
	_ring(45,9,0,35,GLASS,16,5)
	for i in 8:
		_basis = Basis(UP,i*EIGHTH)
		# Cantilevered apron above the recessed docking bays.
		_block(0,21,169,139,3.8,8,SILVER)
		_block(0,22,173.1,89,0.85,0.4,AMBER)
		_block(0,26,137,32,0.3,46,FRAME)
		for side: int in [-1,1]:
			_block(side*17,26,137,1.2,0.35,44,STRIPE)
			_block(side*32,26,139,20,3.2,28,FRAME)
			_block(side*32,29,139,18,1.6,24,IVORY)
			_block(side*32,30.6,140,16,0.4,16,STEEL)
			for n in 4:
				_block(side*32,31,134+n*4,15,0.6,1.7,SILVER)
			_block(side*55,4,170,26,18,12,IVORY,-10,1.3)
			_block(side*55,4,176.2,3.0,18,0.4,STRIPE,-8.3)
			_block(side*55,5,177,27,1.1,0.8,AMBER)
			_block(side*21,4,166.5,37,16,2,GLASS)
			for n in 6:
				_block(side*(5+n*6),4,168,1.5,16,2,FRAME)
				_block(side*(8+n*6),10,167.75,4.5,1.0,0.4,WHITE)
				_block(side*(8+n*6),15,167.75,4.5,0.7,0.4,AMBER)
				_block(side*(8+n*6),21,168,0.8,5,11,STEEL)
			var dock_x := 5*side
			for n in 5:
				var z := 183+19*n
				_block(dock_x,-8,z,4,15,4,FRAME)
				_block(dock_x,7,z,2,2.2,2,STRIPE)
				_block(dock_x,9.2,z,1.6,0.8,1.6,WHITE)
		_block(0,4,217,13,2.8,92,SILVER)
		_block(0,6.8,217,6,0.2,92,STEEL)
		_block(0,4,257,26,3,13,FRAME)
		if i%2==0:
			_block(0,26.4,145,18,0.3,1.3,IVORY)
			_block(0,26.4,139,2,0.3,12,IVORY)
			_block(0,26.4,133,18,0.3,1.3,IVORY)
		else:
			for j in 3:
				var x := (j-1)*9
				_block(x,26.4,133,7,3,18,STEEL)
				_block(x,29.4,133,7,1,18,SILVER if j==1 else STRIPE)
				_block(x,27,142,6,1.4,0.5,AMBER)
		# Control rooms above the apron.
		_block(0,31,104,33,11,17,STEEL,-6,0.85)
		_block(0,35,109,29,3,5,GLASS,-2)
		_block(0,37,110.5,26,0.8,1,AMBER)
		_block(0,42,99,29,1,16,IVORY)
		_basis = Basis(UP,(i+0.5)*EIGHTH)
		_anchor()

func _anchor() -> void:
	_block(0,1,183,18,9,17,FRAME)
	_block(0,10,178,14,15,14,SILVER,-8)
	_block(0,25,166,18,3,16,BLACK)
	_block(0,28,166,12,17,12,STEEL,0,0.52)
	for side: int in [-1,1]:
		_beam(Vector3(side*5,28,172),Vector3(side*2.3,47,169),1.8,IVORY)
		_block(side*6,27,172,1.0,1.6,1.0,WHITE)
		_beam(Vector3(side*3.0,43,166),Vector3(side*1.5,186,71),1.0,FRAME)
		_beam(Vector3(side*1.5,194,71),Vector3(side*0.9,397,54),0.92,FRAME)
	_block(0,45,166,6,2,6,STRIPE)
	_block(0,47,166,1.2,4,1.2,STEEL)
	_block(0,51,166,2,2,2,RED)

func _shaft() -> void:
	_ring(45,152,0,20.0,STEEL,12,3.3)
	_ring(197,520,0,16.7,FRAME,12,2.7)
	_ring(717,92,0,14,FRAME,12,8)
	_ring(809,2600,0,6,STEEL,8,2.0)
	for i in 4:
		_basis = Basis(UP,i*PI/2)
		# Continuous guide channels for the passenger pods.
		_block(0,45,17.2,13,672,4,BLACK)
		_block(0,45,19.4,2,672,0.6,AMBER)
		for s: int in [-1,1]:
			_block(s*5,46,19,1.7,670,2.5,SILVER)
			_block(s*3,46,19.3,0.5,670,0.4,STRIPE)
		_basis = Basis(UP,i*PI/2+EIGHTH)
		_block(0,175,16,13,540,4,IVORY,-2.5,0.75)
		_block(0,175,18.2,2,540,0.45,SILVER,-3.0)
		for n in 12:
			_block(0,214+n*43,17.6-n*0.2,12,0.75,1,FRAME)
		_foot()

func _foot() -> void:
	# Raked legs with a white ceramic shell and a separate triangular lattice.
	var path := [Vector3(0,44,77),Vector3(0,67,50),Vector3(0,105,28),Vector3(0,150,21),Vector3(0,197,16)]
	var widths := [35.0,30.0,24.0,18.0,13.0]
	for n in 4:
		var a: Vector3 = path[n]
		var b: Vector3 = path[n+1]
		var breadth: float = widths[n]
		var taper: float = widths[n+1]/breadth
		_block(0,a.y,a.z,breadth,b.y-a.y,10,IVORY,b.z-a.z,taper)
		for sign_x: int in [-1,1]:
			var left := a+Vector3.RIGHT*(breadth*0.45*sign_x)
			var right := b+Vector3.RIGHT*(breadth*taper*0.45*sign_x)
			_beam(left,right,3.0,SILVER)
			_beam(left-Vector3.BACK*8,right-Vector3.BACK*8,2.5,FRAME)
			_beam(left,right-Vector3.BACK*8,2,STEEL)
	# Orange ascent chevrons follow the bent facade.
	for i in 3:
		var peak := 89.0+i*7
		for s: int in [-1,1]:
			var p := Vector3(0,peak,55-0.595*(peak-67))
			var q := p+Vector3(9.0*s,-6,3.57)
			_beam(p,q,3.2,STRIPE)
	# The narrower open steel arch behind the foot.
	for s: int in [-1,1]:
		var base := Vector3(8*s,45,90)
		var top := Vector3(5*s,146,22)
		var gap := Vector3(0,0,10)
		_beam(base,top,2.8,FRAME)
		_beam(base-gap,top-gap,2.8,STEEL)
		for k in 10:
			var off := gap if k%2==0 else Vector3.ZERO
			_beam(base.lerp(top,k/10.0)-off,base.lerp(top,(k+1)/10.0)-gap+off,1.35,SILVER)

func _collar(y: float, r: float) -> void:
	_ring(y-5,2.5,r-13,r-1,STEEL)
	_ring(y-2.5,5,r-12,r,GLASS)
	_ring(y+2.5,2,r-13,r-1,IVORY)
	_ring(y+4.5,0.3,r-8,r-6,FRAME)
	_ring(y-5.2,0.4,r-5,r-3,AMBER)
	for i in 24:
		_basis = Basis(UP,i*TAU/24)
		_block(0,y-3,r-1,2.2,6,3,FRAME)
		_block(0,y-0.3,r+0.25,r*0.19,1.0,0.5,AMBER)
		if i%3==0:
			_block(0,y-7,r-5,7,14,14,STEEL)
			_block(0,y-6,r+2,5,12,2,IVORY)
			_block(0,y+7,r-4,1.4,6,1.4,FRAME)
			_block(0,y+13,r-4,2,1.5,2,RED)
		if i%6==3:
			_block(0,y-2,(r+7)*0.5,9,4,r-23,STEEL)
			for s: int in [-1,1]:
				_block(4*s,y+2,(r+7)*0.5,1.2,1,r-23,SILVER)
				_beam(Vector3(2*s,y-12,17),Vector3(4*s,y-2,r-12),1.7,FRAME)

func _cabins() -> void:
	for i in 4:
		_basis = Basis(UP,i*PI/2)
		_block(0,-16,23,12,32,9,STEEL)
		_block(0,-12,25,14,24,8,IVORY)
		_block(0,12,25,14,5,8,IVORY,-1,0.56)
		_block(0,-16,25,9,4,6,STRIPE,0,1.32)
		for k in 4:
			_block(0,k*6-11,29,13,4,0.75,BLACK)
			_block(0,k*6-10,29.6,11,1.6,0.5,CYAN)
			for column in [-3,0,3]:
				_block(column,k*6-11,29.9,0.4,4,0.4,FRAME)
		for s: int in [-1,1]:
			_block(s*7,-12,25,2.2,24,7,STEEL)
			_block(s*8,-12,25,1,24,2,CYAN)
			_block(s*7,-10,28,1.4,20,1.5,IVORY)
			_block(s*7,10,25,2.6,2,7,STRIPE)
			_block(s*7,-12,25,2.6,2,7,STRIPE)
			_block(s*4,-15,28,2.4,2.2,1.2,WHITE)

