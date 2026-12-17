extends MeshInstance3D

const ATLAS := preload("res://fleet/fleet-concept.png")
var heights := PackedFloat32Array()
var cells := 0
var span := 0.0
var keel := 0.0

# atlas: a 2x2 sheet of top-down art, nose up; fleet-concept.png unless given.
func build(slot: int, width: float, thickness: float, paint: StandardMaterial3D, atlas: Texture2D = null) -> void:
	var sheet: Texture2D = atlas if atlas else ATLAS
	var image := sheet.get_image()
	var half := image.get_width() / 2
	var origin := Vector2i((slot % 2) * half, (slot / 2) * half)
	var tile := image.get_region(Rect2i(origin, Vector2i(half, half)))
	var bounds := tile.get_used_rect()
	tile = tile.get_region(bounds)
	var texture := ImageTexture.create_from_image(tile)
	var flagship := slot == 0 and sheet == ATLAS
	cells = 80 if flagship else 40
	span = width
	keel = -thickness * 0.28
	var depth := span * tile.get_height() / tile.get_width()
	var shape := tile.duplicate() as Image
	shape.resize(cells, cells, Image.INTERPOLATE_BILINEAR)
	heights.resize(cells * cells)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if flagship: surface.set_smooth_group(-1)
	for z in cells:
		for x in cells:
			var pixel := shape.get_pixel(x,z)
			if pixel.a < 0.55: continue
			var u := (x + 0.5) / cells
			var v := (z + 0.5) / cells
			var spine := maxf(0, 1.0 - absf(u - 0.5) * 4.4)
			var crown := spine * sin(PI*v)
			var h := thickness * (0.16 + snappedf(crown * 0.75 + pixel.get_luminance()*0.16, 0.08))
			heights[z*cells+x] = h
	# Each column shares its top artwork with the atlas. Expose walls only at steps.
	for z in cells:
		for x in cells:
			var h := heights[z*cells+x]
			if h <= 0: continue
			var corners := [Vector2i(x,z),Vector2i(x+1,z),Vector2i(x+1,z+1),Vector2i(x,z+1)]
			var top := PackedVector3Array()
			var uv := PackedVector2Array()
			for corner: Vector2i in corners:
				var p := Vector2(corner)/cells
				uv.append(p)
				top.append(Vector3((p.x-0.5)*span,h,(p.y-0.5)*depth))
			_quad(surface,top,uv,1.0)
			var base := top.duplicate()
			for j in 4: base[j].y = keel
			# The lit hull needs outward-facing normals on the keel and walls.
			_quad(surface,base,uv,0.72 if flagship else 0.48,flagship)
			for j in 4:
				var neighbor := Vector2i(x,z) + [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][j] as Vector2i
				var low := 0.0
				if Rect2i(0,0,cells,cells).has_point(neighbor):
					low = heights[neighbor.y*cells+neighbor.x]
				if low >= h: continue
				if low == 0: low = keel
				var k := (j+1)%4
				var a := top[j]
				var b := top[k]
				var sample_uv := (uv[0]+uv[2])*0.5
				var wall := PackedVector3Array([a,b,Vector3(b.x,low,b.z),Vector3(a.x,low,a.z)])
				var wall_uv := PackedVector2Array([sample_uv,sample_uv,sample_uv,sample_uv])
				_quad(surface,wall,wall_uv,0.90 if flagship else 0.65,flagship)
	if flagship: surface.generate_normals()
	mesh = surface.commit()
	paint.albedo_texture = texture
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if flagship else BaseMaterial3D.SHADING_MODE_UNSHADED
	if flagship: paint.roughness = 0.56
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material_override = paint
	layers = 2

func _quad(surface: SurfaceTool, points: PackedVector3Array, uv: PackedVector2Array, shade: float, reverse := false) -> void:
	var indices := [0,2,1,0,3,2] if reverse else [0,1,2,0,2,3]
	for i in indices:
		surface.set_color(Color(shade,shade,shade))
		surface.set_uv(uv[i])
		surface.add_vertex(points[i])

func contains_point(point: Vector3) -> bool:
	var depth := mesh.get_aabb().size.z
	var x := floori((point.x/span + 0.5)*cells)
	var z := floori((point.z/depth + 0.5)*cells)
	if not Rect2i(0,0,cells,cells).has_point(Vector2i(x,z)): return false
	var h := heights[z*cells+x]
	return h > 0 and point.y >= keel-0.4 and point.y <= h+0.4
