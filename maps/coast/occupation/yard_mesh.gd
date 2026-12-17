extends RefCounted
## Metre-scale construction kit. One solid surface and one optional light batch
## per object, even when a span has hundreds of lamps and fasteners.
enum { PLATE, VENTS, DUCTS, CAUTION, CARGO, LIGHT, BAY, WINDOWS }
const CARBON := Color("252934")
const DARK := Color("414550")
const STEEL := Color("727684")
const ALLOY := Color("a8a9ae")
const IVORY := Color("dbd1bf")
const OCHRE := Color("d5671f")
const AMBER := Color("ff993b")
const LAMP := Color("ffcf80")
const RED := Color("ff2421")
const ICE := Color("84dfff")
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const CORNERS := [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
const ORDER := [0,1,2,0,2,3]
const PLATING := preload("res://maps/coast/occupation/plating.gdshader")
const AURA := preload("res://maps/coast/occupation/aura.gdshader")

var _steel := SurfaceTool.new()
var _fx := SurfaceTool.new()
var _glows := false
var _margin := 0.0
var _paint: ShaderMaterial
var _halo: ShaderMaterial

func _init() -> void:
	_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fx.begin(Mesh.PRIMITIVE_TRIANGLES)
	_paint = ShaderMaterial.new()
	_paint.shader = PLATING
	_paint.set_shader_parameter("sunrise",preload("res://maps/coast/occupation/dawn.gd").LIGHT.normalized())
	_paint.set_shader_parameter("plating",preload("res://art/coast_sf/hull_plating.png"))
	_paint.set_shader_parameter("trims",preload("res://art/coast_sf/rail_trims.png"))
	_halo = ShaderMaterial.new()
	_halo.shader = AURA

func mount(parent: Node3D, label: String, pose := Transform3D.IDENTITY) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = label
	mesh.mesh = _steel.commit()
	mesh.material_override = _paint
	mesh.transform = pose
	parent.add_child(mesh)
	if _glows:
		var lamps := MeshInstance3D.new()
		lamps.name = "LightSpill"
		lamps.mesh = _fx.commit()
		lamps.material_override = _halo
		lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamps.extra_cull_margin = _margin
		mesh.add_child(lamps)
	return mesh

# UV maps a continuous tile in metres, or one horizontal band of the trim atlas.
# UV2.x selects the finish, UV2.y keeps the full face height for edge wear.
func face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,paint: Color,kind := PLATE,tile := 13.0) -> void:
	var u := b-a
	var v := d-a
	var width := u.length()
	var height := v.length()
	var normal := u.cross(v).normalized()
	var scale_uv := Vector2(width,height)/tile
	var start := Vector2(a.dot(u.normalized()),a.dot(v.normalized()))/tile
	if kind != PLATE:
		scale_uv = Vector2(maxf(0.25,width/(height*4.0)),1.0)
		start = Vector2.ZERO
	var points := [a,b,c,d]
	_steel.set_normal(normal)
	_steel.set_color(paint)
	for k: int in ORDER:
		var corner: Vector2 = CORNERS[k]
		_steel.set_uv(start+scale_uv*corner)
		_steel.set_uv2(Vector2(kind,corner.y))
		_steel.add_vertex(points[k])

func box(at: Vector3,size: Vector3,paint: Color,kind := PLATE,turn := Basis.IDENTITY) -> void:
	var x := turn.x*size.x*0.5
	var y := turn.y*size.y*0.5
	var z := turn.z*size.z*0.5
	var caps := LIGHT if kind == LIGHT else PLATE
	for sign_x: float in [-1.0,1.0]:
		var p := at+z*sign_x
		face(p-x+y,p+x+y,p+x-y,p-x-y,paint,kind)
		p = at+x*sign_x
		face(p-z+y,p+z+y,p+z-y,p-z-y,paint,caps)
		p = at+y*sign_x
		face(p-x-z,p+x-z,p+x+z,p-x+z,paint,caps)

func bar(a: Vector3,b: Vector3,width: float,depth: float,paint: Color,kind := PLATE) -> void:
	var axis := a.direction_to(b)
	var out := axis.cross(UP if absf(axis.y)<0.98 else X).normalized()
	box((a+b)*0.5,Vector3(a.distance_to(b),width,depth),paint,kind,Basis(axis,out.cross(axis),out))

# An eight-sided footprint with controllable shoulders and rake.
func block(base: Vector3,bottom: Vector2,top: Vector2,h: float,paint: Color,
		cut := 2.0,shift := Vector2.ZERO,kind := PLATE) -> void:
	var lower := _outline(base,bottom,cut)
	var upper := _outline(base+Vector3(shift.x,h,shift.y),top,cut)
	for i in 8:
		var j := (i+1)%8
		face(upper[i],upper[j],lower[j],lower[i],paint,kind)
	for ring in [lower,upper]:
		for k in [1,3,5]:
			face(ring[0],ring[k],ring[k+1],ring[k+2],paint,LIGHT if kind==LIGHT else PLATE)

func _outline(at: Vector3,size: Vector2,cut: float) -> PackedVector3Array:
	var x := size.x*0.5
	var z := size.y*0.5
	var t := minf(cut,minf(x,z)*0.75)
	return PackedVector3Array([at+Vector3(-x+t,0,z),at+Vector3(x-t,0,z),at+Vector3(x,0,z-t),
		at+Vector3(x,0,-z+t),at+Vector3(x-t,0,-z),at+Vector3(-x+t,0,-z),
		at+Vector3(-x,0,-z+t),at+Vector3(-x,0,z-t)])

func tube(a: Vector3,b: Vector3,r: float,paint: Color,sides := 12,kind := PLATE,caps := false) -> void:
	var axis := a.direction_to(b)
	var up := Z if absf(axis.y)>0.95 else UP
	var right := axis.cross(up).normalized()
	up = right.cross(axis)
	var last := up*r
	for i in range(1,sides+1):
		var theta := TAU*i/sides
		var edge := (up*cos(theta)+right*sin(theta))*r
		face(a+last,b+last,b+edge,a+edge,paint,kind,9.0)
		if caps:
			for p in [a,b]:
				face(p+last,p+edge,p+(last+edge)*0.04,p,paint,kind)
		last = edge

func glow(at: Vector3,r: float,tint: Color,strength := 0.5) -> void:
	_sprite(at,at,r,tint,strength)

func shaft(a: Vector3,b: Vector3,r: float,tint: Color,strength := 0.55) -> void:
	_sprite(a,b,r,tint,strength)

func _sprite(a: Vector3,b: Vector3,r: float,tint: Color,strength: float) -> void:
	_glows = true
	_margin = maxf(absf(r),_margin)
	var cone := a != b
	_fx.set_color(tint)
	_fx.set_uv2(Vector2(r,-strength if cone else strength))
	_fx.set_normal(a.direction_to(b) if cone else UP)
	for i: int in ORDER:
		var st: Vector2 = CORNERS[i]
		_fx.set_uv(st)
		_fx.add_vertex(a.lerp(b,st.y))

func strip(a: Vector3,b: Vector3,r: float,tint := LAMP,spill := 0.34) -> void:
	bar(a,b,r,r,tint,LIGHT)
	if spill <= 0.0: return
	# One camera-facing ribbon along the full fixture, no chain of point halos.
	_sprite(a,b,-r*7.4,tint,spill)

func beacon(foot: Vector3,h: float,tint := RED) -> void:
	var top := foot+UP*h
	var size := clampf(h*0.038,0.32,1.35)
	tube(foot,foot+UP*h*0.53,size*1.4,STEEL,6)
	tube(foot+UP*h*0.50,top,size*0.53,CARBON,6)
	box(top,Vector3.ONE*size*1.55,tint,LIGHT)
	glow(top,size*11.0,tint,1.2)
	glow(top,size*3.3,Color("fff1c9"),0.8)
