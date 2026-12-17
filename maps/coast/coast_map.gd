extends Node3D
## The coast map: a fixed 8 km coast baked by tools/bake_coast.gd (heights, sunlight, land cover).
## Offers the flight scene the same calls as the archipelago: height_at, refresh, exploration.

const L = preload("res://maps/coast/coast_layout.gd")
const TREES = preload("res://maps/coast/coast_trees.gd")
const ROCKS = preload("res://maps/coast/coast_rocks.gd")
const NAME := "앰버 해안"
const CHUNK := 512.0
const CHUNKS := 16
const LOD_CELLS := [64,32,16,8] # triangles per chunk side, finest first
const LOD_REACH := [560.0,1300.0,2800.0] # farther than the last one uses the coarsest
const VIEW_DISTANCE := 9000.0
const CEILING := 540.0
const TREE_RANGE := 1250.0
const STREET := 46.0
const BROADLEAF_GREENS := [Color(0.27,0.5,0.2),Color(0.44,0.61,0.25)]
const CONIFER_GREENS := [Color(0.19,0.42,0.23),Color(0.29,0.53,0.29)]
const SCRUB_GREENS := [Color(0.4,0.44,0.23),Color(0.58,0.53,0.3)]
# Kinds of shadow caster in the caster map, as the terrain shader reads them.
const CAST_LUMP := 64
const CAST_LEDGE := 96
const CAST_BROADLEAF := 128
const CAST_HOODOO := 192 # the stocky one is 224
const CAST_FIR := 255

var exploration := false # free flight sets this; the coast is the same either way
var structure: Node3D
var heights := PackedFloat32Array()
var shade_image: Image
var cover_image: Image
var terrain := ShaderMaterial.new()
var props := ShaderMaterial.new()
var conifers := ShaderMaterial.new()
var broadleaves := ShaderMaterial.new()
var roofs := ShaderMaterial.new()
var concrete := ShaderMaterial.new()
var rocks := ShaderMaterial.new() # sandstone, in the rock shader like granite
var granite := ShaderMaterial.new()
var broadleaf_leaves := ShaderMaterial.new() # crowns of leaf cards; the trunks use broadleaves
var conifer_leaves := ShaderMaterial.new()
var scrub_leaves := ShaderMaterial.new()
var broadleaf_tree: ArrayMesh
var conifer_tree: ArrayMesh
var shrub: ArrayMesh
var tree_bytes := PackedByteArray() # per height sample: kind, x, z, scale of its tree or rock (for shadows)
var lods: Array[ArrayMesh] = []
var chunks: Array[MeshInstance3D] = []
var chunk_lod := PackedInt32Array()
var last_refresh := Vector2(INF,INF)
var ocean: MeshInstance3D
var daylight: ShaderMaterial
var airframe_paint := ShaderMaterial.new()
var sun: DirectionalLight3D
var twilight := 0.14
var spire := Vector3.ZERO # foot of the signal spire in the middle of town

func _ready() -> void:
	var height_image: Image = load("res://maps/coast/height.res").duplicate()
	var height_texture := ImageTexture.create_from_image(height_image)
	height_image.convert(Image.FORMAT_RF)
	heights = height_image.get_data().to_float32_array()
	shade_image = load("res://maps/coast/shade.res")
	cover_image = load("res://maps/coast/cover.res")
	var shade_texture := ImageTexture.create_from_image(shade_image)
	terrain.shader = preload("res://maps/coast/coast_terrain.gdshader")
	terrain.set_shader_parameter("heights",height_texture)
	terrain.set_shader_parameter("shade_map",shade_texture)
	terrain.set_shader_parameter("cover_map",ImageTexture.create_from_image(cover_image))
	terrain.set_shader_parameter("town",Vector4(L.TOWN.x,L.TOWN.y,L.TOWN_RADIUS,0.5))
	terrain.set_shader_parameter("airbase",Vector4(L.AIRBASE.x,L.AIRBASE.y,L.AIRBASE_ANGLE,-40.0))
	terrain.set_shader_parameter("airfield",Vector4(L.AIRBASE_PAD.x,L.AIRBASE_PAD.y,L.RUNWAY.x,L.RUNWAY.y))
	for material: ShaderMaterial in _prop_materials():
		material.shader = preload("res://maps/coast/coast_prop.gdshader")
		material.set_shader_parameter("shade_map",shade_texture)
	_tints(conifers,CONIFER_GREENS)
	_tints(broadleaves,BROADLEAF_GREENS)
	_tints(roofs,[Color(0.90,0.92,0.93),Color(0.62,0.70,0.77),Color(0.23,0.32,0.43),Color(0.90,0.52,0.24)])
	_tints(concrete,[Color(0.58,0.59,0.61),Color(0.44,0.46,0.5)])
	_trees(shade_texture)
	_rocks(shade_texture)
	_sky()
	_terrain()
	_ocean()
	_forests()
	_town()
	_tree_shadows()
	_landmarks()
	_airbase()
	_apply_sun()
	# A bigger, taller world than the archipelago: see farther and climb higher.
	var camera := get_parent().get_node_or_null("Camera") as Camera3D
	if camera:
		camera.far = VIEW_DISTANCE
		camera.near = 0.1
	var aircraft := get_parent().get_node_or_null("Aircraft")
	if aircraft and "ceiling" in aircraft:
		aircraft.ceiling = CEILING

func _sky() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	daylight = preload("res://flight_clouds.tres").duplicate()
	sky.sky_material = daylight
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#91adc5")
	env.ambient_light_energy = 0.79
	env.fog_enabled = true
	env.fog_light_color = Color("#8bacc4")
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 85.0
	env.fog_depth_end = 3350.0
	env.fog_depth_curve = 0.78
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	sun = DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(0.95,-0.46,1.01).normalized(),Vector3.UP)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 480.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.32
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.045
	add_child(sun)
	airframe_paint.shader = preload("res://airframe_light.gdshader")

# Shared sunlight values for every coast shader.
func _apply_sun() -> void:
	var materials := _prop_materials()+[broadleaf_leaves,conifer_leaves,scrub_leaves,rocks,granite,terrain,ocean.material_override,airframe_paint]
	preload("res://flight_lighting.gd").apply(daylight,sun,materials,twilight)
	sun.light_energy *= 1.30

func _prop_materials() -> Array:
	return [props,conifers,broadleaves,roofs,concrete]

func set_ring_light(light: Vector4,plane: Vector4) -> void:
	for material: ShaderMaterial in [terrain,airframe_paint,roofs,props]:
		material.set_shader_parameter("ring_light",light)
		material.set_shader_parameter("ring_plane",plane)

# Two tints blend per instance; four are picked one each.
func _tints(material: ShaderMaterial,colors: Array) -> void:
	material.set_shader_parameter("tinted",true)
	material.set_shader_parameter("pick_one",colors.size() > 2)
	for k in colors.size():
		material.set_shader_parameter("tint_"+"abcd"[k],colors[k])

# Trees: trunks in the prop shader (tinted like their crowns, which they fade into far away),
# crowns of leaf cards in the foliage shader. Sandstone scrub is a crown alone.
func _trees(shade_texture: Texture2D) -> void:
	var leaves := TREES.leaf_texture()
	var canopy := Color(0.24,0.46,0.22)
	# greens, card size, lean, painted light, far color, crown foot and top
	var crowns := [[broadleaf_leaves,BROADLEAF_GREENS,2.0,1.2,0.08,canopy,Vector2(3.4,7.4)],
		[conifer_leaves,CONIFER_GREENS,1.9,0.3,0.12,canopy,Vector2(1.2,9.0)],
		[scrub_leaves,SCRUB_GREENS,1.1,1.2,0.08,Color(0.62,0.52,0.32),Vector2(0.0,1.3)]]
	for crown: Array in crowns:
		var material: ShaderMaterial = crown[0]
		material.shader = preload("res://maps/coast/coast_foliage.gdshader")
		material.set_shader_parameter("shade_map",shade_texture)
		material.set_shader_parameter("leaf_mask",leaves)
		material.set_shader_parameter("tint_a",crown[1][0])
		material.set_shader_parameter("tint_b",crown[1][1])
		material.set_shader_parameter("card_size",crown[2])
		material.set_shader_parameter("lean_spread",crown[3])
		material.set_shader_parameter("leaf_detail",crown[4])
		material.set_shader_parameter("settle_color",crown[5])
		material.set_shader_parameter("crown_span",crown[6])
	broadleaf_tree = TREES.broadleaf(2.0)
	conifer_tree = TREES.conifer(1.9)
	for pair: Array in [[broadleaf_tree,broadleaves,broadleaf_leaves],[conifer_tree,conifers,conifer_leaves]]:
		pair[0].surface_set_material(0,pair[1])
		pair[0].surface_set_material(1,pair[2])
	shrub = TREES.shrub(1.1)
	shrub.surface_set_material(0,scrub_leaves)

# Sandstone and granite share the rock shader: strata and sand on top for one, lichen for the
# other; each settles far off toward the ground it lies on.
func _rocks(shade_texture: Texture2D) -> void:
	# tints, far color, strata, lichen
	var kinds := [[rocks,[Color(0.72,0.4,0.24),Color(0.86,0.6,0.38)],Color(0.74,0.55,0.36),1.0,0.0],
		[granite,[Color(0.44,0.44,0.45),Color(0.58,0.57,0.54)],Color(0.55,0.55,0.52),0.0,1.0]]
	for kind: Array in kinds:
		var material: ShaderMaterial = kind[0]
		material.shader = preload("res://maps/coast/coast_rock.gdshader")
		material.set_shader_parameter("shade_map",shade_texture)
		material.set_shader_parameter("tint_a",kind[1][0])
		material.set_shader_parameter("tint_b",kind[1][1])
		material.set_shader_parameter("settle_color",kind[2])
		material.set_shader_parameter("strata",kind[3])
		material.set_shader_parameter("lichen",kind[4])

func set_twilight(amount: float) -> void:
	if is_equal_approx(amount,twilight): return
	twilight = amount
	_apply_sun()

# A mission can add solid geometry with open spaces above and below it.
# Leave height_at unchanged so aircraft can fly through those spaces.
func hits_structure(at: Vector3) -> bool:
	return structure != null and structure.collides(at-structure.position)

func sensor_blocked(from: Vector3, to: Vector3) -> bool:
	return structure != null and structure.occludes(from-structure.position,to-structure.position)

# Ground height under a point, on the same triangles the finest terrain detail draws.
# Below sea level it returns the sea floor; callers clamp to the water line.
func height_at(x: float,z: float) -> float:
	var gx := (x+L.HALF)/L.CELL
	var gz := (z+L.HALF)/L.CELL
	if gx < 0.0 or gz < 0.0 or gx >= L.N-1 or gz >= L.N-1:
		return L.SEA_FLOOR
	var i := int(gx)
	var j := int(gz)
	var fx := gx-i
	var fz := gz-j
	var k := j*L.N+i
	var h00 := heights[k]
	var h10 := heights[k+1]
	var h01 := heights[k+L.N]
	var h11 := heights[k+L.N+1]
	if (i+j)%2 == 0: # diagonal from (0,0) to (1,1)
		if fx >= fz:
			return h00+(h10-h00)*fx+(h11-h10)*fz
		return h00+(h11-h01)*fx+(h01-h00)*fz
	if fx+fz <= 1.0: # diagonal from (1,0) to (0,1)
		return h00+(h10-h00)*fx+(h01-h00)*fz
	return h11+(h01-h11)*(1.0-fx)+(h10-h11)*(1.0-fz)

## Boost ring chains for this map (see boost_rings.gd).
func boost_chains() -> Array:
	return L.BOOST_CHAINS

func refresh(at: Vector3) -> void:
	var here := Vector2(at.x,at.z)
	if here.distance_squared_to(last_refresh) < 48.0*48.0:
		return
	last_refresh = here
	for k in chunks.size():
		var origin := Vector2(-L.HALF+(k%CHUNKS)*CHUNK,-L.HALF+(k/CHUNKS)*CHUNK)
		var gap := here.distance_to(here.clamp(origin,origin+Vector2.ONE*CHUNK))
		var lod := LOD_REACH.size()
		for level in LOD_REACH.size():
			if gap < LOD_REACH[level]:
				lod = level
				break
		if lod != chunk_lod[k]:
			chunk_lod[k] = lod
			chunks[k].mesh = lods[lod]
	ocean.position = Vector3(snappedf(at.x,CHUNK),0.0,snappedf(at.z,CHUNK))

func _terrain() -> void:
	for cells in LOD_CELLS:
		lods.append(_grid(cells))
	for cz in CHUNKS:
		for cx in CHUNKS:
			var chunk := MeshInstance3D.new()
			# Ridge shadows are already in shade.res.
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk.position = Vector3(-L.HALF+cx*CHUNK,0.0,-L.HALF+cz*CHUNK)
			chunk.material_override = terrain
			var span := _chunk_span(cx,cz)
			chunk.custom_aabb = AABB(Vector3(0.0,span.x-160.0,0.0),Vector3(CHUNK,span.y-span.x+160.0,CHUNK))
			chunk.mesh = lods[lods.size()-1]
			add_child(chunk)
			chunks.append(chunk)
			chunk_lod.append(lods.size()-1)

func _chunk_span(cx: int,cz: int) -> Vector2:
	var low := INF
	var high := -INF
	for j in range(cz*64,cz*64+65,2):
		for i in range(cx*64,cx*64+65,2):
			var h := maxf(heights[j*L.N+i],0.0)
			low = minf(low,h)
			high = maxf(high,h)
	return Vector2(low,high+12.0)

# A flat chunk grid with alternating diagonals; the shader lifts it. UV.y carries the triangle
# size; skirt vertices along the border (UV.x = 1) hang down to hide cracks between detail levels.
func _grid(cells: int) -> ArrayMesh:
	var size := CHUNK/cells
	var row := cells+1
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for z in row:
		for x in row:
			points.append(Vector3(x*size,0.0,z*size))
			uv.append(Vector2(0.0,size))
	for z in cells:
		for x in cells:
			var a := z*row+x
			if (x+z)%2 == 0:
				index.append_array([a,a+1,a+row+1,a,a+row+1,a+row])
			else:
				index.append_array([a,a+1,a+row,a+1,a+row+1,a+row])
	for k in cells:
		for edge in [[k,k+1],[cells*row+k,cells*row+k+1],[k*row,(k+1)*row],[k*row+cells,(k+1)*row+cells]]:
			var top_a: int = edge[0]
			var top_b: int = edge[1]
			var low_a := points.size()
			points.append(points[top_a])
			points.append(points[top_b])
			uv.append(Vector2(1.0,size))
			uv.append(Vector2(1.0,size))
			index.append_array([top_a,top_b,low_a+1,top_a,low_a+1,low_a])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _ocean() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE*VIEW_DISTANCE*2.6
	ocean = MeshInstance3D.new()
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean.mesh = plane
	var water := ShaderMaterial.new()
	water.shader = preload("res://maps/coast/coast_ocean.gdshader")
	ocean.material_override = water
	add_child(ocean)

# Trees from the baked forest cover: one chance per height sample, thinning out fast where the
# cover is sparse, grouped per chunk so distant chunks drop their trees. The sandstone plateau
# grows rocks, hoodoos and dry scrub instead, keeping only a lone tree here and there; bare
# high ground gets grey boulders.
func _forests() -> void:
	for material: ShaderMaterial in [conifers,broadleaves]:
		material.set_shader_parameter("foliage",true) # far trees settle into one canopy
	var cover := cover_image.get_data()
	var groups := {}
	tree_bytes.resize(L.N*L.N*4)
	var stones := {}
	# Two shapes each of boulder, ledge and hoodoo, then scrub and the granite tor.
	var rock_meshes := [ROCKS.boulder(0),ROCKS.boulder(1),ROCKS.ledge(0),ROCKS.ledge(1),
		ROCKS.hoodoo(0),ROCKS.hoodoo(1),shrub,ROCKS.tor()]
	for j in range(1,L.N-1):
		for i in range(1,L.N-1):
			var forest := cover[(j*L.N+i)*4]
			var sand := cover[(j*L.N+i)*4+2]
			var mix := (i*374761393+j*668265263) & 0x7fffffff
			mix = ((mix ^ (mix >> 13))*1274126177) & 0x7fffffff
			if sand > 60 or (forest < 24 and heights[j*L.N+i] > 150.0):
				_place_stone(stones,i,j,sand,forest)
			if forest < 24:
				continue
			if sand > 90 and (mix & 1023) > 20:
				continue
			if (mix & 255) > (forest-30)*0.6:
				continue
			var x := -L.HALF+(i+((mix >> 8) & 255)/255.0-0.5)*L.CELL
			var z := -L.HALF+(j+((mix >> 16) & 255)/255.0-0.5)*L.CELL
			var h := height_at(x,z)
			if h < 1.8:
				continue
			var pick := ((mix >> 24) & 127)/127.0
			var needles := h > 55.0+pick*70.0 or pick < 0.18
			var key := mini(j/64,CHUNKS-1)*CHUNKS+mini(i/64,CHUNKS-1)
			if not groups.has(key):
				groups[key] = [[],[]]
			var scale := 0.72+pick*0.55
			var basis := Basis(Vector3.UP,pick*TAU*7.0).scaled(Vector3.ONE*scale)
			groups[key][0 if needles else 1].append(Transform3D(basis,Vector3(x,h-0.4,z)))
			_mark_caster(x,z,scale,CAST_FIR if needles else CAST_BROADLEAF)
	for key in groups:
		_scatter(conifer_tree,null,groups[key][0],TREE_RANGE)
		_scatter(broadleaf_tree,null,groups[key][1],TREE_RANGE)
	var stone_paint := [rocks,rocks,rocks,rocks,rocks,rocks,null,granite] # scrub brings its own leaf material
	for key in stones:
		for shape in rock_meshes.size():
			# Hoodoos stand tall enough to read from farther away.
			var reach := TREE_RANGE*(1.8 if shape == 4 or shape == 5 else 1.0)
			_scatter(rock_meshes[shape],stone_paint[shape],stones[key][shape],reach)

# One sample's chance of a boulder, a ledge, a hoodoo or scrub on sandstone, or of a granite tor
# on bare high ground; the first three come in two shapes each. Rocks gather rather than
# spread evenly: in clumps of a few dozen meters with open ground between, as fallen blocks
# heaped at the foot of cliffs, and hoodoos in a few fields and along the rims.
func _place_stone(stones: Dictionary,i: int,j: int,sand: int,forest: int) -> void:
	var mix := (i*1103515245+j*805306457+12345) & 0x7fffffff
	mix = ((mix ^ (mix >> 15))*2246822519) & 0x7fffffff
	var roll := (mix & 4095)/4095.0
	var m := j*L.N+i
	var slope := Vector2(heights[m+1]-heights[m-1],heights[m+L.N]-heights[m-L.N]).length()/(2.0*L.CELL)
	# How far the ground climbs (a cliff above) or drops (a rim) within two samples.
	var above := 0.0
	var below := 0.0
	for o: Vector2i in [Vector2i(2,0),Vector2i(-2,0),Vector2i(0,2),Vector2i(0,-2),Vector2i(2,2),Vector2i(-2,-2),Vector2i(2,-2),Vector2i(-2,2)]:
		var n := clampi(j+o.y,0,L.N-1)*L.N+clampi(i+o.x,0,L.N-1)
		above = maxf(above,heights[n]-heights[m])
		below = maxf(below,heights[m]-heights[n])
	var clump := smoothstep(0.52,0.78,_patches(i,j,6.0,11))
	var kind := -1
	if sand > 60:
		var w := sand/255.0
		var talus := smoothstep(5.0,14.0,above)
		var field := smoothstep(0.6,0.78,_patches(i,j,24.0,29))
		var rim := smoothstep(4.0,12.0,below)*(1.0 if slope < 0.35 else 0.0)
		var hoodoo := (0.075*field*(0.3+clump)+0.022*rim)*(1.0 if slope < 0.3 else 0.0)
		var boulder := hoodoo+0.13*clump+0.09*talus
		var ledge := boulder+0.09*clump*(1.0 if slope < 0.3 else 0.0)
		# Scrub grows around the clumps, and now and then in the open.
		var scrub := ledge+(0.1*smoothstep(0.3,0.6,_patches(i,j,6.0,11))+0.017)*(1.0 if slope < 0.45 else 0.0)
		if roll < hoodoo*w: kind = 2
		elif roll < boulder*w: kind = 0
		elif roll < ledge*w: kind = 1
		elif roll < scrub*w: kind = 3
	elif slope < 0.8 and roll < 0.06*clump+0.028*smoothstep(5.0,14.0,above):
		kind = 4
	if kind < 0:
		return
	var x := -L.HALF+(i+((mix >> 12) & 255)/255.0-0.5)*L.CELL
	var z := -L.HALF+(j+((mix >> 20) & 255)/255.0-0.5)*L.CELL
	var h := height_at(x,z)
	if h < 1.8:
		return
	var pick := ((mix >> 4) & 255)/255.0
	var key := mini(j/64,CHUNKS-1)*CHUNKS+mini(i/64,CHUNKS-1)
	if not stones.has(key):
		stones[key] = [[],[],[],[],[],[],[],[]]
	# Sandstone boulders and ledges are big enough to read from the air, like the granite.
	# The biggest stand in the middle of their clump.
	var scale: float = (0.75+pick*0.6)*[2.1,1.8,1.2,1.2,1.1][kind]*(lerpf(0.7,1.12,clump) if kind != 2 else 1.0)
	var basis := Basis(Vector3.UP,pick*TAU*5.0).scaled(Vector3(scale,scale*(0.85+pick*0.4),scale))
	var variant := (mix >> 28) & 1 if kind < 3 else 0
	stones[key][[0,2,4,6,7][kind]+variant].append(Transform3D(basis,Vector3(x,h-0.5,z)))
	var cast: int = [CAST_LUMP,CAST_LEDGE,CAST_HOODOO+32*variant,0,CAST_LUMP][kind]
	if cast > 0:
		_mark_caster(x,z,scale,cast)

# Smooth noise over the height samples, one random value every `size` of them, 0 to 1.
func _patches(i: int,j: int,size: float,seed: int) -> float:
	var gx := i/size
	var gz := j/size
	var x0 := floori(gx)
	var z0 := floori(gz)
	var fx := smoothstep(0.0,1.0,gx-x0)
	var fz := smoothstep(0.0,1.0,gz-z0)
	return lerpf(lerpf(_noise_at(x0,z0,seed),_noise_at(x0+1,z0,seed),fx),
		lerpf(_noise_at(x0,z0+1,seed),_noise_at(x0+1,z0+1,seed),fx),fz)

func _noise_at(x: int,z: int,seed: int) -> float:
	var h := (x*73856093^z*19349663^seed*83492791) & 0x7fffffff
	h = ((h ^ (h >> 13))*1274126177) & 0x7fffffff
	return ((h >> 7) & 65535)/65535.0

# Notes a tree or rock in the height sample nearest it, for the terrain to cast its shadow;
# the first one noted in a sample keeps it.
func _mark_caster(x: float,z: float,scale: float,kind: int) -> void:
	var g := Vector2(x+L.HALF,z+L.HALF)/L.CELL+Vector2(0.5,0.5)
	var i := floori(g.x)
	var j := floori(g.y)
	if i < 0 or j < 0 or i >= L.N or j >= L.N:
		return
	var at := (j*L.N+i)*4
	if tree_bytes[at] != 0:
		return
	tree_bytes[at] = kind
	tree_bytes[at+1] = clampi(roundi((g.x-i)*255.0),0,255)
	tree_bytes[at+2] = clampi(roundi((g.y-j)*255.0),0,255)
	tree_bytes[at+3] = clampi(roundi(scale/3.0*255.0),0,255)

# The terrain shader finds the trees and rocks around each point in this map and darkens the
# ground under their shadows, so the shadows lie exactly on the faceted ground.
func _tree_shadows() -> void:
	var image := Image.create_from_data(L.N,L.N,false,Image.FORMAT_RGBA8,tree_bytes)
	terrain.set_shader_parameter("tree_map",ImageTexture.create_from_image(image))
	tree_bytes = PackedByteArray()

func _scatter(mesh: Mesh,material: Material,places: Array,reach: float) -> MultiMeshInstance3D:
	if places.is_empty():
		return null
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = places.size()
	for n in places.size():
		batch.set_instance_transform(n,places[n])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = material
	if material != roofs:
		# Trees and rocks use the terrain's existing caster map.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if reach > 0.0:
		node.visibility_range_end = reach
		node.visibility_range_end_margin = 60.0
	add_child(node)
	return node

# Homes, hubs and spires on a street grid around the river mouth, skipping water and steep ground.
func _town() -> void:
	var cover := cover_image.get_data()
	var houses := {}
	var yard_trees := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4410
	var reach := ceili(L.TOWN_RADIUS/STREET)+1
	for bx in range(-reach,reach):
		for bz in range(-reach,reach):
			for corner in 4:
				var local := Vector2((bx+0.5)*STREET+(corner%2*2-1)*11.0,(bz+0.5)*STREET+(corner/2*2-1)*11.0)
				local += Vector2(rng.randf_range(-2.5,2.5),rng.randf_range(-2.5,2.5))
				var at := L.TOWN+local.rotated(0.5)
				var edge := at.distance_to(L.TOWN)/L.TOWN_RADIUS
				if edge > 0.7+rng.randf()*0.35:
					continue
				var h := height_at(at.x,at.y)
				var low := minf(minf(height_at(at.x+6,at.y),height_at(at.x-6,at.y)),minf(height_at(at.x,at.y+6),height_at(at.x,at.y-6)))
				if h < 1.8 or h-low > 2.5:
					continue
				var gi := clampi(roundi((at.x+L.HALF)/L.CELL),0,L.N-1)
				var gj := clampi(roundi((at.y+L.HALF)/L.CELL),0,L.N-1)
				if cover[(gj*L.N+gi)*4+3] > 20:
					continue
				var turn := -0.5+PI*0.5*(rng.randi()%4)
				var tall := edge < 0.32 and rng.randf() < 0.45
				var design := 3 if tall else (2 if edge < 0.45 and rng.randf() < 0.3 else rng.randi()%2)
				var wall := rng.randi()%(3 if tall else 5)
				var size: Vector3
				match design:
					3: size = Vector3(rng.randf_range(11,15),rng.randf_range(14,19),rng.randf_range(10,13))
					2: size = Vector3(rng.randf_range(8,10),rng.randf_range(4.5,5.5),rng.randf_range(8,10))
					1: size = Vector3(rng.randf_range(7,9),rng.randf_range(5.0,6.0),rng.randf_range(7,9))
					_: size = Vector3(rng.randf_range(7,10),rng.randf_range(4.5,6.0),rng.randf_range(6,8.5))
				var place := Transform3D(Basis(Vector3.UP,turn)*Basis.from_scale(size),Vector3(at.x,low-0.6,at.y))
				var key := design*8+wall
				if not houses.has(key): houses[key] = []
				houses[key].append(place)
				# A garden tree beside some houses.
				if design < 2 and rng.randf() < 0.35:
					var yard := at+Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()*rng.randf_range(7.5,9.5)
					var yh := height_at(yard.x,yard.y)
					if yh > 1.8:
						var s := rng.randf_range(0.55,0.8)
						yard_trees.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s),Vector3(yard.x,yh-0.3,yard.y)))
						_mark_caster(yard.x,yard.y,s,CAST_BROADLEAF)
	for key in houses:
		var wall: int = key%8
		var mesh: ArrayMesh
		match key/8:
			0: mesh = _pod_mesh(WALLS[wall])
			1: mesh = _stack_mesh(WALLS[wall])
			2: mesh = _hub_mesh(WALLS[wall])
			_: mesh = _spire_mesh(BLOCK_WALLS[wall])
		_scatter(mesh,roofs,houses[key],0.0)
	_scatter(broadleaf_tree,null,yard_trees,TREE_RANGE)

func _airbase_point(u: float,v: float,y: float) -> Vector3:
	var a := L.AIRBASE_ANGLE
	return Vector3(L.AIRBASE.x+u*cos(a)-v*sin(a),y,L.AIRBASE.y+u*sin(a)+v*cos(a))

# Hangars, tower, radar, fuel tanks and parked jets along the apron.
func _airbase() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var facing := Basis(Vector3.UP,-L.AIRBASE_ANGLE)
	var ground := L.AIRBASE_HEIGHT
	for n in 3:
		var at := _airbase_point(-270.0+n*62.0,122.0,ground)
		_box(st,at+Vector3.UP*5.0,Vector3(48,10,34),Color(0.58,0.62,0.64),facing)
		_gable(st,at+Vector3.UP*10.0,Vector3(48,6,34),Color(0.42,0.47,0.5),facing)
		_box(st,at+facing*Vector3(0,4.5,-17.2),Vector3(40,9,0.6),Color(0.32,0.35,0.38),facing)
	var tower := _airbase_point(70.0,112.0,ground)
	_box(st,tower+Vector3.UP*11.0,Vector3(7,22,7),Color(0.86,0.86,0.82),facing)
	_box(st,tower+Vector3.UP*24.5,Vector3(11,5,11),Color(0.2,0.42,0.48),facing)
	_box(st,tower+Vector3.UP*27.4,Vector3(12,0.8,12),Color(0.75,0.75,0.72),facing)
	var radar := _airbase_point(190.0,116.0,ground)
	_box(st,radar+Vector3.UP*3.0,Vector3(10,6,10),Color(0.8,0.8,0.76),facing)
	_dome(st,radar+Vector3.UP*6.0,6.5,Color(0.94,0.94,0.9))
	for n in 3:
		_drum(st,_airbase_point(290.0+n*20.0,112.0+(n%2)*14.0,ground),6.0,7.0,Color(0.86,0.87,0.84))
	for n in 5:
		_jet(st,_airbase_point(-300.0+n*44.0,58.0,ground),facing,Color(0.55,0.58,0.62))
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = props
	add_child(node)

# --- Low-poly prop meshes, flat colors in the vertex color (alpha 1 = recolored per instance).

# --- Town buildings: white shells, dark glass and a lit seam. Walls carry their own color;
# alpha 1 parts (roofs) take one of the four roof tints per building and alpha 0.5 parts are
# lights. Unit meshes, scaled per building.

const GLASS := Color(0.10,0.17,0.25,0.0)
const TRIM := Color(0.42,0.49,0.56,0.0)
const ROOF := Color(1,1,1,1.0)
const AMBER := Color(1.0,0.66,0.30,0.5)
const CYAN := Color(0.40,0.92,0.95,0.5)
const WALLS := [Color(0.93,0.93,0.90,0.0),Color(0.86,0.89,0.91,0.0),Color(0.95,0.91,0.84,0.0),
	Color(0.78,0.83,0.87,0.0),Color(0.90,0.92,0.94,0.0)]
const BLOCK_WALLS := [Color(0.92,0.93,0.93,0.0),Color(0.76,0.81,0.86,0.0),Color(0.94,0.90,0.84,0.0)]

# A box that narrows upward (top is the share of the width left) and leans its top by lean.
func _taper(st: SurfaceTool,base: Vector3,size: Vector3,top: Vector2,color: Color,lean := Vector3.ZERO) -> void:
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		low.append(base+Vector3(c.x*size.x,0,c.y*size.z)*0.5)
		high.append(base+Vector3(c.x*size.x*top.x*0.5,size.y,c.y*size.z*top.y*0.5)+lean)
	for k in 4:
		var n := (k+1)%4
		_quad(st,low[k],low[n],high[n],high[k],color)
	_quad(st,high[0],high[1],high[2],high[3],color)

# Dwelling pod: a flared shell round a band of glass under one tilted roof blade.
func _pod_mesh(wall: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_taper(st,Vector3.ZERO,Vector3(0.84,0.30,0.84),Vector2(1.16,1.16),wall)
	_box(st,Vector3(0,0.45,0),Vector3(0.90,0.30,0.90),GLASS)
	_box(st,Vector3(0,0.615,0),Vector3(0.94,0.03,0.94),AMBER)
	for x: float in [-0.46,0.46]:
		_box(st,Vector3(x,0.45,0),Vector3(0.07,0.32,0.5),wall)
	_box(st,Vector3(0,0.74,0),Vector3(1.22,0.08,1.16),ROOF,Basis(Vector3.BACK,0.10))
	_box(st,Vector3(0.1,0.80,0),Vector3(0.6,0.03,0.7),GLASS,Basis(Vector3.BACK,0.10))
	return st.commit()

# Two units stacked crosswise, the upper one hanging out over the lower.
func _stack_mesh(wall: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_taper(st,Vector3.ZERO,Vector3(0.9,0.50,0.72),Vector2(1.0,0.9),wall)
	_box(st,Vector3(0.04,0.26,0),Vector3(0.88,0.22,0.74),GLASS)
	_box(st,Vector3(0,0.53,0),Vector3(0.80,0.06,1.0),AMBER)
	_box(st,Vector3(-0.08,0.83,0.06),Vector3(0.72,0.56,1.16),wall)
	_box(st,Vector3(-0.08,0.84,0.06),Vector3(0.58,0.34,1.18),GLASS)
	_box(st,Vector3(-0.08,1.13,0.06),Vector3(0.82,0.06,1.24),ROOF)
	_box(st,Vector3(0.32,0.56,-0.1),Vector3(0.24,0.05,0.5),Color(0.30,0.47,0.27,0.0))
	return st.commit()

# Neighbourhood hub: a low round hall with a ring of glass, a lit crown and a dome.
func _hub_mesh(wall: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_drum(st,Vector3.ZERO,0.56,0.26,wall)
	_drum(st,Vector3.UP*0.26,0.50,0.30,GLASS)
	_drum(st,Vector3.UP*0.56,0.53,0.05,CYAN)
	_drum(st,Vector3.UP*0.61,0.62,0.10,ROOF)
	_dome(st,Vector3.UP*0.71,0.36,GLASS)
	for k in 5:
		var a := TAU*k/5.0
		_box(st,Vector3(cos(a)*0.51,0.42,sin(a)*0.51),Vector3(0.06,0.32,0.06),wall)
	return st.commit()

# Residential spire: a glass core between two white blades of different height, with floor
# lines, a garden step and a lit seam up the taller blade.
func _spire_mesh(wall: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_taper(st,Vector3.ZERO,Vector3(1.25,0.10,1.25),Vector2(0.92,0.92),wall)
	_taper(st,Vector3.UP*0.10,Vector3(0.78,0.82,0.86),Vector2(0.86,0.86),GLASS)
	for k in 9:
		var y := 0.16+k*0.085
		var w := 1.0-(y-0.10)*0.17
		_box(st,Vector3(0,y,0),Vector3(0.80*w,0.010,0.88*w),TRIM if k%3 else AMBER)
	_taper(st,Vector3(-0.40,0.10,0),Vector3(0.22,0.94,0.96),Vector2(0.6,0.55),wall,Vector3(0.10,0,0))
	_taper(st,Vector3(0.40,0.10,0),Vector3(0.20,0.62,0.96),Vector2(0.7,0.7),wall,Vector3(-0.04,0,0))
	_taper(st,Vector3(-0.518,0.16,0),Vector3(0.02,0.80,0.07),Vector2(1.0,0.8),CYAN,Vector3(0.135,0,0))
	_box(st,Vector3(0.46,0.115,0),Vector3(0.22,0.02,0.8),Color(0.30,0.47,0.27,0.0))
	_box(st,Vector3(0.02,0.93,0),Vector3(0.62,0.02,0.70),ROOF)
	return st.commit()

# Landmarks built where they stand, in world meters: a signal spire and a sensor dish.
func _landmarks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spot := L.TOWN+Vector2(46,-40).rotated(0.5)
	var at := Vector3(spot.x,_flat_ground(spot,16.0)-0.6,spot.y)
	spire = at
	var white := Color(0.92,0.94,0.95,0.0)
	_drum(st,at,11.0,3.0,TRIM)
	_drum(st,at+Vector3.UP*3.0,8.0,4.0,GLASS)
	_drum(st,at+Vector3.UP*7.0,9.0,1.0,white)
	_cone(st,at+Vector3.UP*7.0,3.6,47.0,6,white,0.0)
	for y: float in [18.0,28.0,37.0]:
		_drum(st,at+Vector3.UP*y,5.4-y*0.06,0.8,TRIM)
		_drum(st,at+Vector3.UP*(y+0.8),5.0-y*0.06,0.4,CYAN)
	var mast := L.TOWN+Vector2(-150,120).rotated(0.5)
	var base := Vector3(mast.x,_flat_ground(mast,8.0)-0.4,mast.y)
	_taper(st,base,Vector3(7,14,7),Vector2(0.45,0.45),white)
	_drum(st,base+Vector3.UP*14.0,4.6,1.4,TRIM)
	_drum(st,base+Vector3.UP*15.4,4.2,0.4,AMBER)
	_dome(st,base+Vector3.UP*15.8,4.4,white)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = props
	add_child(node)

# The lowest ground within reach of a point, so a building never hangs over a slope.
func _flat_ground(at: Vector2,reach: float) -> float:
	var low := height_at(at.x,at.y)
	for d: Vector2 in [Vector2(reach,0),Vector2(-reach,0),Vector2(0,reach),Vector2(0,-reach)]:
		low = minf(low,height_at(at.x+d.x,at.y+d.y))
	return low

func _tri(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	for p in [a,b,c]:
		st.set_color(color)
		st.add_vertex(p)

func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	_tri(st,a,b,c,color)
	_tri(st,a,c,d,color)

func _box(st: SurfaceTool,center: Vector3,size: Vector3,color: Color,basis := Basis.IDENTITY) -> void:
	var c: Array[Vector3] = []
	for k in 8:
		c.append(center+basis*(Vector3(k%2*2-1,k/2%2*2-1,k/4*2-1)*size*0.5))
	_quad(st,c[2],c[6],c[7],c[3],color) # top
	_quad(st,c[0],c[4],c[6],c[2],color)
	_quad(st,c[1],c[3],c[7],c[5],color)
	_quad(st,c[0],c[2],c[3],c[1],color)
	_quad(st,c[4],c[5],c[7],c[6],color)

# A pitched roof sitting on base: ridge along local x, size = (length, rise, depth).
func _gable(st: SurfaceTool,base: Vector3,size: Vector3,color: Color,basis := Basis.IDENTITY) -> void:
	var h := size*0.5
	var p := func(x: float,y: float,z: float) -> Vector3: return base+basis*Vector3(x,y,z)
	var a: Vector3 = p.call(-h.x,0,-h.z)
	var b: Vector3 = p.call(h.x,0,-h.z)
	var c: Vector3 = p.call(h.x,0,h.z)
	var d: Vector3 = p.call(-h.x,0,h.z)
	var r0: Vector3 = p.call(-h.x,size.y,0)
	var r1: Vector3 = p.call(h.x,size.y,0)
	_quad(st,a,b,r1,r0,color)
	_quad(st,d,c,r1,r0,color)
	_tri(st,a,r0,d,color)
	_tri(st,b,r1,c,color)

func _cone(st: SurfaceTool,base: Vector3,radius: float,height: float,sides: int,color: Color,twist: float) -> void:
	var tip := base+Vector3.UP*height
	for k in sides:
		var a := TAU*k/sides+twist
		var b := TAU*(k+1)/sides+twist
		var left := base+Vector3(cos(a),0,sin(a))*radius
		var right := base+Vector3(cos(b),0,sin(b))*radius
		_tri(st,left,right,tip,color)
		_tri(st,left,right,base+Vector3.UP*0.3,color.darkened(0.2))

func _drum(st: SurfaceTool,base: Vector3,radius: float,height: float,color: Color) -> void:
	var top := base+Vector3.UP*height
	for k in 10:
		var a := TAU*k/10.0
		var b := TAU*(k+1)/10.0
		var da := Vector3(cos(a),0,sin(a))*radius
		var db := Vector3(cos(b),0,sin(b))*radius
		_quad(st,base+da,base+db,top+db,top+da,color)
		_tri(st,top,top+da,top+db,color.darkened(0.08))

func _dome(st: SurfaceTool,base: Vector3,radius: float,color: Color) -> void:
	var rings := [0.0,0.5,0.85,1.0]
	for r in 3:
		for k in 10:
			var a := TAU*k/10.0
			var b := TAU*(k+1)/10.0
			var lo := sin(rings[r]*PI*0.5)
			var hi := sin(rings[r+1]*PI*0.5)
			var rl := cos(rings[r]*PI*0.5)*radius
			var rh := cos(rings[r+1]*PI*0.5)*radius
			_quad(st,base+Vector3(cos(a)*rl,lo*radius,sin(a)*rl),base+Vector3(cos(b)*rl,lo*radius,sin(b)*rl),
				base+Vector3(cos(b)*rh,hi*radius,sin(b)*rh),base+Vector3(cos(a)*rh,hi*radius,sin(a)*rh),color)

func _jet(st: SurfaceTool,at: Vector3,basis: Basis,color: Color) -> void:
	var p := func(x: float,y: float,z: float) -> Vector3: return at+basis*Vector3(x,y,z)
	_box(st,at+basis*Vector3(0,1.5,0),Vector3(1.8,1.6,13),color,basis)
	_tri(st,p.call(0,1.6,-2.5),p.call(-5.5,1.4,2.5),p.call(5.5,1.4,2.5),color.darkened(0.1))
	_tri(st,p.call(0,2.2,4.0),p.call(0,5.0,6.3),p.call(0,2.2,6.5),color.darkened(0.15))
	_tri(st,p.call(0,1.8,4.8),p.call(-2.6,1.7,6.5),p.call(2.6,1.7,6.5),color.darkened(0.1))
	_box(st,at+basis*Vector3(0,2.2,-3.6),Vector3(1.1,0.7,2.4),Color(0.2,0.3,0.36),basis)
