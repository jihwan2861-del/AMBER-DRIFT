extends RefCounted
## Shared delta wing and swept fins around the Tripo centre body.

static func build() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("#454e5c")
	var red := Color("#cf2832")
	for side: float in [-1.0,1.0]:
		var previous := PackedVector3Array()
		for station in [[0.6,-2.8,3.0,0.52],[2.1,-1.4,3.25,0.35],[4.2,0.65,2.96,0.18],[4.9,1.45,2.78,0.09]]:
			var x: float = station[0]*side
			var section := PackedVector3Array([Vector3(x,0,station[1]),Vector3(x,station[3],station[1]*0.4+station[2]*0.6),Vector3(x,0,station[2]),Vector3(x,-station[3],station[2]*0.65)])
			if not previous.is_empty():
				for j in 4:
					var k := (j+1)%4
					_panel(surface,previous[j],previous[k],section[k],section[j],red if absf(x)>4.5 else steel.lightened(0.09*j))
			previous = section
		_panel(surface,previous[0],previous[1],previous[2],previous[3],red)
		var a := Vector3(2.55*side,1.64,2.55)
		var b := Vector3(2.55*side,1.64,3.28)
		_panel(surface,Vector3(1.6*side,0,0.0),a,b,Vector3(1.6*side,0,3.1),steel)
		_panel(surface,a,a+Vector3(0.16*side,0.26,0.41),b+Vector3(0.16*side,0.26,0.03),b,red)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mat)
	surface.generate_normals()
	return surface.commit()

static func _panel(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	surface.set_color(color)
	for point in [a,b,c,a,c,d]:
		surface.add_vertex(point)
