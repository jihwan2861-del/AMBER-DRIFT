extends RefCounted

const GRID := Vector3i(40, 16, 22)
const CELL := Vector3(0.66, 0.48, 0.65)
const LIGHT := Vector3(-0.44, 0.84, -0.32)
const PALETTE := [Color("#95adc8"), Color("#b2c9dc"), Color("#d3e3ec"), Color("#edf3f2"), Color("#fffcf0")]
const DIRECTIONS := [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
var volumes: Array[ArrayMesh] = []
var shadows: Array[Texture2D] = []

func prepare() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 46873
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	for variant in 8:
		var lobes: Array[Vector4] = []
		var crest := rng.randf_range(13,26)
		for i in 8:
			var x := 5.0+i*4.15
			var crown := exp(-pow((x-crest)/9.0,2))
			lobes.append(Vector4(x,4.3+3.1*crown+rng.randf_range(-0.6,0.6),
				10+rng.randf_range(-3.4,3.4),rng.randf_range(3.0,4.3)+2.8*crown))
		var cells := {}
		for x in GRID.x:
			for y in GRID.y:
				for z in GRID.z:
					var strongest := -INF
					var slope := Vector3.UP
					for lobe in lobes:
						var delta := Vector3(x-lobe.x,(y-lobe.y)*1.15,z-lobe.z)
						var density := lobe.w-delta.length()
						if density > strongest:
							strongest = density
							slope = delta.normalized()
					if strongest < 0: continue
					var lighting := slope.dot(LIGHT)*0.68 + (float(y)/GRID.y-0.35)*0.58
					cells[Vector3i(x,y,z)] = clampi(floori((lighting+0.64)*3.35),0,4)
		_bake(cells,paint)

func _bake(cells: Dictionary, paint: Material) -> void:
	var footprint := Image.create(GRID.x,GRID.z,false,Image.FORMAT_RGBA8)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell: Vector3i in cells:
		var tone: int = cells[cell]
		footprint.set_pixel(cell.x,cell.z,Color.WHITE)
		for normal: Vector3i in DIRECTIONS:
			if cells.has(cell+normal): continue
			var u := Vector3.RIGHT if normal.x == 0 else Vector3.BACK
			var v := Vector3(normal).cross(u)
			var center := Vector3(cell) - Vector3(GRID-Vector3i.ONE)*0.5 + Vector3(normal)*0.5
			var color: Color = PALETTE[tone]
			if normal.y < 0: color = color.darkened(0.06)
			for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
				surface.set_color(color)
				surface.add_vertex((center+(u*corner.x+v*corner.y)*0.5)*CELL)
	surface.index()
	surface.set_material(paint)
	volumes.append(surface.commit())
	shadows.append(ImageTexture.create_from_image(footprint))

func place(parent: Node3D, at: Vector3,rng: RandomNumberGenerator) -> void:
	var index := rng.randi_range(0,volumes.size()-1)
	var span := rng.randf_range(0.64,1.38)
	var volume := MeshInstance3D.new()
	volume.mesh = volumes[index]
	volume.position = at
	volume.scale = Vector3.ONE * span
	volume.rotation.y = rng.randf_range(-1.0,1.0)
	parent.add_child(volume)

	var shadow := Sprite3D.new()
	shadow.texture = shadows[index]
	shadow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	shadow.pixel_size = CELL.x*span
	shadow.modulate = Color(0.08,0.25,0.49,0.72)
	shadow.basis = Basis(Vector3.UP,volume.rotation.y)*Basis(Vector3.RIGHT,-PI*0.5)
	shadow.position = Vector3(at.x+at.y*0.35,0.12,at.z+at.y*0.17)
	parent.add_child(shadow)
