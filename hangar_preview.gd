extends TextureRect

signal turned
const VISUAL := preload("res://aircraft_visual.gd")
var viewport := SubViewport.new()
var turntable := Node3D.new()
var aircraft := VISUAL.new()
var camera := Camera3D.new()
var zoom: Tween
var approach: Tween
var span := 10.7 # bay width that fits the whole airframe
var closeup := 0.0 # 0 the whole jet, 1 the inspected store
var close_span := 3.0
var spot := Vector3.ZERO # the inspected store, in the airframe's space
var inspected := ""
var drag := false
var gear_parts: Array[Node3D] = []
var strut_paint: StandardMaterial3D
var tire_paint: StandardMaterial3D

func _ready() -> void:
	# The menu uses a scaled 960x540 coordinate system. Render the bay at
	# display resolution while retaining the same logical drag distances.
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	viewport.gui_disable_input = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	texture = viewport.get_texture()
	set_notify_transform(true)
	resized.connect(_sync_resolution)
	visibility_changed.connect(_sync_resolution)
	_sync_resolution()
	var bay := Node3D.new()
	viewport.add_child(bay)
	var atmosphere := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#101b29")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#9aafc4")
	environment.ambient_light_energy = 0.65
	atmosphere.environment = environment
	bay.add_child(atmosphere)

	var concrete := _material(Color("#26364b"))
	var metal := _material(Color("#152436"))
	var stripe := _material(Color("#d7863a"))
	var lamp := _material(Color("#ffd79f"),true)
	var frost := _material(Color("#8ec8e8"),true)
	_block(bay,Vector3(0,-1.14,0),Vector3(28,0.3,29),concrete)
	_block(bay,Vector3(0,-0.3,-9),Vector3(28,3.7,0.7),metal)
	_block(bay,Vector3(0,6.3,-9),Vector3(28,3.8,0.7),metal)
	var window := _material(Color("#ffb179"),true)
	var sky_glint := _material(Color("#b47680"),true)
	for i in 7:
		var x := (i-3)*3.6
		_block(bay,Vector3(x,3.05,-9.06),Vector3(3.45,2.3,0.22),window)
		_block(bay,Vector3(x,3.56,-8.91),Vector3(3.42,1.23,0.1),sky_glint)
		_block(bay,Vector3(x,3.05,-8.86),Vector3(0.14,2.25,0.24),metal)
		_block(bay,Vector3(x,3.05,-8.86),Vector3(3.45,0.13,0.24),metal)
	for side: float in [-1.0,1.0]:
		_block(bay,Vector3(side*10.9,1,-3),Vector3(0.8,7,17),metal)
		_block(bay,Vector3(side*6.3,-0.975,0),Vector3(0.12,0.02,13),stripe)
		_block(bay,Vector3(side*10.2,1.6,-8.4),Vector3(0.4,5.4,0.18),frost)
		for i in 10:
			var dash := _block(bay,Vector3(side*4.8,-0.965,float(i)*1.25-5.5),Vector3(0.2,0.02,0.64),stripe)
			dash.rotation.y = side*0.42
	for i in 9:
		var x := (i-4)*2.5
		_block(bay,Vector3(x,1.3,-8.52),Vector3(0.38,9,0.52),concrete)
		_block(bay,Vector3(x,3.2,-8.15),Vector3(0.72,0.16,0.12),lamp)
		_block(bay,Vector3(x,5.3,-2.8),Vector3(0.29,0.35,12.0),metal)
	var flag := _material(Color("#853f29"),true)
	_block(bay,Vector3(5.4,3.0,-8.03),Vector3(3.4,3.9,0.06),flag)
	for i in 3:
		var mark := _block(bay,Vector3(5.1+i*0.35,3.24,-7.98),Vector3(0.19,1.5,0.025),lamp)
		mark.rotation.z = -0.61
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-24,0)
	sun.light_color = Color("#ffdab3")
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_opacity = 0.70
	bay.add_child(sun)

	var platform := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 4.55
	disc.bottom_radius = 4.61
	disc.height = 0.22
	disc.radial_segments = 48
	platform.mesh = disc
	platform.material_override = metal
	platform.position.y = -0.86
	bay.add_child(platform)
	for i in 42:
		var angle := TAU*i/42.0
		var rim := _block(bay,Vector3(cos(angle)*4.48,-0.735,sin(angle)*4.48),Vector3(0.095,0.015,0.57),stripe)
		rim.rotation.y = -angle
	bay.add_child(turntable)
	strut_paint = concrete
	tire_paint = _material(Color("#151a22"))
	aircraft.refitted.connect(_place_gear)
	turntable.add_child(aircraft)
	aircraft.position.y = 0.13
	if aircraft.fitted.x >= 0: _place_gear()
	bay.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# Keep shadow texels on the platform and back wall of this small bay.
	camera.far = 32.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.current = true
	turntable.rotation.y = -2.40
	_frame()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
		_sync_resolution()

func _sync_resolution() -> void:
	if not is_visible_in_tree() or size.x<=0 or size.y<=0: return
	var density := clampf(get_global_transform_with_canvas().x.length(),2.0,4.0)
	var pixels := Vector2i((size*density).round())
	if viewport.size == pixels: return
	viewport.msaa_3d = Viewport.MSAA_4X if density<=3.0 else Viewport.MSAA_2X
	viewport.size = pixels

func fit(airframe: int, gun: int, rack: int) -> void:
	var swapped := aircraft.fitted.x!=airframe
	aircraft.fit(airframe,gun,rack)
	if not swapped: return
	_park()
	if zoom: zoom.kill()
	zoom = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	zoom.tween_property(self,"span",_reach()*2.0*1.08,0.35)

# Belly clear of the deck: the imported hulls hang to different depths.
func _park() -> void:
	var lowest := 0.0
	var home := aircraft.global_transform.affine_inverse()
	for part: MeshInstance3D in aircraft.find_children("*","MeshInstance3D",true,false):
		lowest = minf(lowest,(home*part.global_transform*part.get_aabb()).position.y)
	aircraft.position.y = maxf(0.13,-0.45-lowest)
	_place_gear()

# Move in on a store of the fitted loadout, or back out to the whole jet with "".
func inspect(part: String) -> void:
	if part == inspected: return
	var entering := inspected.is_empty()
	inspected = part
	if approach: approach.kill()
	approach = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if part.is_empty():
		approach.tween_property(self,"closeup",0.0,0.6)
		return
	# [mount, width of view, turntable angle that shows it past its neighbours]
	var view: Array = {
		"gun":[aircraft.cannon_mount(1.0,false),2.9,-2.55],
		"gun_heavy":[aircraft.cannon_mount(1.0,true),3.1,-2.55],
		"store":[aircraft.secondary_mount(1.0),3.1,-2.75],
		"ammo":[aircraft.rack_mount(1.0),2.5,-2.3],
	}[part]
	if entering and closeup < 0.01:
		spot = view[0]
		close_span = view[1]
	approach.tween_property(self,"spot",view[0],0.6)
	approach.tween_property(self,"close_span",view[1],0.6)
	approach.tween_property(self,"closeup",1.0,0.75)
	var turn := angle_difference(turntable.rotation.y,view[2])
	approach.tween_property(turntable,"rotation:y",turntable.rotation.y+turn,0.75)

func _frame() -> void:
	var target := turntable.transform*(aircraft.position+spot)
	camera.position = Vector3(2,2.1,13.4).lerp(target+Vector3(0.9,0.5,10.0),closeup)
	camera.look_at(Vector3(0,0.35,0).lerp(target,closeup))
	camera.size = lerpf(span,close_span,closeup)
	# The whole jet sits above the fleet strip.
	camera.v_offset = lerpf(-0.35,0.0,closeup)

# Farthest the hull extends from the turntable's axis, so any airframe fills the bay
# and still clears the instrument column at full turn.
func _reach() -> float:
	var reach := 3.0
	var home := turntable.global_transform.affine_inverse()
	for part: MeshInstance3D in aircraft.get_child(0).find_children("*","MeshInstance3D",true,false):
		var box := home*part.global_transform*part.get_aabb()
		for value: float in [box.position.x,box.position.z,box.end.x,box.end.z]:
			reach = maxf(reach,absf(value))
	return reach

# Wheels under whichever airframe is fitted: a strut from each gear point down to the deck.
func _place_gear() -> void:
	for part in gear_parts:
		part.queue_free()
	gear_parts.clear()
	var hub := -0.53
	for point: Vector3 in aircraft.gear():
		var top := point.y+aircraft.position.y
		gear_parts.append(_block(turntable,Vector3(point.x,(top+hub)*0.5,point.z),Vector3(0.1,maxf(0.05,top-hub),0.1),strut_paint))
		var wheel := MeshInstance3D.new()
		var wheel_mesh := CylinderMesh.new()
		wheel_mesh.top_radius = 0.21
		wheel_mesh.bottom_radius = 0.21
		wheel_mesh.height = 0.14
		wheel_mesh.radial_segments = 10
		wheel.mesh = wheel_mesh
		wheel.material_override = tire_paint
		wheel.rotation.z = PI*0.5
		wheel.position = Vector3(point.x,hub,point.z)
		turntable.add_child(wheel)
		gear_parts.append(wheel)

func _process(delta: float) -> void:
	if not drag and inspected.is_empty():
		turntable.rotate_y(delta*0.13)
	_frame()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		drag = event.pressed
		# A drag takes over from the turn toward a store; the camera still arrives.
		if drag and approach and approach.is_running() and not inspected.is_empty():
			approach.kill()
			approach = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			approach.tween_property(self,"closeup",1.0,0.4)
		accept_event()
	elif event is InputEventMouseMotion and drag:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			drag = false
			return
		turntable.rotate_y(event.relative.x*0.012)
		turned.emit()
		accept_event()

func _material(color: Color, luminous := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.85
	if luminous: paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return paint

func _block(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var block := MeshInstance3D.new()
	block.mesh = mesh
	block.position = at
	block.material_override = material
	parent.add_child(block)
	return block
