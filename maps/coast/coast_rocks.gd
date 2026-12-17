extends RefCounted
## Rocks for the coast map as faceted meshes: fractured sandstone boulders, stepped ledges,
## hoodoos under a hard cap rock, and rounded granite tors. coast_rock.gdshader lights them flat
## per facet and draws the strata, a dusting of sand on top and a grain, in the rock's own height.
## Vertex color rgb × 2 scales the instance tint (0.5 keeps it); alpha is how strongly the
## strata show. Each facet carries its own normal, so its light is steady to the last pixel.
## Every mesh stands on its origin with its foot a little under the ground.

const BODY := Color(0.5,0.5,0.5,1.0)
const EDGE := Color(0.57,0.55,0.53,1.0) # worn top edges catch more light
const CAP := Color(0.37,0.3,0.28,0.2) # hard dark cap rock, barely layered
const CAP_EDGE := Color(0.43,0.36,0.33,0.2)
const SIDES := 8

# Flat triangles, each facing away from a point inside the shape it belongs to.
class Builder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func tri(a: Vector3,b: Vector3,c: Vector3,color: Color,inside: Vector3) -> void:
		var n := (b-a).cross(c-a)
		if n.length_squared() < 1e-10:
			return
		n = n.normalized()
		if n.dot((a+b+c)/3.0-inside) < 0.0:
			n = -n
		for p in [a,b,c]:
			verts.append(p)
			normals.append(n)
			colors.append(color)

	func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color,inside: Vector3) -> void:
		tri(a,b,c,color,inside)
		tri(a,c,d,color,inside)

	# The side between two rings of the same size, facing out from their middle.
	func band(lower: Array[Vector3],upper: Array[Vector3],color: Color) -> void:
		var middle := Vector3.ZERO
		for p in lower+upper:
			middle += p
		middle /= lower.size()*2.0
		for k in lower.size():
			var m := (k+1)%lower.size()
			var y := (lower[k].y+lower[m].y+upper[m].y+upper[k].y)*0.25
			quad(lower[k],lower[m],upper[m],upper[k],color,Vector3(middle.x,y,middle.z))

	# A lid over a ring, facing up.
	func fan(ring: Array[Vector3],apex: Vector3,color: Color) -> void:
		for k in ring.size():
			tri(ring[k],ring[(k+1)%ring.size()],apex,color,apex+Vector3.DOWN)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh

# --- Sandstone boulders: one big broken block, with a smaller one fallen beside it.

static func boulder(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31+variant*7
	var b := Builder.new()
	if variant == 0:
		_lump(b,rng,Vector3.ZERO,Vector3(1.75,2.3,1.4),0.1,_cuts(rng,4,0.6,0.8,0.5),BODY,true)
		_lump(b,rng,Vector3(-1.75,0,-1.0),Vector3(0.85,1.0,0.75),0.12,_cuts(rng,3,0.55,0.75,0.35),BODY,false)
	else:
		_lump(b,rng,Vector3.ZERO,Vector3(1.5,2.0,1.6),0.11,_cuts(rng,5,0.58,0.78,0.6),BODY,true)
		_lump(b,rng,Vector3(1.55,0,0.9),Vector3(0.95,1.15,0.85),0.12,_cuts(rng,3,0.55,0.75,0.4),BODY,false)
		_lump(b,rng,Vector3(-0.6,0,1.7),Vector3(0.6,0.6,0.55),0.12,_cuts(rng,2,0.55,0.7,0.3),BODY,false)
	return b.commit()

# --- A granite tor: rounded grey boulders heaped together, one resting on top.

static func tor() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 907
	var b := Builder.new()
	_lump(b,rng,Vector3.ZERO,Vector3(1.6,1.55,1.4),0.07,_cuts(rng,2,0.8,0.9,0.75),BODY,true)
	_lump(b,rng,Vector3(1.6,0,0.75),Vector3(1.0,1.15,0.95),0.08,_cuts(rng,2,0.75,0.9,0.65),BODY,true)
	_lump(b,rng,Vector3(-0.25,1.45,-0.15),Vector3(0.95,0.75,0.8),0.08,_cuts(rng,1,0.8,0.9,0.0),BODY,true)
	return b.commit()

# --- A stepped ledge: flat layers of uneven outline, each smaller and set back, with worn top
# edges, and a few fallen blocks at its foot. Per layer: radius, top height, offset.

const LEDGES := [
	[[3.3,0.8,Vector2(0.0,0.0)],[2.45,1.45,Vector2(0.55,0.15)],[1.45,1.95,Vector2(1.0,-0.1)]],
	[[3.5,0.65,Vector2(0.0,0.0)],[2.75,1.25,Vector2(-0.45,0.2)]],
]

static func ledge(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 211+variant*19
	var b := Builder.new()
	var bottom := -0.5
	var first: Array[Vector3] = []
	for layer: Array in LEDGES[variant]:
		var radius: float = layer[0]
		var top: float = layer[1]
		var at: Vector2 = layer[2]
		var outline := _outline(rng,10,radius,Vector2(1.0,0.66))
		var foot: Array[Vector3] = []
		var rim: Array[Vector3] = []
		var inset: Array[Vector3] = []
		for p in outline:
			foot.append(Vector3(at.x+p.x,bottom,at.y+p.y))
			rim.append(Vector3(at.x+p.x,top-0.2,at.y+p.y))
			var q := p*(1.0-0.26/p.length())
			inset.append(Vector3(at.x+q.x,top,at.y+q.y))
		b.band(foot,rim,BODY)
		b.band(rim,inset,EDGE)
		b.fan(inset,Vector3(at.x,top+0.03,at.y),BODY)
		if first.is_empty():
			first = foot
		bottom = top-0.08
	# Blocks fallen from the edges, lying at the foot of the lowest layer.
	for k in 3:
		var p: Vector3 = first[(k*3+variant)%first.size()]*1.06
		var s := rng.randf_range(0.4,0.65)
		_lump(b,rng,Vector3(p.x,0,p.z),Vector3(s*1.2,s,s),0.15,_cuts(rng,2,0.5,0.7,0.3),BODY,false)
	return b.commit()

# --- Hoodoos: a lathe of uneven rings, swelling at the harder layers and pinched under a wide
# dark cap rock; the column wanders a little as it rises. Profile: height, radius, from the
# foot up to the neck; then the cap's radius and thickness.

const HOODOOS := [
	[[Vector2(-0.6,2.0),Vector2(0.4,1.95),Vector2(1.2,1.6),Vector2(1.9,1.72),Vector2(2.8,1.35),
		Vector2(3.7,1.47),Vector2(4.6,1.05),Vector2(5.4,1.22),Vector2(6.3,0.95),Vector2(7.1,1.02),
		Vector2(7.8,0.7),Vector2(8.2,0.76)],Vector2(1.55,0.95)],
	[[Vector2(-0.6,2.5),Vector2(0.5,2.4),Vector2(1.3,2.05),Vector2(1.36,1.66),Vector2(2.4,1.55),
		Vector2(3.1,1.72),Vector2(4.0,1.25),Vector2(4.8,1.36),Vector2(5.5,0.85),Vector2(5.8,0.9)],
		Vector2(1.65,1.0)],
]

static func hoodoo(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 501+variant*11
	var profile: Array = HOODOOS[variant][0]
	var cap: Vector2 = HOODOOS[variant][1]
	var shape := PackedFloat32Array()
	for k in SIDES:
		shape.append(rng.randf_range(-0.13,0.13))
	var b := Builder.new()
	var drift := Vector2.ZERO
	var rings: Array = []
	for p: Vector2 in profile:
		drift += Vector2(rng.randf_range(-0.1,0.1),rng.randf_range(-0.1,0.1))
		rings.append(_ring(rng,drift,p.x,p.y,shape,0.06))
	for n in rings.size()-1:
		b.band(rings[n],rings[n+1],BODY)
	# The cap: an overhanging underside, thick sides and a worn rim around a low dome.
	var neck: Array[Vector3] = rings.back()
	var y: float = profile.back().x
	var under := _ring(rng,drift,y+0.12,cap.x*0.92,shape,0.05)
	var side := _ring(rng,drift,y+0.3,cap.x,shape,0.05)
	var rim := _ring(rng,drift,y+cap.y-0.18,cap.x*0.97,shape,0.04)
	var crown := _ring(rng,drift,y+cap.y,cap.x*0.76,shape,0.04)
	b.band(neck,under,CAP)
	b.band(under,side,CAP)
	b.band(side,rim,CAP)
	b.band(rim,crown,CAP_EDGE)
	b.fan(crown,Vector3(drift.x,y+cap.y+0.14,drift.y),CAP)
	return b.commit()

# --- Shared shapes.

# A ring of SIDES points: one shape for the whole column, plus a little of its own.
static func _ring(rng: RandomNumberGenerator,center: Vector2,y: float,radius: float,shape: PackedFloat32Array,own: float) -> Array[Vector3]:
	var ring: Array[Vector3] = []
	var twist := rng.randf_range(-0.06,0.06)
	for k in SIDES:
		var a := TAU*k/SIDES+twist
		var r := radius*(1.0+shape[k]+rng.randf_range(-own,own))
		ring.append(Vector3(center.x+cos(a)*r,y,center.y+sin(a)*r))
	return ring

# An uneven outline of n points, stretched, with two notches broken out of it.
static func _outline(rng: RandomNumberGenerator,n: int,radius: float,stretch: Vector2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var notch := rng.randi_range(0,n-1)
	for k in n:
		var a := TAU*(k+rng.randf_range(-0.25,0.25))/n
		var broken := k == notch or k == (notch+n/2+1)%n
		var r := radius*rng.randf_range(0.8,1.14)*(0.7 if broken else 1.0)
		points.append(Vector2(cos(a)*r*stretch.x,sin(a)*r*stretch.y))
	return points

# Fracture planes for a lump: a flat top (unless top is 0) and a few cuts around the sides.
static func _cuts(rng: RandomNumberGenerator,count: int,shallow: float,deep: float,top: float) -> Array[Vector4]:
	var cuts: Array[Vector4] = []
	if top > 0.0:
		cuts.append(Vector4(rng.randf_range(-0.15,0.15),1.0,rng.randf_range(-0.15,0.15),top))
	for k in count:
		var a := TAU*(k+rng.randf_range(-0.3,0.3))/count
		cuts.append(Vector4(cos(a),rng.randf_range(-0.1,0.55),sin(a),rng.randf_range(shallow,deep)))
	return cuts

# A faceted lump: an icosphere made uneven, broken along flat fracture planes and stretched,
# its foot cut flat a little under center (fine: subdivided once, else the bare icosahedron).
static func _lump(b: Builder,rng: RandomNumberGenerator,center: Vector3,size: Vector3,bumps: float,cuts: Array[Vector4],color: Color,fine: bool) -> void:
	var sphere := _icosphere(fine)
	var points: Array[Vector3] = sphere[0]
	for k in points.size():
		points[k] *= 1.0+rng.randf_range(-bumps,bumps)
	for cut in cuts:
		var n := Vector3(cut.x,cut.y,cut.z).normalized()
		for k in points.size():
			var over := points[k].dot(n)-cut.w
			if over > 0.0:
				points[k] -= n*over
	for k in points.size():
		var p := points[k]
		points[k] = center+Vector3(p.x*size.x,(maxf(p.y,-0.4)+0.4)*size.y-0.35,p.z*size.z)
	var inside := center+Vector3(0.0,0.4*size.y-0.35,0.0)
	var faces: PackedInt32Array = sphere[1]
	for f in range(0,faces.size(),3):
		b.tri(points[faces[f]],points[faces[f+1]],points[faces[f+2]],color,inside)

static func _icosphere(fine: bool) -> Array:
	var t := (1.0+sqrt(5.0))*0.5
	var points: Array[Vector3] = []
	for p in [Vector3(-1,t,0),Vector3(1,t,0),Vector3(-1,-t,0),Vector3(1,-t,0),Vector3(0,-1,t),Vector3(0,1,t),
			Vector3(0,-1,-t),Vector3(0,1,-t),Vector3(t,0,-1),Vector3(t,0,1),Vector3(-t,0,-1),Vector3(-t,0,1)]:
		points.append(p.normalized())
	var faces := PackedInt32Array([0,11,5,0,5,1,0,1,7,0,7,10,0,10,11,1,5,9,5,11,4,11,10,2,10,7,6,7,1,8,
		3,9,4,3,4,2,3,2,6,3,6,8,3,8,9,4,9,5,2,4,11,6,2,10,8,6,7,9,8,1])
	if not fine:
		return [points,faces]
	var middle := {}
	var split := PackedInt32Array()
	for f in range(0,faces.size(),3):
		var m: Array[int] = []
		for e in 3:
			var a := faces[f+e]
			var c := faces[f+(e+1)%3]
			var key := Vector2i(mini(a,c),maxi(a,c))
			if not middle.has(key):
				middle[key] = points.size()
				points.append(((points[a]+points[c])*0.5).normalized())
			m.append(middle[key])
		split.append_array(PackedInt32Array([faces[f],m[0],m[2],faces[f+1],m[1],m[0],faces[f+2],m[2],m[1],m[0],m[1],m[2]]))
	return [points,split]
