extends RefCounted
## Fluffy trees for the coast map: a trunk, and a crown made of leaf cards.
## Every card is four vertices on one point of the crown's blob, told apart by UV;
## coast_foliage.gdshader spreads them into a square facing the camera, so the crown keeps
## its round shape from every side and is lit like one soft blob. Per card, the vertex
## color holds r: its own lean, a: its cell in the leaf atlas; UV2.x scales the card.
## Surface 0 is the trunk (prop shader), 1 the crown.

const ATLAS := Vector2i(4,2) # broadleaf clumps on the top row, needle tufts below
const CELL_PX := 32

# --- The leaf atlas: r is the cut-out, g the light across the leaves (0 shadow, 0.5, 1 lit).

static func leaf_texture() -> ImageTexture:
	var image := Image.create(ATLAS.x*CELL_PX,ATLAS.y*CELL_PX,false,Image.FORMAT_RG8)
	image.fill(Color(0.0,0.5,0.0)) # mid light under the cut-out, so far mips do not darken
	var rng := RandomNumberGenerator.new()
	for k in ATLAS.x:
		rng.seed = 7+k*13
		_paint(image,Vector2i(k*CELL_PX,0),_clump(rng))
		rng.seed = 101+k*17
		_paint_tuft(image,Vector2i(k*CELL_PX,CELL_PX),rng)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

# A round clump: a few lobes around a middle one, and small leaf tips on the rim.
static func _clump(rng: RandomNumberGenerator) -> Array[Vector3]:
	var middle := Vector2(16.0,16.5)
	var lobes: Array[Vector3] = [Vector3(middle.x,middle.y,rng.randf_range(6.0,7.0))] # x, y, radius
	var count := rng.randi_range(5,6)
	var turn := rng.randf()*TAU
	for n in count:
		var a := turn+TAU*n/count+rng.randf_range(-0.3,0.3)
		var r := rng.randf_range(4.3,5.6)
		var d := minf(rng.randf_range(6.0,8.2),14.6-r)
		lobes.append(Vector3(middle.x+cos(a)*d,middle.y+sin(a)*d,r))
	for n in 3:
		var a := rng.randf()*TAU
		var r := rng.randf_range(2.2,2.8)
		var d := minf(rng.randf_range(11.0,12.6),14.8-r)
		lobes.append(Vector3(middle.x+cos(a)*d,middle.y+sin(a)*d,r))
	# Higher lobes in front: each throws a dark rim on the lobe under it.
	lobes.sort_custom(func(p: Vector3,q: Vector3) -> bool: return p.y > q.y)
	return lobes

static func _paint(image: Image,origin: Vector2i,lobes: Array[Vector3]) -> void:
	var toward_light := Vector2(-0.45,-0.89)
	for y in CELL_PX:
		for x in CELL_PX:
			var p := Vector2(x+0.5,y+0.5)
			var top := -1
			for k in lobes.size():
				if p.distance_to(Vector2(lobes[k].x,lobes[k].y)) <= lobes[k].z:
					top = k
			if top < 0:
				continue
			var lobe := lobes[top]
			var light := 0.5
			if ((p-Vector2(lobe.x,lobe.y))/lobe.z).dot(toward_light) > 0.32:
				light = 1.0
			for k in range(top+1,lobes.size()):
				var c := Vector2(lobes[k].x,lobes[k].y)
				if p.y > c.y and p.distance_to(c) <= lobes[k].z+1.7:
					light = 0.0
			image.set_pixel(origin.x+x,origin.y+y,Color(1.0,light,0.0))

# A tuft of fir needles: a triangle notched into layers, with a saw-toothed hem. Lit on its
# left slope; a dark line under each layer and on the right of each tooth.
static func _paint_tuft(image: Image,origin: Vector2i,rng: RandomNumberGenerator) -> void:
	var apex := Vector2(16.0+rng.randi_range(-1,1),3.0)
	var hem := 22.0
	var width := rng.randf_range(12.0,13.5)
	var phase := rng.randi_range(0,4)
	var layer := rng.randi_range(0,3)
	for y in CELL_PX:
		for x in CELL_PX:
			var dx := x+0.5-apex.x
			var light := -1.0
			if y >= int(apex.y) and y <= int(hem):
				var w := width*(y+1.0-apex.y)/(hem-apex.y)
				var notched := (y+layer)%4 == 3
				if absf(dx) <= w-(1.5 if notched else 0.0):
					light = 0.5
					if dx < -0.15*w-0.5:
						light = 1.0
					if (y+layer)%4 == 0 and dx > -0.3*w and dx < 0.75*w and posmod(x*7+y*3,5) != 0:
						light = 0.0
			elif y > int(hem) and y < int(hem)+5 and absf(dx) <= width:
				var tooth := posmod(x+phase,6)-2.5 # -2.5..2.5 across one tooth
				if absf(tooth) <= (int(hem)+5-y)*0.62:
					light = 0.0 if tooth > 0.6 else 0.5
			if light >= 0.0:
				image.set_pixel(origin.x+x,origin.y+y,Color(1.0,light,0.0))

# --- Meshes

class Crown:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var sizes := PackedVector2Array()
	var indices := PackedInt32Array()
	var reach := 0.0

	func card(at: Vector3,normal: Vector3,cell: int,size: float,rng: RandomNumberGenerator) -> void:
		var first := vertices.size()
		var color := Color(rng.randf(),0.0,0.0,cell/7.0)
		for uv: Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
			vertices.append(at)
			normals.append(normal)
			colors.append(color)
			uvs.append(uv)
			sizes.append(Vector2(size,0.0))
		for i: int in [0,1,2,0,2,3]:
			indices.append(first+i)
		reach = maxf(reach,size)

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = vertices
		a[Mesh.ARRAY_NORMAL] = normals
		a[Mesh.ARRAY_COLOR] = colors
		a[Mesh.ARRAY_TEX_UV] = uvs
		a[Mesh.ARRAY_TEX_UV2] = sizes
		a[Mesh.ARRAY_INDEX] = indices
		return a

# card_size: meters across a card of size 1, as the crown's material draws it. Without a
# trunk, the crown is surface 0.
static func _mesh(trunk: SurfaceTool,crown: Crown,card_size: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if trunk:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,trunk.commit_to_arrays())
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,crown.arrays())
	# Cards reach past their points: half a card, tilted, and grown a little far away.
	var box := mesh.get_aabb()
	mesh.custom_aabb = box.grow(crown.reach*card_size*0.95)
	return mesh

# A six-sided trunk with a flared foot that sinks below the ground line.
static func _trunk(foot: float,top: float,height: float,bark: Color) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector2(-0.4,foot*1.5),Vector2(0.7,foot),Vector2(height,top)] # y, radius
	for r in rings.size()-1:
		for k in 6:
			var a := TAU*k/6.0
			var b := TAU*(k+1)/6.0
			var lo: Vector2 = rings[r]
			var hi: Vector2 = rings[r+1]
			var corners := [Vector3(cos(a)*lo.y,lo.x,sin(a)*lo.y),Vector3(cos(b)*lo.y,lo.x,sin(b)*lo.y),
				Vector3(cos(b)*hi.y,hi.x,sin(b)*hi.y),Vector3(cos(a)*hi.y,hi.x,sin(a)*hi.y)]
			for i: int in [0,1,2,0,2,3]:
				st.set_color(bark.darkened(0.12) if k%2 == 0 else bark)
				st.add_vertex(corners[i])
	return st

# A round crown: a broad blob with lumps around it and one on top, like a cumulus cloud.
static func broadleaf(card_size: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var trunk := _trunk(0.34,0.2,4.6,Color(0.4,0.29,0.18,0.0))
	var center := Vector3(0.0,5.4,0.0)
	var blobs: Array = [[center,Vector3(2.3,1.85,2.3)]] # middle, radii
	for n in 4:
		var a := 0.4+TAU*n/4.0+rng.randf_range(-0.4,0.4)
		blobs.append([center+Vector3(cos(a)*1.8,rng.randf_range(-0.7,0.4),sin(a)*1.8),Vector3.ONE*rng.randf_range(1.25,1.5)])
	blobs.append([center+Vector3(0.3,1.35,-0.2),Vector3.ONE*1.45])
	var crown := Crown.new()
	_blob_cards(crown,blobs,center,3.2,0,rng)
	return _mesh(trunk,crown,card_size)

# A bush: one low blob of leaf cards and a smaller one leaning on it, no trunk.
static func shrub(card_size: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var center := Vector3(0.0,0.6,0.0)
	var blobs: Array = [[center,Vector3(0.9,0.55,0.9)],[center+Vector3(0.55,0.1,0.3),Vector3.ONE*0.45]]
	var crown := Crown.new()
	_blob_cards(crown,blobs,center,0.7,0,rng)
	return _mesh(null,crown,card_size)

# Cards spread evenly over each blob, leaving out those buried inside another blob.
# Normals lean halfway to the crown's middle, so the whole crown shades as one round shape.
static func _blob_cards(crown: Crown,blobs: Array,center: Vector3,area_per_card: float,row: int,rng: RandomNumberGenerator) -> void:
	for b in blobs.size():
		var middle: Vector3 = blobs[b][0]
		var radii: Vector3 = blobs[b][1]
		var mean := (radii.x+radii.y+radii.z)/3.0
		var count := maxi(5,roundi(4.0*PI*mean*mean/area_per_card))
		var phase := rng.randf()*TAU
		for k in count:
			var y := 1.0-2.0*(k+0.5)/count
			var ring := sqrt(1.0-y*y)
			var a := phase+k*2.39996323
			var unit := Vector3(cos(a)*ring,y,sin(a)*ring)
			var p := middle+unit*radii
			var buried := false
			for o in blobs.size():
				if o != b and ((p-blobs[o][0])/blobs[o][1]).length() < 0.82:
					buried = true
			if buried:
				continue
			var normal := ((unit/radii).normalized()+(p-center).normalized()).normalized()
			p += normal*rng.randf_range(-0.15,0.2)
			crown.card(p,normal,row*ATLAS.x+rng.randi_range(0,ATLAS.x-1),rng.randf_range(0.9,1.1),rng)

# A fir: four tiers of needle tufts, each a ring around its hanging rim and one up its slope.
static func conifer(card_size: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var trunk := _trunk(0.3,0.16,3.2,Color(0.36,0.25,0.16,0.0))
	var crown := Crown.new()
	var tiers := [Vector3(1.6,2.7,3.6),Vector3(3.4,2.15,3.3),Vector3(5.1,1.6,3.0),Vector3(6.7,1.05,2.7)] # base, radius, height
	for t in tiers.size():
		var tier: Vector3 = tiers[t]
		var size := lerpf(1.0,0.72,t/3.0)
		for along: float in [0.06,0.5]:
			var radius := tier.y*(1.0-along)
			var count := maxi(2,roundi(TAU*radius/1.7))
			var phase := rng.randf()*TAU
			for k in count:
				var a := phase+TAU*(k+rng.randf_range(-0.2,0.2))/count
				var out := Vector3(cos(a),0.0,sin(a))
				var p := out*radius+Vector3.UP*(tier.x+tier.z*along-(0.2 if along < 0.1 else 0.0))
				var normal := (out*tier.z+Vector3.UP*tier.y*1.4).normalized()
				crown.card(p,normal,ATLAS.x+rng.randi_range(0,ATLAS.x-1),size*rng.randf_range(0.92,1.08),rng)
	crown.card(Vector3(0,9.3,0),Vector3.UP,ATLAS.x+rng.randi_range(0,ATLAS.x-1),0.6,rng)
	return _mesh(trunk,crown,card_size)
