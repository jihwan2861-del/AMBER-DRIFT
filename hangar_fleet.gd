extends Control
## Every airframe side by side. One press fits an owned jet; a locked one is
## only previewed, and the console offers its price.
signal pick(index: int)

const Action := preload("res://menu_action.gd")
const VISUAL := preload("res://aircraft_visual.gd")
const CARD := Vector2(118,66)
const GAP := 10
const PICTURE := Rect2(7,2,104,44)
const LOCKED := Color(0.27,0.37,0.45)
var cards: Array[Button] = []
var pictures: Array[TextureRect] = []
var shown := 0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in Campaign.AIRCRAFT.size():
		var card := Action.make(self,"",Rect2(i*(CARD.x+GAP),0,CARD.x,CARD.y),pick.emit.bind(i))
		card.draw.connect(_draw_card.bind(card,i))
		cards.append(card)
		var picture := TextureRect.new()
		picture.mouse_filter = MOUSE_FILTER_IGNORE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.texture = _portrait(i)
		picture.position = PICTURE.position
		picture.size = PICTURE.size
		card.add_child(picture)
		pictures.append(picture)

func present(index: int) -> void:
	shown = index
	for i in cards.size():
		var spec: Array = Campaign.AIRCRAFT[i]
		var state := "장착 중" if i==Campaign.aircraft else ("보유" if Campaign.owns_aircraft(i) else "%d CR" % spec[2])
		cards[i].accessibility_name = "%s %s" % [spec[0],state]
		pictures[i].modulate = Color.WHITE if Campaign.owns_aircraft(i) else LOCKED
		cards[i].add_theme_stylebox_override("normal",_card_style(i==shown))
		cards[i].queue_redraw()

func _card_style(lit: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("1a3a4dd0") if lit else Color("0b1c2db8")
	box.border_color = Action.GOLD
	box.border_width_bottom = 2 if lit else 0
	return box

func _draw_card(card: Button, i: int) -> void:
	var spec: Array = Campaign.AIRCRAFT[i]
	var owned := Campaign.owns_aircraft(i)
	Action.lettering(card,Vector2(7,60),spec[0],13,Action.INK if i==shown or owned else Action.DIM)
	if i==Campaign.aircraft:
		var density := maxf(1.0,card.get_global_transform_with_canvas().x.length())
		card.draw_set_transform(Vector2(CARD.x-14,55),0,Vector2.ONE/density)
		var tick := PackedVector2Array([Vector2(-5,0),Vector2(-1.5,4),Vector2(5.5,-4.5)])
		for n in tick.size(): tick[n] *= density
		card.draw_polyline(tick,Action.GOLD,2.2*density,true)
		card.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	elif not owned:
		var price := "%d CR" % spec[2]
		var width := Action.NUM.get_string_size(price,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		Action.lettering(card,Vector2(CARD.x-7-width,60),price,13,Action.GOLD if Campaign.credits>=spec[2] else Action.DIM,Action.NUM)

# A still of the jet, nose to the right, rendered once.
func _portrait(index: int) -> ViewportTexture:
	var booth := SubViewport.new()
	booth.size = Vector2i(PICTURE.size*4)
	booth.own_world_3d = true
	booth.transparent_bg = true
	booth.msaa_3d = Viewport.MSAA_4X
	booth.gui_disable_input = true
	booth.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(booth)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("#b4c6d8")
	air.environment.ambient_light_energy = 1.1
	booth.add_child(air)
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-55,-30,0)
	lamp.light_color = Color("#ffe6c8")
	lamp.light_energy = 1.8
	booth.add_child(lamp)
	var jet := VISUAL.new()
	jet.rotation.y = -PI*0.5+0.3
	booth.add_child(jet)
	# Fit only after the portrait has joined its viewport's 3D world.
	jet.fit(index,0,0)
	var camera := Camera3D.new()
	booth.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 5.6
	camera.position = Vector3(0,12,14)
	camera.look_at(Vector3(0,0.25,0))
	camera.current = true
	return booth.get_texture()
