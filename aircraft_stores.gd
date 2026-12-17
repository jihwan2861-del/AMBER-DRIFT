extends RefCounted
## Guns and stores hung under the wings: turned and folded metal built in code.
## Every part is centered on its mount with the nose toward -z. DROP is how far that
## center hangs below the wing skin, so aircraft_art.gd's mounts sit DROP under it.
## Vertex colors are linear, for the lit hangar paint and the flight airframe shader alike.

const DROP := {"gun":0.22,"gun_heavy":0.24,"missile":0.28,"rockets":0.36,"ammo":0.22}
const EMBED := 0.015 # pylon length buried in the wing
const SIDES := 24

const STEEL := Color("#b4bec8")
const GUNMETAL := Color("#7d8998")
const DARK := Color("#4d5764")
const BORE := Color("#090b0f")
const AMBER := Color("#f2a03c")
const SHELL := Color("#eef2f0")
const SEEKER := Color("#3fa9ad")

static var _cache := {}

static func mesh(part: String) -> ArrayMesh:
	if not _cache.has(part):
		var b := Builder.new()
		match part:
			"gun": _gun(b,1.0,false)
			"gun_heavy": _gun(b,1.28,true)
			"missile": _missile(b)
			"rockets": _rockets(b)
			"ammo": _ammo(b)
			_: push_error("unknown store %s" % part)
		_cache[part] = b.commit()
	return _cache[part]

class Builder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	# Winding follows the normals, so shapes can list their corners in any order.
	func tri(p: Array, n: Array, color: Color) -> void:
		var cross: Vector3 = (p[1]-p[0]).cross(p[2]-p[0])
		if cross.length_squared() < 1e-14: return
		var order := [0,2,1] if cross.dot(n[0]+n[1]+n[2]) > 0.0 else [0,1,2]
		for i: int in order:
			verts.append(p[i])
			normals.append(n[i])
			colors.append(color.srgb_to_linear())

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
		tri([a,b,c],[normal,normal,normal],color)
		tri([a,c,d],[normal,normal,normal],color)

	# Solid between two four-cornered faces: pylons, fins and stripes.
	func prism(near: Array, far: Array, color: Color) -> void:
		var middle := Vector3.ZERO
		for p: Vector3 in near+far: middle += p*0.125
		var faces := [near,far]
		for i in 4:
			var j := (i+1)%4
			faces.append([near[i],near[j],far[j],far[i]])
		for face: Array in faces:
			var normal: Vector3 = (face[2]-face[0]).cross(face[3]-face[1]).normalized()
			if normal.dot(face[0]+face[2]-middle*2.0) < 0.0: normal = -normal
			quad(face[0],face[1],face[2],face[3],normal,color)

	# Body turned around an axis along z. profile: [z, radius, color up to the next ring].
	# Shallow steps shade smoothly; steep ones keep a machined edge. A profile running
	# back toward -z cuts a bore.
	func turn(at: Vector2, profile: Array, sides := SIDES) -> void:
		var slopes: Array[Vector2] = []
		for s in profile.size()-1:
			slopes.append(Vector2(profile[s+1][0]-profile[s][0],profile[s][1]-profile[s+1][1]).normalized())
		for s in slopes.size():
			var first := slopes[s]
			var last := slopes[s]
			if s > 0 and slopes[s-1].dot(first) > 0.8: first = (slopes[s-1]+first).normalized()
			if s < slopes.size()-1 and slopes[s+1].dot(last) > 0.8: last = (slopes[s+1]+last).normalized()
			var color: Color = profile[s][2]
			for i in sides:
				var p := []
				var n := []
				for corner: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
					var angle := TAU*(i+corner.x)/sides
					var out := Vector2(cos(angle),sin(angle))
					var ring: Array = profile[s+corner.y]
					var slope := last if corner.y else first
					p.append(Vector3(at.x+out.x*ring[1],at.y+out.y*ring[1],ring[0]))
					n.append(Vector3(out.x*slope.x,out.y*slope.x,slope.y))
				tri([p[0],p[1],p[2]],[n[0],n[1],n[2]],color)
				tri([p[0],p[2],p[3]],[n[0],n[2],n[3]],color)

	# Thin swept fin standing out from the axis at an angle.
	func fin(angle: float, inner: float, outer: float, root: Vector2, tip: Vector2, color: Color) -> void:
		var out := Vector3(cos(angle),sin(angle),0)
		var side := Vector3(-out.y,out.x,0)
		var near := []
		var far := []
		for corner: Vector2 in [Vector2(0,-1),Vector2(1,-1),Vector2(1,1),Vector2(0,1)]:
			near.append(out*inner+side*corner.y*0.011+Vector3(0,0,lerpf(root.x,root.y,corner.x)))
			far.append(out*outer+side*corner.y*0.005+Vector3(0,0,lerpf(tip.x,tip.y,corner.x)))
		prism(near,far,color)

	# Tapered strut from the store up into the wing, sharp at both edges.
	func pylon(top: float, front: float, back: float, half: float) -> void:
		for part in 2:
			var low := [] # nose wedge, then tail wedge
			var high := []
			var mid := lerpf(front,back,0.35)
			var tip := front if part == 0 else back
			for corner: Vector2 in [Vector2(mid,-half),Vector2(mid,half),Vector2(tip,0.004),Vector2(tip,-0.004)]:
				low.append(Vector3(corner.y,0.0,corner.x))
				high.append(Vector3(corner.y,top,corner.x+0.10))
			prism(low,high,DARK)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var built := ArrayMesh.new()
		built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return built

static func _barrel(b: Builder, at: Vector2, muzzle: float, back: float, r: float) -> void:
	b.turn(at,[[muzzle+0.12,0.0,BORE],[muzzle+0.12,r*0.58,BORE],[muzzle,r*0.58,STEEL],[muzzle,r*1.25,STEEL],
		[muzzle+0.09,r*1.25,DARK],[muzzle+0.09,r,GUNMETAL],[back,r,GUNMETAL]],12)

# Gun pod: a faired housing with cooling rings. The heavy one carries a side-by-side pair.
static func _gun(b: Builder, scale: float, heavy: bool) -> void:
	var r := 0.12*scale
	b.pylon(DROP["gun_heavy" if heavy else "gun"]+EMBED,0.08,0.68,0.035)
	var band := AMBER if heavy else STEEL
	b.turn(Vector2.ZERO,[[-0.26,0.0,DARK],[-0.26,r*0.62,DARK],[-0.2,r*0.8,GUNMETAL],[-0.08,r*0.96,GUNMETAL],[0.02,r,band],
		[0.09,r,DARK],[0.1,r*0.93,DARK],[0.12,r*0.93,GUNMETAL],[0.13,r,GUNMETAL],[0.56,r,DARK],[0.57,r*0.93,DARK],
		[0.59,r*0.93,GUNMETAL],[0.6,r,GUNMETAL],[0.72,r*0.94,GUNMETAL],[0.86,r*0.74,DARK],[0.96,r*0.45,DARK],[0.96,0.0,DARK]])
	if heavy:
		for side: float in [-1.0,1.0]: _barrel(b,Vector2(side*0.05,0),-0.66,-0.2,0.034)
		b.turn(Vector2.ZERO,[[-0.42,0.0,STEEL],[-0.42,0.092,STEEL],[-0.38,0.092,STEEL],[-0.38,0.0,STEEL]])
	else:
		_barrel(b,Vector2.ZERO,-0.62,-0.2,0.036)
		b.turn(Vector2.ZERO,[[-0.36,0.0,STEEL],[-0.36,0.05,STEEL],[-0.33,0.05,STEEL],[-0.33,0.0,STEEL]])
	# Ammunition feed fairing under the housing.
	b.prism([Vector3(-0.04,-r*0.7,0.16),Vector3(0.04,-r*0.7,0.16),Vector3(0.04,-r*0.7,0.54),Vector3(-0.04,-r*0.7,0.54)],
		[Vector3(-0.025,-r*1.22,0.23),Vector3(0.025,-r*1.22,0.23),Vector3(0.025,-r*1.22,0.46),Vector3(-0.025,-r*1.22,0.46)],DARK)

static func _missile(b: Builder) -> void:
	var r := 0.095
	b.pylon(DROP.missile+EMBED,-0.12,0.46,0.028)
	# Launch rail between the pylon and the body.
	b.prism([Vector3(-0.028,r*0.8,-0.3),Vector3(0.028,r*0.8,-0.3),Vector3(0.028,r*0.8,0.56),Vector3(-0.028,r*0.8,0.56)],
		[Vector3(-0.028,r+0.05,-0.24),Vector3(0.028,r+0.05,-0.24),Vector3(0.028,r+0.05,0.5),Vector3(-0.028,r+0.05,0.5)],DARK)
	b.turn(Vector2.ZERO,[[-0.8,0.0,SEEKER],[-0.79,r*0.3,SEEKER],[-0.75,r*0.58,SEEKER],[-0.69,r*0.8,STEEL],[-0.66,r*0.87,SHELL],
		[-0.58,r*0.97,SHELL],[-0.5,r,SHELL],[-0.42,r,AMBER],[-0.36,r,SHELL],[0.1,r,DARK],[0.115,r,SHELL],[0.42,r,GUNMETAL],
		[0.46,r,SHELL],[0.74,r,GUNMETAL],[0.82,r*0.86,DARK],[0.82,r*0.62,BORE],[0.72,r*0.4,BORE],[0.72,0.0,BORE]])
	for i in 4:
		var angle := PI*0.25+i*PI*0.5
		b.fin(angle,r*0.9,0.25,Vector2(0.44,0.78),Vector2(0.64,0.8),STEEL)
		b.fin(angle,r*0.9,0.185,Vector2(-0.36,-0.2),Vector2(-0.26,-0.19),STEEL)

static func _rockets(b: Builder) -> void:
	var r := 0.22
	b.pylon(DROP.rockets+EMBED,-0.22,0.42,0.04)
	b.turn(Vector2.ZERO,[[-0.54,0.0,DARK],[-0.54,r*0.9,STEEL],[-0.58,r*0.92,STEEL],[-0.58,r,STEEL],[-0.5,r*1.03,GUNMETAL],
		[-0.4,r*1.03,AMBER],[-0.33,r*1.03,GUNMETAL],[0.28,r*1.03,DARK],[0.3,r*1.03,GUNMETAL],[0.5,r*1.03,GUNMETAL],
		[0.66,r*0.86,DARK],[0.76,r*0.62,DARK],[0.76,r*0.5,BORE],[0.68,r*0.45,BORE],[0.68,0.0,BORE]],32)
	for i in 7:
		var angle := TAU*i/6.0
		var at := Vector2.ZERO if i == 6 else Vector2(cos(angle),sin(angle))*r*0.6
		b.turn(at,[[-0.52,0.045,BORE],[-0.565,0.045,STEEL],[-0.565,0.057,STEEL],[-0.53,0.057,STEEL]],14)
		b.turn(at,[[-0.6,0.0,AMBER],[-0.585,0.016,AMBER],[-0.55,0.03,SHELL],[-0.53,0.034,SHELL]],12)

# Spare ammunition pod: a chamfered case with hazard stripes along the flanks.
static func _ammo(b: Builder) -> void:
	b.pylon(DROP.ammo+EMBED,-0.16,0.34,0.035)
	var w := 0.15
	var h := 0.115
	var c := 0.04
	var outline := [Vector2(-w+c,-h),Vector2(w-c,-h),Vector2(w,-h+c),Vector2(w,h-c),Vector2(w-c,h),Vector2(-w+c,h),Vector2(-w,h-c),Vector2(-w,-h+c)]
	var rings := [[-0.56,0.45,DARK],[-0.42,0.92,STEEL],[-0.38,1.0,GUNMETAL],[0.36,1.0,STEEL],[0.4,0.94,DARK],[0.52,0.6,DARK]]
	for s in rings.size()-1:
		for i in outline.size():
			var j := (i+1)%outline.size()
			var p := []
			for corner: Array in [[i,s],[j,s],[j,s+1],[i,s+1]]:
				var flat: Vector2 = outline[corner[0]]*rings[corner[1]][1]
				p.append(Vector3(flat.x,flat.y,rings[corner[1]][0]))
			var normal: Vector3 = (p[2]-p[0]).cross(p[3]-p[1]).normalized()
			if normal.dot(Vector3(outline[i].x+outline[j].x,outline[i].y+outline[j].y,0)) < 0.0: normal = -normal
			b.quad(p[0],p[1],p[2],p[3],normal,rings[s][2])
	for cap: int in [0,rings.size()-1]:
		for i in range(1,outline.size()-1):
			var p := []
			for k: int in [0,i,i+1]: p.append(Vector3(outline[k].x*rings[cap][1],outline[k].y*rings[cap][1],rings[cap][0]))
			var n := Vector3(0,0,-1 if cap == 0 else 1)
			b.tri(p,[n,n,n],DARK)
	for side: float in [-1.0,1.0]:
		for i in 5:
			var z := -0.27+i*0.12
			var near := []
			var far := []
			for corner: Vector2 in [Vector2(z,-1),Vector2(z+0.06,-1),Vector2(z+0.12,1),Vector2(z+0.06,1)]:
				near.append(Vector3(side*w,corner.y*(h-c),corner.x))
				far.append(Vector3(side*(w+0.004),corner.y*(h-c),corner.x))
			b.prism(near,far,AMBER)
