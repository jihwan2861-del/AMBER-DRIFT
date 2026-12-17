extends Node3D

@export var world_seed := 19763
@export_range(120,650) var tile_size := 430.0
@export_range(20,72) var terrain_resolution := 44
@export_range(12,65) var mountain_height := 38.0
@export_range(0,180) var forest_density := 120
var exploration := false
var continent = preload("res://continental.gd").new()
var relief := FastNoiseLite.new()
var coastline := FastNoiseLite.new()
var cells := {}
var current := Vector2i(999999,999999)
var terrain := ShaderMaterial.new()
var pine: ArrayMesh
var water: MeshInstance3D
var daylight: ShaderMaterial
var airframe_paint := ShaderMaterial.new()
var sun: DirectionalLight3D
var twilight := 0.0

func prepare_noise() -> void:
	relief.seed = world_seed
	relief.frequency = 0.029
	coastline.seed = world_seed+1
	coastline.frequency = 0.019

func _ready() -> void:
	prepare_noise()
	terrain.shader = preload("res://island.gdshader")
	pine = _pine_mesh()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	daylight = preload("res://flight_clouds.tres").duplicate()
	sky.sky_material = daylight
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c4dbef")
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color("#b8dbf1")
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = tile_size * 0.95
	env.fog_depth_end = tile_size * 2.15
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-43,142,0)
	add_child(sun)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE*tile_size*8.0
	water = MeshInstance3D.new()
	water.mesh = plane
	var waves := ShaderMaterial.new()
	waves.shader = preload("res://water.gdshader")
	water.material_override = waves
	add_child(water)
	airframe_paint.shader = preload("res://airframe_light.gdshader")
	_apply_sun()

func _apply_sun() -> void:
	preload("res://flight_lighting.gd").apply(daylight,sun,[airframe_paint,terrain,water.material_override],twilight)

func set_twilight(amount: float) -> void:
	if is_equal_approx(amount,twilight): return
	twilight = amount
	_apply_sun()

func _cell_at(x: float,z: float) -> Vector2i:
	return Vector2i(roundi(x/tile_size),roundi(z/tile_size))

func _profile(id: Vector2i) -> Vector4:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(id.x,world_seed,id.y))
	var center := Vector2(id)*tile_size + Vector2(rng.randf_range(-0.08,0.08),rng.randf_range(-0.08,0.08))*tile_size
	return Vector4(center.x,center.y,rng.randf_range(0.22,0.36)*tile_size,rng.randf_range(0.22,0.36)*tile_size)

func _height(x: float,z: float,profile: Vector4) -> float:
	if exploration: return continent.elevation(x,z)
	var d := Vector2((x-profile.x)/profile.z,(z-profile.y)/profile.w)
	var land := 1.0-d.length()+coastline.get_noise_2d(x,z)*0.34
	if land < -0.12: return -2.5
	var ridge := 1.0-absf(relief.get_noise_2d(x,z)*1.9)
	return -1.4+land*7.0+pow(maxf(land,0),1.55)*ridge*mountain_height

func height_at(x: float,z: float) -> float:
	if exploration: return continent.elevation(x,z)
	return _height(x,z,_profile(_cell_at(x,z)))

func refresh(at: Vector3) -> void:
	var id := _cell_at(at.x,at.z)
	if id == current: return
	current = id
	terrain.set_shader_parameter("continental",exploration)
	water.position = Vector3(id.x*tile_size,0,id.y*tile_size)
	for old: Vector2i in cells.keys():
		if absi(old.x-id.x)>2 or absi(old.y-id.y)>2:
			cells[old].queue_free()
			cells.erase(old)
	for x in range(id.x-2,id.x+3):
		for z in range(id.y-2,id.y+3):
			var key := Vector2i(x,z)
			if not cells.has(key): _build_cell(key)

func _build_cell(id: Vector2i) -> void:
	var tile := Node3D.new()
	add_child(tile)
	cells[id] = tile
	var profile := _profile(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(id.x,world_seed+71,id.y))
	if exploration:
		profile = Vector4(id.x*tile_size,id.y*tile_size,tile_size/2,tile_size/2)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64 if exploration else terrain_resolution
	var span := 2.0 if exploration else 2.65
	for z in n+1:
		for x in n+1:
			var world_x := profile.x+(float(x)/n-0.5)*profile.z*span
			var world_z := profile.y+(float(z)/n-0.5)*profile.w*span
			surface.add_vertex(Vector3(world_x,_height(world_x,world_z,profile),world_z))
	for z in n:
		for x in n:
			var i := z*(n+1)+x
			for idx in [i,i+1,i+n+1,i+1,i+n+2,i+n+1]: surface.add_index(idx)
	surface.generate_normals()
	var island := MeshInstance3D.new()
	island.mesh = surface.commit()
	island.material_override = terrain
	tile.add_child(island)
	var trees: Array[Transform3D] = []
	for i in forest_density*2:
		var x := profile.x+rng.randf_range(-1,1)*profile.z
		var z := profile.y+rng.randf_range(-1,1)*profile.w
		var h := _height(x,z,profile)
		if h<3.0 or h>mountain_height*0.66 or coastline.get_noise_2d(x*1.8,z*1.8)<-0.15: continue
		var scale_factor := rng.randf_range(0.58,1.25)
		trees.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_factor),Vector3(x,h+1.7*scale_factor,z)))
		if trees.size()>=forest_density: break
	if forest_density>0 and not trees.is_empty():
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = pine
		batch.instance_count = trees.size()
		for i in trees.size():
			batch.set_instance_transform(i,trees[i])
			batch.set_instance_color(i,Color("#32804c").lerp(Color("#579446"),rng.randf()))
		var forest := MultiMeshInstance3D.new()
		forest.multimesh = batch
		tile.add_child(forest)

func _pine_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in 3:
		var radius := 1.34 - tier*0.27
		var base_y := -1.8 + tier*0.94
		for side in 7:
			var a := TAU*side/7.0 + tier*0.26
			var b := a+TAU/7.0
			var left := Vector3(cos(a)*radius,base_y,sin(a)*radius)
			var right := Vector3(cos(b)*radius,base_y,sin(b)*radius)
			var tip := Vector3(0,base_y+2.12-tier*0.1,0)
			var normal := (tip-left).cross(right-left).normalized()
			for point in [left,right,tip]:
				surface.set_normal(normal)
				surface.add_vertex(point)
	var leaf := StandardMaterial3D.new()
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.vertex_color_use_as_albedo = true
	leaf.roughness = 1.0
	surface.set_material(leaf)
	return surface.commit()
