extends TextureRect
## Wireframes of the game's own aircraft, laid over the 960 x 540 briefing map.
## Positions and sizes are in the map's pixels. The markers are asked for anew every frame: clear(),
## then put(). "subject", the large one beside the map, stays until it is put elsewhere or hidden.
const PLAYER := ["kestrel","merlin","peregrine","gyrfalcon","shrike"]
const BOARD := Vector2(960,540)
const TILT := 0.547 # how far the map leans back: its depth is drawn at 0.52, the sine of this
var viewport := SubViewport.new()
var density := 2.0
var models: Dictionary[String,MeshInstance3D] = {}
static var meshes := {}

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	size = BOARD
	# A transparent viewport's edges come already multiplied by their alpha.
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = blend
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	texture = viewport.get_texture()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = BOARD.y
	camera.position = Vector3(BOARD.x*0.5,-BOARD.y*0.5,600)
	camera.far = 1200.0
	viewport.add_child(camera)
	visibility_changed.connect(_fit)
	set_notify_transform(true)
	_fit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready(): _fit()

func _fit() -> void:
	if not is_visible_in_tree(): return
	density = clampf(get_global_transform_with_canvas().x.length(),1.0,4.0)
	var pixels := Vector2i((BOARD*density).round())
	if viewport.size == pixels: return
	viewport.msaa_3d = Viewport.MSAA_4X if density <= 3.0 else Viewport.MSAA_2X
	viewport.size = pixels

func clear() -> void:
	for slot: String in models:
		if slot != "subject": models[slot].hide()

func hide_model(slot: String) -> void:
	if models.has(slot): models[slot].hide()

# Lying on the map with its nose along a direction on screen. Small ones read better seen from
# further above than the map is.
static func heading(dir: Vector2, bank := 0.0, tilt := TILT) -> Basis:
	var ground := Vector2(dir.x,dir.y/sin(tilt))
	return Basis(Vector3.RIGHT,tilt)*Basis(Vector3.UP,atan2(-ground.x,-ground.y))*Basis(Vector3.BACK,bank)

# slot: a name for this one on the board. small: only the outline and the main edges, for markers.
func put(slot: String, title: String, at: Vector2, span: float, pose: Basis, tint: Color, small := true, reveal := 1.0) -> void:
	var model: MeshInstance3D = models.get(slot)
	if model == null:
		model = MeshInstance3D.new()
		viewport.add_child(model)
		models[slot] = model
		for part in 2:
			var paint := ShaderMaterial.new()
			paint.shader = preload("res://wire_skin.gdshader") if part == 0 else preload("res://wire.gdshader")
			model.set_meta("paint%d" % part,paint)
	var path := "res://art/wire/%s.res" % title
	if not meshes.has(path): meshes[path] = load(path)
	if model.mesh != meshes[path]:
		model.mesh = meshes[path]
		for part in 2: model.set_surface_override_material(part,model.get_meta("paint%d" % part))
	# Nearer rows of the map stand in front of those behind.
	model.transform = Transform3D(pose.scaled(Vector3.ONE*span),Vector3(at.x,-at.y,at.y*0.4))
	for part in 2:
		var paint: ShaderMaterial = model.get_meta("paint%d" % part)
		paint.set_shader_parameter("tint",tint)
		paint.set_shader_parameter("reveal",reveal)
	var edges: ShaderMaterial = model.get_meta("paint1")
	edges.set_shader_parameter("width",maxf(0.9 if small else 0.8,1.0/density))
	edges.set_shader_parameter("plain",0.11 if small else 0.0)
	edges.set_shader_parameter("depth",span*0.5)
	edges.set_shader_parameter("middle",at.y*0.4-600.0)
	model.visible = reveal > 0.0
