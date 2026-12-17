extends RefCounted
## Mount points of the player's jets, and the original voxel airframes and toolkit
## (still used to bake the dreadnought). Guns and stores are in aircraft_stores.gd.
## Shapes are stamped into a grid of 7 cm cells, then meshed with fixed face shading,
## corner occlusion and a one-cell ink outline, so the pixel silhouette holds from every
## view. Meshes are built once per session and shared by the hangar and every flight.
## Each airframe follows its concept sheet in art/jet/concepts (kestrel_A, merlin_A,
## peregrine_B, gyrfalcon_C) and wears its own paint scheme.

const CELL := 0.07
const AIRFRAMES := ["kestrel","merlin","peregrine","gyrfalcon"]
const GLOW := 0.5 # color alpha that marks a light: drawn at full strength, never shaded

# Per airframe, in meters with the nose toward -z (left side is -x): gun barrel and store
# centers (aircraft_stores.DROP below the skin of the imported hull), nozzle exits, the wingtip
# trail point and the tops of the hangar wheel struts. A single engine lists its nozzle as
# two exits close together, so its two flames burn as one.
const LAYOUT := [
	{"cannon":Vector3(2.0,-0.28,0.8),"cannon_extra":Vector3(0.9,-0.58,-0.6),"store":Vector3(1.4,-0.35,1.5),
		"rack":Vector3(2.7,-0.25,2.1),"nozzles":[Vector3(-0.486,0.0,3.75),Vector3(0.486,0.0,3.75)],
		"nozzle_radius":0.33,"wingtip":Vector3(3.69,-0.03,2.34),
		"gear":[Vector3(0.0,-0.22,-2.7),Vector3(-1.1,-0.02,1.5),Vector3(1.1,-0.02,1.5)]},
	{"cannon":Vector3(2.65,-0.51,0.8),"cannon_extra":Vector3(1.2,-0.79,0.6),"store":Vector3(1.95,-0.65,0.95),
		"rack":Vector3(3.2,-0.48,1.05),"nozzles":[Vector3(-0.5,0.0,4.1),Vector3(0.5,0.0,4.1)],
		"nozzle_radius":0.4,"wingtip":Vector3(3.49,-0.2,1.25),
		"gear":[Vector3(0.0,-0.28,-3.1),Vector3(-1.3,-0.14,1.8),Vector3(1.3,-0.14,1.8)]},
	{"cannon":Vector3(1.75,-0.59,2.95),"cannon_extra":Vector3(0.38,-0.39,-0.2),"store":Vector3(1.15,-0.62,2.95),
		"rack":Vector3(2.2,-0.6,3.2),"nozzles":[Vector3(-0.07,0.0,4.35),Vector3(0.07,0.0,4.35)],
		"nozzle_radius":0.25,"wingtip":Vector3(2.73,-0.37,3.65),
		"gear":[Vector3(0.0,-0.2,-3.2),Vector3(-0.9,-0.1,2.6),Vector3(0.9,-0.1,2.6)]},
	{"cannon":Vector3(2.6,-0.5,1.0),"cannon_extra":Vector3(0.9,-1.2,0.0),"store":Vector3(2.0,-0.6,1.1),
		"rack":Vector3(3.15,-0.46,1.85),"nozzles":[Vector3(-0.55,0.0,4.2),Vector3(0.55,0.0,4.2)],
		"nozzle_radius":0.4,"wingtip":Vector3(3.35,-0.15,2.03),
		"gear":[Vector3(0.0,-0.34,-2.7),Vector3(-1.4,-0.2,1.3),Vector3(1.4,-0.2,1.3)]},
	{"cannon":Vector3(2.0,-0.25,1.1),"cannon_extra":Vector3(0.9,-0.57,-0.6),"store":Vector3(1.4,-0.36,1.5),
		"rack":Vector3(2.65,-0.19,1.55),"nozzles":[Vector3(-0.486,0.0,3.75),Vector3(0.486,0.0,3.75)],
		"nozzle_radius":0.33,"wingtip":Vector3(3.68,0.023,-2.08),
		"gear":[Vector3(0.0,-0.22,-2.7),Vector3(-1.05,-0.06,1.5),Vector3(1.05,-0.06,1.5)]},
]

const AMBER := Color("#d8672b")
const WHITE := Color("#e4ebee")
const GLASS := Color("#24585e")
const GLASS_LIGHT := Color("#4f9a98")
const GLASS_SHINE := Color("#bfe9e2")
const FRAME := Color("#1c222b")
const HELMET := Color("#a9b8c2")
const STEEL := Color("#6c7480")
const STEEL_DARK := Color("#4a515c")
const SOOT := Color("#2a2f37")
const HEAT := Color("#6e5b50")
const MAW := Color("#0e1217")
const HOT := Color(1.0,0.72,0.37,GLOW)
const NAV_RED := Color(1.0,0.32,0.28,GLOW)
const NAV_GREEN := Color(0.38,1.0,0.56,GLOW)
const EMPTY := Color(0,0,0,0)

# Paint schemes: top, lighter top panel, panel line, belly, chine side, leading edge, dark trim,
# patch (the second tone of the camouflage panels), accent (stripes, edges and fin caps).
const KESTREL := [Color("#4b596b"),Color("#5a6a7d"),Color("#343e4b"),Color("#8d99a5"),Color("#66737f"),Color("#9aa6b1"),Color("#252c37"),Color("#8d99a5"),Color("#d8672b")]
const MERLIN := [Color("#2b3a55"),Color("#344665"),Color("#1c2639"),Color("#3a4a66"),Color("#26344d"),Color("#e6e0cf"),Color("#151c2b"),Color("#e6e0cf"),Color("#c23b32")]
const PEREGRINE := [Color("#dce2e8"),Color("#e9eef2"),Color("#a9b3bd"),Color("#c4ccd4"),Color("#b9c2cb"),Color("#f2f5f7"),Color("#3a4450"),Color("#9aa6b2"),Color("#2fb8c8")]
const GYRFALCON := [Color("#b8a27a"),Color("#c6b18a"),Color("#8a7553"),Color("#a38e68"),Color("#9c8762"),Color("#d2c09c"),Color("#3e3022"),Color("#5a4632"),Color("#e07a2a")]

static var _cache := {}

## Body and ink meshes of a voxel airframe.
static func meshes(part: String) -> Array:
	if not _cache.has(part):
		var grid := _build(part)
		_cache[part] = [_mesh(grid,false),_mesh(_dilate(grid),true)]
	return _cache[part]

## A grid covering the given box, in meters.
static func _grid(low: Vector3, high: Vector3) -> Grid:
	return Grid.new(Vector3i(floori(low.x/CELL),floori(low.y/CELL),floori(low.z/CELL)),
		Vector3i(ceili(high.x/CELL),ceili(high.y/CELL),ceili(high.z/CELL)))


# ---------------------------------------------------------------- grid and mesher

class Grid:
	var lo: Vector3i
	var size: Vector3i
	var sy: int
	var sz: int
	var cells := PackedColorArray()
	var used := PackedInt32Array()
	var seen := PackedByteArray()

	func _init(low: Vector3i, high: Vector3i) -> void:
		lo = low-Vector3i(2,2,2)
		size = high-low+Vector3i(5,5,5)
		sy = size.x
		sz = size.x*size.y
		cells.resize(size.x*size.y*size.z)
		cells.fill(Color(0,0,0,0))
		seen.resize(cells.size())

	func index(i: int, j: int, k: int) -> int:
		var x := i-lo.x
		var y := j-lo.y
		var z := k-lo.z
		if x < 2 or y < 2 or z < 2 or x >= size.x-2 or y >= size.y-2 or z >= size.z-2: return -1
		return x+y*sy+z*sz

	func paint(i: int, j: int, k: int, color: Color) -> void:
		if color.a <= 0.0: return
		var n := index(i,j,k)
		if n < 0: return
		cells[n] = color
		if seen[n] == 0:
			seen[n] = 1
			used.append(n)

	func erase(i: int, j: int, k: int) -> void:
		var n := index(i,j,k)
		if n >= 0: cells[n] = Color(0,0,0,0)

	func filled(i: int, j: int, k: int) -> bool:
		var n := index(i,j,k)
		return n >= 0 and cells[n].a > 0.0

	func cell_of(n: int) -> Vector3i:
		return Vector3i(n%sy,(n/sy)%size.y,n/sz)+lo

	func step(d: Vector3i) -> int:
		return d.x+d.y*sy+d.z*sz


const NORMALS := [Vector3i(0,1,0),Vector3i(0,-1,0),Vector3i(-1,0,0),Vector3i(1,0,0),Vector3i(0,0,-1),Vector3i(0,0,1)]
const TANGENT_U := [Vector3i(1,0,0),Vector3i(1,0,0),Vector3i(0,0,1),Vector3i(0,0,-1),Vector3i(-1,0,0),Vector3i(1,0,0)]
const TANGENT_V := [Vector3i(0,0,1),Vector3i(0,0,-1),Vector3i(0,1,0),Vector3i(0,1,0),Vector3i(0,1,0),Vector3i(0,1,0)]
# Light from above, a little from the right and the front.
const FACE_SHADE := [1.0,0.62,0.78,0.9,0.88,0.7]
const OCCLUSION := [0.6,0.75,0.88,1.0]
const CORNERS := [Vector2i(-1,-1),Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1)]

static func _mesh(g: Grid, ink: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	var out_step: Array[int] = []
	var u_step: Array[int] = []
	var v_step: Array[int] = []
	var flip: Array[bool] = []
	for f in 6:
		out_step.append(g.step(NORMALS[f]))
		u_step.append(g.step(TANGENT_U[f]))
		v_step.append(g.step(TANGENT_V[f]))
		var cross := Vector3(TANGENT_U[f]).cross(Vector3(TANGENT_V[f]))
		flip.append(cross.dot(Vector3(NORMALS[f])) > 0.0)
	var ao: Array[int] = [3,3,3,3]
	for n in g.used:
		var color: Color = g.cells[n]
		if color.a <= 0.0: continue
		var glow := color.a < 0.99
		var cell := Vector3(g.cell_of(n))
		for f in 6:
			var out: int = n+out_step[f]
			if g.cells[out].a > 0.0: continue
			var u := Vector3(TANGENT_U[f])*0.5
			var v := Vector3(TANGENT_V[f])*0.5
			var center := cell+Vector3(NORMALS[f])*0.5
			var base := verts.size()
			for c in 4:
				var corner: Vector2i = CORNERS[c]
				verts.append((center+u*corner.x+v*corner.y)*CELL)
				if ink: continue
				normals.append(Vector3(NORMALS[f]))
				if glow:
					ao[c] = 3
					colors.append(Color(color,0.0))
					continue
				var side_u: bool = g.cells[out+u_step[f]*corner.x].a > 0.0
				var side_v: bool = g.cells[out+v_step[f]*corner.y].a > 0.0
				var diagonal: bool = g.cells[out+u_step[f]*corner.x+v_step[f]*corner.y].a > 0.0
				ao[c] = 0 if side_u and side_v else 3-int(side_u)-int(side_v)-int(diagonal)
				var shade: float = FACE_SHADE[f]*OCCLUSION[ao[c]]
				# Opaque hangar paint uses RGB. Flight removes just the baked face
				# multiplier using alpha, retaining corner occlusion. Zero marks a light.
				colors.append(Color(color.r*shade,color.g*shade,color.b*shade,FACE_SHADE[f]))
			# Split along the brighter diagonal so occlusion does not streak across the face.
			var quad := [0,1,2,0,2,3] if ao[0]+ao[2] >= ao[1]+ao[3] else [0,1,3,1,2,3]
			if flip[f]:
				for t in 2:
					var a: int = quad[t*3+1]
					quad[t*3+1] = quad[t*3+2]
					quad[t*3+2] = a
			for q: int in quad:
				order.append(base+q)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	if not ink:
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# One cell of ink around every filled cell; drawn inside out, it shows only at the silhouette.
static func _dilate(g: Grid) -> Grid:
	# One cell past the source's paintable range on every side.
	var shell := Grid.new(g.lo+Vector3i(1,1,1),g.lo+g.size-Vector3i(2,2,2))
	for n in g.used:
		if g.cells[n].a <= 0.0: continue
		var c := g.cell_of(n)
		shell.paint(c.x,c.y,c.z,Color.BLACK)
		for d: Vector3i in NORMALS:
			shell.paint(c.x+d.x,c.y+d.y,c.z+d.z,Color.BLACK)
	return shell


# ---------------------------------------------------------------- shape stamps

static func _cells(a: float, b: float) -> Array:
	return range(floori(a/CELL)-1,ceili(b/CELL)+2)

# Lofted round body along z. stations: [z, half width, half height, center y], linear between.
# paint(p, v, u): v is height in the section (-1 belly .. 1 top), u is 0 on the center line
# and 1 at the side skin. A transparent color leaves the cell alone.
static func _station(stations: Array, z: float) -> Vector3:
	for s in stations.size()-1:
		var a: Array = stations[s]
		var b: Array = stations[s+1]
		if z >= a[0] and z <= b[0]:
			var t: float = (z-a[0])/(b[0]-a[0])
			return Vector3(lerpf(a[1],b[1],t),lerpf(a[2],b[2],t),lerpf(a[3],b[3],t))
	return Vector3(-1.0,-1.0,0.0)

static func _loft(g: Grid, stations: Array, paint: Callable) -> void:
	var first: Array = stations[0]
	var last: Array = stations[stations.size()-1]
	for k: int in _cells(first[0],last[0]):
		var z := k*CELL
		var s := _station(stations,z)
		if s.x <= 0.0: continue
		for j: int in _cells(s.z-s.y,s.z+s.y):
			var y := j*CELL
			var v := (y-s.z)/s.y
			if absf(v) > 1.0: continue
			# Rounder above the chine, flatter toward the belly.
			var reach := pow(1.0-pow(absf(v),2.0 if v > 0.0 else 3.2),1.0/2.2)*s.x
			var span := roundi(reach/CELL)
			for i in range(-span,span+1):
				g.paint(i,j,k,paint.call(Vector3(i*CELL,y,z),v,absf(i*CELL)/maxf(reach,0.001)))

# Flat surface from a trapezoid half planform, mirrored to both sides: root and tip span,
# leading and trailing edge z at each, the mid plane and half thickness at root and tip.
# paint(p, f, s, top): f runs root to tip, s leading to trailing edge, top marks the upper skin.
static func _plate(g: Grid, root_x: float, tip_x: float, root_le: float, root_te: float,
		tip_le: float, tip_te: float, y: float, root_half: float, tip_half: float, paint: Callable) -> void:
	var mid := roundi(y/CELL)
	for i: int in range(roundi(root_x/CELL),roundi(tip_x/CELL)+1):
		var x := i*CELL
		var f := clampf((x-root_x)/(tip_x-root_x),0.0,1.0)
		var le := lerpf(root_le,tip_le,f)
		var te := lerpf(root_te,tip_te,f)
		for k: int in _cells(le,te):
			var z := k*CELL
			if z < le or z > te: continue
			var s := (z-le)/maxf(te-le,0.001)
			var half := lerpf(root_half,tip_half,f)*(0.35+0.65*sin(PI*clampf(s,0.0,1.0)))
			var rows := floori(half/CELL+0.5)
			for j in range(mid-rows,mid+rows+1):
				var color: Color = paint.call(Vector3(x,j*CELL,z),f,s,j == mid+rows)
				g.paint(i,j,k,color)
				if i != 0: g.paint(-i,j,k,paint.call(Vector3(-x,j*CELL,z),f,s,j == mid+rows))

# Twin fins rising from (±x0, y0), canted outward; planform in (z, height). Two cells thick,
# so markings go on the outer skin only and never show mirrored from inside.
# paint(p, f, s, outer): f runs root to tip, s leading to trailing edge, outer marks the
# outside skin.
static func _fins(g: Grid, x0: float, y0: float, height: float, cant: float,
		root_le: float, root_te: float, tip_le: float, tip_te: float, paint: Callable) -> void:
	var rise := cos(cant)
	var lean := sin(cant)
	for j: int in range(roundi(y0/CELL),roundi((y0+height*rise)/CELL)+1):
		var h := (j*CELL-y0)/rise
		var f := clampf(h/height,0.0,1.0)
		var at := x0+h*lean
		var le := lerpf(root_le,tip_le,f)
		var te := lerpf(root_te,tip_te,f)
		for k: int in _cells(le,te):
			var z := k*CELL
			if z < le or z > te: continue
			var s := (z-le)/maxf(te-le,0.001)
			var outside := roundi(at/CELL)+1
			for i: int in [outside-1,outside]:
				for side: int in [-1,1]:
					g.paint(i*side,j,k,paint.call(Vector3(i*CELL*side,j*CELL,z),f,s,i == outside))

# Round body along z around (x, y): radius(along 0..1) gives the profile.
# paint(p, along, radial, angle): radial runs 0 at the axis to 1 at the skin.
static func _tube(g: Grid, x: float, y: float, z0: float, z1: float, radius: Callable, paint: Callable) -> void:
	for k: int in _cells(z0,z1):
		var z := k*CELL
		if z < z0-CELL*0.5 or z > z1+CELL*0.5: continue
		var along := clampf((z-z0)/maxf(z1-z0,0.001),0.0,1.0)
		var r: float = radius.call(along)
		if r <= 0.0: continue
		for j: int in _cells(y-r,y+r):
			for i: int in _cells(x-r,x+r):
				var d := Vector2(i*CELL-x,j*CELL-y)
				if d.length() > maxf(r,CELL*0.5): continue
				g.paint(i,j,k,paint.call(Vector3(i*CELL,j*CELL,z),along,d.length()/maxf(r,0.001),atan2(d.y,d.x)))

static func _ellipsoid(g: Grid, center: Vector3, radii: Vector3, paint: Callable) -> void:
	for k: int in _cells(center.z-radii.z,center.z+radii.z):
		for j: int in _cells(center.y-radii.y,center.y+radii.y):
			for i: int in _cells(center.x-radii.x,center.x+radii.x):
				var p := Vector3(i*CELL,j*CELL,k*CELL)
				var q := (p-center)/radii
				if q.length_squared() <= 1.0:
					g.paint(i,j,k,paint.call(p,q))

static func _box(g: Grid, low: Vector3, high: Vector3, paint: Callable) -> void:
	for k: int in range(roundi(low.z/CELL),roundi(high.z/CELL)+1):
		for j: int in range(roundi(low.y/CELL),roundi(high.y/CELL)+1):
			for i: int in range(roundi(low.x/CELL),roundi(high.x/CELL)+1):
				g.paint(i,j,k,paint.call(Vector3(i*CELL,j*CELL,k*CELL)))


# Glass over a seated crew member's helmet, seen from above and from either side.
static func _seat(q: Vector3, head: Vector3) -> bool:
	return Vector3(q.x/0.32,(q.y-head.y)/0.26,(q.z-head.z)/0.17).length() < 1.0

# Angular two-tone patches for the upper skin, mirrored left to right.
static func _splinter(x: float, z: float) -> bool:
	var a := floori((absf(x)*0.62+z*0.38)/0.85)
	var b := floori((z*0.74-absf(x)*0.45)/1.15)
	return (a+b)%2 == 0

# ---------------------------------------------------------------- parts

static func _build(part: String) -> Grid:
	match part:
		"kestrel": return _kestrel()
		"merlin": return _merlin()
		"peregrine": return _peregrine()
		"gyrfalcon": return _gyrfalcon()
	push_error("unknown aircraft part %s" % part)
	return Grid.new(Vector3i.ZERO,Vector3i.ONE)

# True on the one-cell band at this distance along an axis: panel lines and stripes.
static func _on(value: float, at: float) -> bool:
	return absf(value-at) < CELL*0.5

# Large angular camouflage panels, mirrored left to right; size scales the pattern.
static func _patch(x: float, z: float, size: float) -> bool:
	return _splinter(x/size,z/size)

# Glass over the cockpit: a frame on the sill and across the windscreen bow, the helmet,
# a highlight up front. rail is the sill height, bow the z of the windscreen frame.
static func _canopy(g: Grid, body: Array, center: Vector3, radii: Vector3, bow: float, head: Vector3) -> void:
	_ellipsoid(g,center,radii,func(q: Vector3, n: Vector3) -> Color:
		var s := _station(body,q.z)
		var rail := s.z+s.y*0.78
		if q.y < rail-CELL*0.5: return EMPTY
		if q.y < rail+CELL*0.5: return FRAME
		if _on(q.z,bow): return FRAME
		if _seat(q,head): return HELMET
		if n.y > 0.7 and q.z < bow+0.1 and q.z > center.z-radii.z*0.85: return GLASS_SHINE
		if n.x < -0.3 and n.y > 0.3: return GLASS_LIGHT
		return GLASS)

# Wings and stabilizers: accent leading edge, a hinge line ahead of darker flaps, top panels.
static func _surface(p: Array, q: Vector3, s: float, top: bool, edge: float, flap: float, size: float) -> Color:
	if s < edge: return p[8]
	if absf(s-flap) < 0.035: return p[2]
	if s > flap: return p[0].darkened(0.07)
	return p[7] if top and _patch(q.x,q.z,size) else p[0]

static func _nav_lights(q: Vector3, span: float, s: float) -> Color:
	if absf(q.x) > span-CELL*1.5 and s < 0.3: return NAV_GREEN if q.x > 0.0 else NAV_RED
	return EMPTY

# Concept A: cranked arrow wing, canards, twin outward-canted tails, chined nose,
# an amber stripe down the spine and amber leading edges.
static func _kestrel() -> Grid:
	var g := _grid(Vector3(-3.9,-0.7,-5.0),Vector3(3.9,1.6,4.0))
	var p: Array = KESTREL
	var body := [[-4.6,0.02,0.02,0.0],[-4.2,0.12,0.08,0.0],[-3.6,0.24,0.16,0.02],[-2.9,0.34,0.23,0.04],
		[-2.1,0.42,0.29,0.06],[-1.2,0.48,0.33,0.07],[-0.2,0.56,0.35,0.06],[0.9,0.66,0.35,0.04],
		[2.0,0.72,0.33,0.02],[2.9,0.7,0.31,0.0],[3.3,0.62,0.28,0.0]]
	var wing := func(q: Vector3, f: float, s: float, top: bool) -> Color:
		var light := _nav_lights(q,3.7,s)
		if light.a > 0.0: return light
		return _surface(p,q,s,top,0.1,0.84,1.0)
	_plate(g,0.55,2.1,-0.7,2.9,1.05,2.9,0.0,0.13,0.08,wing)
	_plate(g,2.1,3.7,1.05,2.9,2.45,2.95,0.0,0.08,0.04,wing)
	# Canards ahead of the wing root.
	_plate(g,0.4,1.4,-2.5,-1.7,-1.95,-1.65,0.12,0.05,0.03,func(q: Vector3, f: float, s: float, top: bool) -> Color:
		return p[8] if s < 0.2 else p[0])
	# Side intakes under the canards: pale lips around a dark mouth.
	for side: float in [-1.0,1.0]:
		var inner := 0.4*side
		var outer := 0.8*side
		_box(g,Vector3(minf(inner,outer),-0.3,-1.55),Vector3(maxf(inner,outer),0.02,1.4),func(q: Vector3) -> Color:
			var x := absf(q.x)
			if q.z < -1.45:
				return MAW if x > 0.47 and x < 0.73 and q.y > -0.24 and q.y < -0.04 else p[5]
			if q.y < -0.23: return p[3]
			return p[4] if x > 0.73 else p[0])
	_loft(g,body,func(q: Vector3, v: float, u: float) -> Color:
		if q.z < -4.15: return p[6]
		if v < -0.3: return p[3]
		if v < 0.05 and u > 0.8: return p[4]
		if q.z > -3.0 and q.z < -2.45 and v > 0.4 and u < 0.65: return p[6]
		if v > 0.55 and absf(q.x) < 0.11 and q.z > -0.75: return p[8]
		if v > 0.2 and (_on(q.z,-3.2) or _on(q.z,0.4) or _on(q.z,2.3)): return p[2]
		return p[7] if v > 0.3 and _patch(q.x,q.z,1.0) else p[0])
	# Spine behind the canopy, the amber stripe running down its middle.
	_loft(g,[[-0.75,0.02,0.02,0.4],[-0.1,0.18,0.1,0.38],[1.3,0.22,0.12,0.36],[2.4,0.18,0.1,0.32],[3.0,0.08,0.05,0.28]],
		func(q: Vector3, v: float, u: float) -> Color:
			if absf(q.x) < 0.11: return p[8]
			return p[1] if u < 0.5 else p[0])
	_canopy(g,body,Vector3(0,0.38,-1.7),Vector3(0.3,0.34,0.95),-2.1,Vector3(0,0.52,-1.5))
	_fins(g,0.5,0.28,1.55,0.5,1.5,3.15,2.85,3.35,func(q: Vector3, f: float, s: float, outer: bool) -> Color:
		if f > 0.84: return p[8]
		if f > 0.8: return p[6]
		if s < 0.08: return p[5]
		if outer and absf(s-0.42) < 0.12 and f > 0.2 and f < 0.7: return p[7]
		if absf(s-0.76) < 0.035: return p[2]
		return p[0].darkened(0.06) if s > 0.76 else p[0])
	_nozzles(g,0.36,0.0,3.2,3.75,0.3,0.27,STEEL)
	_box(g,Vector3(0,0,-4.9),Vector3(0,0,-4.6),func(q: Vector3) -> Color: return STEEL)
	return g

# Concept A: heavy, broad flat nose, big square intakes beside the cockpit, cropped delta,
# tall upright twin fins, red stripe and edges over navy and ivory.
static func _merlin() -> Grid:
	var g := _grid(Vector3(-4.1,-0.7,-5.3),Vector3(4.1,2.3,4.3))
	var p: Array = MERLIN
	var body := [[-5.0,0.03,0.03,0.0],[-4.6,0.22,0.11,0.0],[-4.0,0.36,0.19,0.02],[-3.2,0.46,0.27,0.04],
		[-2.2,0.52,0.33,0.06],[-1.0,0.58,0.37,0.06],[0.4,0.7,0.39,0.05],[1.8,0.84,0.39,0.03],
		[3.0,0.88,0.37,0.0],[3.7,0.84,0.35,0.0]]
	_plate(g,0.85,3.9,-0.4,3.4,2.5,3.25,0.0,0.15,0.06,func(q: Vector3, f: float, s: float, top: bool) -> Color:
		var light := _nav_lights(q,3.9,s)
		if light.a > 0.0: return light
		if absf(q.x) > 3.7: return p[8]
		return _surface(p,q,s,top,0.09,0.86,1.25))
	# Square intakes with slanted ivory lips.
	for side: float in [-1.0,1.0]:
		var inner := 0.52*side
		var outer := 1.1*side
		_box(g,Vector3(minf(inner,outer),-0.38,-2.3),Vector3(maxf(inner,outer),0.2,1.8),func(q: Vector3) -> Color:
			var x := absf(q.x)
			var front := -2.15-(q.y+0.38)*0.35
			if q.z < front-CELL*0.5: return EMPTY
			if q.z < front+CELL*1.5:
				return MAW if x > 0.62 and x < 1.0 and q.y > -0.3 and q.y < 0.12 else p[5]
			if q.z < front+0.6: return p[5]
			if q.y < -0.31: return p[3]
			return p[4] if x > 1.03 else p[0])
	_loft(g,body,func(q: Vector3, v: float, u: float) -> Color:
		if q.z < -4.3: return p[5]
		if _on(q.z,-4.3): return p[2]
		if v < -0.3: return p[3]
		if v > 0.5 and absf(q.x) < 0.13: return p[8]
		if v < 0.05 and u > 0.8: return p[4]
		if q.z > -3.6 and q.z < -3.0 and v > 0.4 and u < 0.65: return p[6]
		if v > 0.2 and (_on(q.z,-1.5) or _on(q.z,0.6) or _on(q.z,2.2)): return p[2]
		return p[7] if v > 0.3 and _patch(q.x,q.z,1.25) else p[0])
	_loft(g,[[-0.9,0.02,0.02,0.44],[-0.2,0.22,0.12,0.43],[1.6,0.28,0.14,0.41],[2.8,0.22,0.11,0.37],[3.4,0.1,0.06,0.34]],
		func(q: Vector3, v: float, u: float) -> Color:
			if absf(q.x) < 0.13: return p[8]
			return p[1] if u < 0.5 else p[0])
	_canopy(g,body,Vector3(0,0.42,-2.3),Vector3(0.32,0.34,1.05),-2.75,Vector3(0,0.56,-2.05))
	_fins(g,0.78,0.36,1.8,0.06,1.6,3.6,2.85,3.75,func(q: Vector3, f: float, s: float, outer: bool) -> Color:
		if f > 0.84: return p[8]
		if f > 0.8: return p[6]
		if absf(s-(0.62-f*0.45)) < 0.1 and f < 0.75: return p[7]
		if s < 0.07: return p[6]
		return p[0].darkened(0.06) if s > 0.8 else p[0])
	_nozzles(g,0.5,0.0,3.6,4.1,0.38,0.35,p[8])
	_box(g,Vector3(0,0,-5.2),Vector3(0,0,-5.0),func(q: Vector3) -> Color: return STEEL)
	return g

# Concept B: needle fuselage, a single engine, a thin arrow wing set far back, small canards
# and one tall fin; silver-white with cyan edges and stripes.
static func _peregrine() -> Grid:
	var g := _grid(Vector3(-3.8,-0.6,-5.9),Vector3(3.8,2.4,4.6))
	var p: Array = PEREGRINE
	var body := [[-5.6,0.01,0.01,0.0],[-5.0,0.06,0.06,0.0],[-4.2,0.13,0.13,0.01],[-3.2,0.21,0.2,0.03],
		[-2.2,0.27,0.26,0.05],[-1.0,0.31,0.29,0.05],[0.4,0.34,0.31,0.04],[2.0,0.36,0.32,0.02],
		[3.4,0.36,0.32,0.0],[3.85,0.33,0.3,0.0]]
	_plate(g,0.25,3.6,0.6,3.7,3.3,3.75,-0.02,0.1,0.03,func(q: Vector3, f: float, s: float, top: bool) -> Color:
		var light := _nav_lights(q,3.6,s)
		if light.a > 0.0: return light
		# One grey sweep across each wing instead of the camouflage panels.
		if top and s > 0.13 and absf(s-(0.62-f*0.3)) < 0.1 and f > 0.1 and f < 0.8: return p[7]
		return _surface(p,q,s,false,0.13,0.86,1.1))
	_plate(g,0.2,0.85,-3.35,-2.8,-3.0,-2.8,0.04,0.035,0.03,func(q: Vector3, f: float, s: float, top: bool) -> Color:
		return p[8] if s < 0.3 else p[0])
	# Small cheek intakes ahead of the wing.
	for side: float in [-1.0,1.0]:
		var inner := 0.22*side
		var outer := 0.44*side
		_box(g,Vector3(minf(inner,outer),-0.2,-1.3),Vector3(maxf(inner,outer),0.06,1.4),func(q: Vector3) -> Color:
			if q.z < -1.22: return MAW if absf(q.x) > 0.27 and q.y > -0.14 and q.y < 0.02 else p[5]
			return p[3] if q.y < -0.14 else p[0])
	_loft(g,body,func(q: Vector3, v: float, u: float) -> Color:
		if q.z < -5.05: return p[8]
		if v < -0.35: return p[3]
		if v > 0.55 and absf(q.x) < 0.08 and q.z > -4.4: return p[8]
		if absf(v) < 0.09 and u > 0.8 and q.z > -3.6: return p[8]
		if q.z > -3.9 and q.z < -3.4 and v > 0.4 and u < 0.65: return p[6]
		if v > 0.2 and (_on(q.z,-0.6) or _on(q.z,1.6)): return p[2]
		return p[0])
	_canopy(g,body,Vector3(0,0.28,-2.65),Vector3(0.22,0.28,1.1),-3.15,Vector3(0,0.4,-2.4))
	# One tall fin: drawn as the twin fins pressed together on the center line.
	_fins(g,0.0,0.24,1.95,0.0,2.0,3.8,3.55,3.95,func(q: Vector3, f: float, s: float, outer: bool) -> Color:
		if f > 0.85: return p[8]
		if f > 0.81: return p[6]
		if s < 0.08: return p[5]
		if absf(s-(0.55-f*0.25)) < 0.1 and f > 0.15 and f < 0.75: return p[7]
		return p[0].darkened(0.06) if s > 0.8 else p[0])
	_nozzles(g,0.0,0.0,3.8,4.35,0.3,0.27,STEEL)
	_box(g,Vector3(0,0,-5.85),Vector3(0,0,-5.6),func(q: Vector3) -> Color: return STEEL)
	return g

# Concept C: armored attacker, a thick body, short broad wings, intakes under the cockpit,
# armor blisters at the wing roots and outward-canted twin fins; sand with brown panels.
static func _gyrfalcon() -> Grid:
	var g := _grid(Vector3(-3.7,-0.8,-4.9),Vector3(3.7,2.2,4.4))
	var p: Array = GYRFALCON
	var body := [[-4.6,0.03,0.03,-0.05],[-4.2,0.18,0.13,-0.04],[-3.5,0.34,0.25,-0.02],[-2.6,0.48,0.34,0.02],
		[-1.6,0.6,0.4,0.05],[-0.4,0.74,0.44,0.06],[0.8,0.9,0.44,0.05],[2.0,1.0,0.43,0.03],
		[3.0,1.02,0.41,0.0],[3.6,0.96,0.39,0.0]]
	_plate(g,0.9,3.5,-0.1,2.7,1.5,2.4,0.0,0.2,0.1,func(q: Vector3, f: float, s: float, top: bool) -> Color:
		var light := _nav_lights(q,3.5,s)
		if light.a > 0.0: return light
		if absf(q.x) > 3.3 and s > 0.15: return p[6]
		return _surface(p,q,s,top,0.15,0.84,1.0))
	for side: float in [-1.0,1.0]:
		var inner := 0.5*side
		var outer := 1.05*side
		_box(g,Vector3(minf(inner,outer),-0.48,-2.4),Vector3(maxf(inner,outer),0.04,1.5),func(q: Vector3) -> Color:
			var x := absf(q.x)
			if q.z < -2.3:
				var mouth := Vector2(x-0.775,q.y+0.22)
				return MAW if absf(mouth.x)+absf(mouth.y) < 0.3 and absf(mouth.x) < 0.22 and absf(mouth.y) < 0.2 else p[5]
			if q.y < -0.41: return p[3]
			return p[4] if x > 0.98 else p[0])
		# Armor blister over the wing root.
		_ellipsoid(g,Vector3(1.0*side,0.26,0.8),Vector3(0.36,0.26,1.3),func(q: Vector3, n: Vector3) -> Color:
			if n.y > 0.55 and absf(n.z) < 0.5: return p[7]
			return p[1] if n.y > 0.0 else p[4])
	_loft(g,body,func(q: Vector3, v: float, u: float) -> Color:
		if q.z < -4.15: return p[6]
		if v < -0.3: return p[3]
		if v > 0.5 and absf(q.x) < 0.13 and q.z > -3.9: return p[8]
		if v < 0.05 and u > 0.8: return p[4]
		if q.z > -3.4 and q.z < -2.9 and v > 0.4 and u < 0.65: return p[6]
		if v > 0.2 and (_on(q.z,-1.2) or _on(q.z,0.2) or _on(q.z,2.4)): return p[2]
		return p[7] if v > 0.3 and _patch(q.x,q.z,0.9) else p[0])
	_loft(g,[[-0.9,0.02,0.02,0.46],[-0.2,0.24,0.12,0.45],[1.8,0.3,0.14,0.43],[3.0,0.22,0.1,0.38],[3.5,0.1,0.06,0.35]],
		func(q: Vector3, v: float, u: float) -> Color:
			if absf(q.x) < 0.13: return p[8]
			return p[1] if u < 0.5 else p[0])
	_canopy(g,body,Vector3(0,0.42,-2.2),Vector3(0.3,0.36,0.95),-2.6,Vector3(0,0.56,-2.0))
	_fins(g,0.85,0.38,1.6,0.32,1.8,3.5,2.9,3.65,func(q: Vector3, f: float, s: float, outer: bool) -> Color:
		if f > 0.85: return p[8]
		if f > 0.81: return p[6]
		if s < 0.07: return p[5]
		if outer and absf(s-0.45) < 0.15 and f > 0.25 and f < 0.65: return p[7]
		return p[0].darkened(0.06) if s > 0.8 else p[0])
	_nozzles(g,0.55,0.0,3.6,4.2,0.41,0.38,STEEL)
	return g

# Twin engine nozzles: a heat band, petals around the rim, a recessed glowing core.
# rim tints the outermost band; x = 0 draws a single nozzle.
static func _nozzles(g: Grid, x: float, y: float, z0: float, z1: float, r0: float, r1: float, rim: Color) -> void:
	for side: float in [-1.0,1.0]:
		var cx := x*side
		_tube(g,cx,y,z0,z1,func(t: float) -> float: return lerpf(r0,r1,t),
			func(q: Vector3, along: float, radial: float, angle: float) -> Color:
				var last := q.z > z1-CELL*0.5
				var next := q.z > z1-CELL*1.5
				if last and radial < 0.78: return EMPTY
				if next and radial < 0.6: return HOT
				if next and radial < 0.78: return SOOT
				if radial > 0.8 and q.z > z1-CELL*2.5: return rim
				if along < 0.22: return HEAT
				return STEEL if posmod(floori((angle+PI)/TAU*10.0),2) == 0 else STEEL_DARK)
