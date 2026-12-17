extends SceneTree
## Bakes the aircraft into the wireframes the briefing shows: art/wire/<name>.res.
##   godot --headless --path . --script res://tools/bake_wire.gd
## Each is the game's own model, welded and simplified, nose to -Z, one unit long or wide
## (whichever is more). Surface 0 is the skin, which hides the lines behind it; surface 1 the edges, each a strip
## that wire.gdshader widens on screen: the far end is in CUSTOM0, the side in UV.x.
## UV.y is the length of an edge sharp enough to be worth drawing on a small marker, or 0.

const OUT := "res://art/wire/"
const NAMES := ["kestrel","merlin","peregrine","gyrfalcon","shrike"]
const FOES := ["scout","raider","heavy","kamikaze","launcher"]
const FACES := 900              # about this many are left of a fighter
const SHIP_FACES := 1500
const CREASE := 0.965           # cosine: flatter joints than this draw no line
const SHARP := 0.75            # and flatter than this, none on a small marker

func _initialize() -> void:
	_run()

func _run() -> void:
	# These name autoloads, which are not there yet when this script is compiled.
	await process_frame
	var Visual: GDScript = load("res://aircraft_visual.gd")
	var Drones: GDScript = load("res://drones.gd")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for i in NAMES.size():
		_bake(NAMES[i],Visual.AIRFRAMES[i],Basis(Vector3.UP,PI*0.5) if i in Visual.TRIPO_FITS else Basis(),FACES)
	for i in FOES.size():
		var up := Vector3.RIGHT if i in [0,2] else Vector3.UP
		var facing := Basis.looking_at(Drones.HULL_FORWARD[i],up).inverse()
		var fit: Vector3 = Drones.HULL_FIT[i]
		_bake(FOES[i],Drones.HULLS[i],facing.scaled(Vector3(fit.x,fit.y,1.0)),FACES,load("res://fleet/heavy_wing.gd").build() if i == 2 else null,fit.z)
	_bake("flagship",preload("res://fleet/models/flagship_sf70.glb"),Basis(Vector3.UP,PI*0.5).scaled(Vector3(48,41,42)),SHIP_FACES)
	_bake("dreadnought",preload("res://fleet/models/dreadnought_sf70.glb"),Basis(Vector3.UP,PI*0.5).scaled(Vector3(51,39,38)),SHIP_FACES)
	quit()

func _bake(title: String, scene: PackedScene, pose: Basis, limit: int, wings: Mesh = null, length := 1.0) -> void:
	var root_node := scene.instantiate()
	var corners := PackedVector3Array()
	for part: MeshInstance3D in root_node.find_children("*","MeshInstance3D",true,false):
		var at := part.transform
		var up := part.get_parent()
		while up is Node3D:
			at = (up as Node3D).transform*at
			up = up.get_parent()
		corners.append_array(Transform3D(pose,Vector3.ZERO)*(at*part.mesh.get_faces()))
	root_node.free()
	var box := AABB(corners[0],Vector3.ZERO)
	for p in corners: box = box.expand(p)
	if wings:
		# In the game these are fixed to a hull centred on them, this long.
		var fit := length/box.size.z
		corners = Transform3D(Basis().scaled(Vector3.ONE*fit),-box.get_center()*fit)*corners
		corners.append_array(wings.get_faces())
		box = AABB(corners[0],Vector3.ZERO)
		for p in corners: box = box.expand(p)
	var size := maxf(box.size.x,box.size.z)
	for i in corners.size(): corners[i] = (corners[i]-box.get_center())/size
	# Weld.
	var ids := {}
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for i in range(0,corners.size(),3):
		var face := PackedInt32Array()
		for j in 3:
			var p := corners[i+j]
			var key := Vector3i((p*2500.0).round())
			if not ids.has(key):
				ids[key] = points.size()
				points.append(p)
			face.append(ids[key])
		if face[0]!=face[1] and face[1]!=face[2] and face[0]!=face[2]: index.append_array(face)
	index = _simplify(points,index,limit)
	_save(title,points,index)

func _simplify(points: PackedVector3Array, index: PackedInt32Array, limit: int) -> PackedInt32Array:
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0,index.size(),3):
		var n := (points[index[i+2]]-points[index[i]]).cross(points[index[i+1]]-points[index[i]])
		for j in 3: normals[index[i+j]] += n
	for i in normals.size(): normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.0 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ImporterMesh.new()
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.generate_lods(60.0,60.0,[])
	var best := index
	for i in mesh.get_surface_lod_count(0):
		var lod := mesh.get_surface_lod_indices(0,i)
		if absi(lod.size()/3-limit) < absi(best.size()/3-limit): best = lod
	return best

func _save(title: String, points: PackedVector3Array, index: PackedInt32Array) -> void:
	var edges := {} # two point ids -> the normals of the faces either side
	for i in range(0,index.size(),3):
		var n := (points[index[i+2]]-points[index[i]]).cross(points[index[i+1]]-points[index[i]]).normalized()
		for j in 3:
			var a := index[i+j]
			var b := index[i+(j+1)%3]
			var key := Vector2i(mini(a,b),maxi(a,b))
			if not edges.has(key): edges[key] = []
			edges[key].append(n)
	var at := PackedVector3Array()
	var far := PackedFloat32Array()
	var uv := PackedVector2Array()
	var strip := PackedInt32Array()
	for key: Vector2i in edges:
		var sides: Array = edges[key]
		if sides.size() == 2 and sides[0].dot(sides[1]) > CREASE: continue
		var worth := points[key.x].distance_to(points[key.y])
		if sides.size() == 2 and sides[0].dot(sides[1]) > SHARP: worth = 0.0
		var n := at.size()
		for end in 2:
			var here := points[key.x if end == 0 else key.y]
			var there := points[key.y if end == 0 else key.x]
			for side in 2:
				at.append(here)
				far.append_array([there.x,there.y,there.z])
				# The direction to the far end turns round at the other end, and the side with it.
				uv.append(Vector2(1.0 if (side == 0) == (end == 0) else -1.0,worth))
		strip.append_array([n,n+1,n+2,n+2,n+1,n+3])
	var mesh := ArrayMesh.new()
	var skin := []
	skin.resize(Mesh.ARRAY_MAX)
	skin[Mesh.ARRAY_VERTEX] = points
	skin[Mesh.ARRAY_INDEX] = index
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,skin)
	var lines := []
	lines.resize(Mesh.ARRAY_MAX)
	lines[Mesh.ARRAY_VERTEX] = at
	lines[Mesh.ARRAY_TEX_UV] = uv
	lines[Mesh.ARRAY_CUSTOM0] = far
	lines[Mesh.ARRAY_INDEX] = strip
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,lines,[],{},Mesh.ARRAY_CUSTOM_RGB_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	ResourceSaver.save(mesh,OUT+title+".res",ResourceSaver.FLAG_COMPRESS)
	print("WIRE %s faces %d lines %d" % [title,index.size()/3,strip.size()/6])
