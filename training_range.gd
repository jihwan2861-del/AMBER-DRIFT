extends "res://archipelago.gd"

const NAME := "훈련장"
const ISLANDS := [
	Vector4(-148,116,136,184),
	Vector4(257,-194,154,211),
	Vector4(-238,-401,124,175),
	Vector4(180,-630,150,132),
	Vector4(-215,-910,144,175),
]

func _ready() -> void:
	exploration = true
	super._ready()
	water.mesh.size = Vector2.ONE*18000.0
	for child in get_children():
		if child is WorldEnvironment:
			child.environment.fog_depth_begin = 400.0
			child.environment.fog_depth_end = 7800.0
	var asphalt := Color("#324451")
	var marker := Color("#e9e0b6")
	var gold := Color("#ffc468")
	_box(Vector3(-146,14.0,118),Vector3(31,3,182),asphalt)
	for z in range(43,195,15):
		_box(Vector3(-146,15.6,z),Vector3(0.8,0.15,7),marker)
	for x in [-16,16]:
		for z in [29,207]:
			_box(Vector3(-146+x,16,z),Vector3(2,1.5,2),gold)
	for z in [118,18,-82,-228,-374,-530,-710,-880]:
		_buoy(Vector3(-47,0,z),gold)
		_buoy(Vector3(47,0,z),Color("#a6e6db"))

func height_at(x: float, z: float) -> float:
	var height := -3.0
	for island in ISLANDS:
		var distance := Vector2((x-island.x)/island.z,(z-island.y)/island.w).length()
		var land := 1.0-distance+coastline.get_noise_2d(x,z)*0.065
		if land > 0.0:
			var hill := smoothstep(0.19,1.0,land)*(9.0+relief.get_noise_2d(x,z)*4.0)
			height = maxf(height,-0.9+land*12.0+hill)
	if absf(x+146.0) < 18.5 and absf(z-118.0) < 94.0:
		return 14.5
	return height

func _height(x: float,z: float,_profile: Vector4) -> float:
	return height_at(x,z)

func _buoy(at: Vector3, light: Color) -> void:
	_box(at+Vector3.UP*0.5,Vector3(5,2.2,5),Color("#34434d"))
	_box(at+Vector3.UP*3.1,Vector3(1.5,4.8,1.5),Color("#8c9d9c"))
	_box(at+Vector3.UP*6.0,Vector3(3.4,1.3,3.4),light)

func _box(at: Vector3, dimensions: Vector3,color: Color) -> void:
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	node.mesh = shape
	node.material_override = material
	node.position = at
	add_child(node)

