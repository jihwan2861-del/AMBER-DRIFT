extends Control

const Action := preload("res://menu_action.gd")
const FACE := Action.FACE
const INK := Action.INK
const GOLD := Action.GOLD
const BASE := Action.BG
const Console := preload("res://hangar_console.gd")
const Icons := preload("res://hangar_icons.gd")
const TABS := ["기체 선택","장착품","비행 강화","훈련·설정"]
enum Mode { MANAGE, STORY, ENDLESS }
var mode := Mode.MANAGE
var layout := Control.new()
var preview := preload("res://hangar_preview.gd").new()
var hud := preload("res://hangar_hud.gd").new()
var operations := preload("res://operations.gd").new()
var panel := Console.new()
var fleet := preload("res://hangar_fleet.gd").new()
var tabs: Array[Button] = []
var tab_marker := ColorRect.new()
var tab_motion: Tween
var active_page := 0
var aircraft_index := 0
var gear_key := "gun" # equipment under inspection: "gun" or "rack"
var gear_index := 0
var tone := AudioStreamPlayer.new()
var launch: Button
var back_button: Button

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	aircraft_index = Campaign.aircraft
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	theme = Theme.new()
	theme.default_font = FACE
	var bg := ColorRect.new()
	bg.color = BASE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layout)
	layout.hide()
	add_child(operations)
	operations.prepare.connect(_prepare)
	operations.manage_requested.connect(_open_hangar.bind(Mode.MANAGE))
	resized.connect(_resize_layout)
	_resize_layout()
	# Leave the instrument column clear even at the longest airframe's full span.
	preview.focus_mode = Control.FOCUS_NONE
	_place(preview,282,24,678,516)
	var shade := ColorRect.new()
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://hangar_glass.gdshader")
	shade.material = glass
	_place(shade,0,0,960,540)
	hud.preview = preview
	_place(hud,0,0,960,540)
	fleet.pick.connect(_select)
	panel.equip.connect(_equip)
	panel.inspect.connect(_inspect)
	panel.upgrade.connect(_buy_flight_upgrade)
	_place(panel,32,174,Console.WIDTH,276)
	_place(fleet,300,384,630,66)
	for i in TABS.size():
		var tab := Action.make(layout,"",Rect2(30+i*122,476,118,46),_switch_page.bind(i))
		tab.accessibility_name = TABS[i]
		tab.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		tab.add_theme_stylebox_override("hover",Action.style(Color("142f44")))
		tab.draw.connect(_draw_tab.bind(tab,i))
		tabs.append(tab)
	tab_marker.color = GOLD
	tab_marker.mouse_filter = MOUSE_FILTER_IGNORE
	_place(tab_marker,tabs[0].position.x,520,tabs[0].size.x,2)
	back_button = Action.make(layout,"브리핑 복귀",Rect2(534,478,176,44),_back,false,"ESC")
	launch = Action.make(layout,"전투 시작",Rect2(722,478,208,44),_launch,true,"ENTER")
	add_child(tone)
	var music := AudioStreamPlayer.new()
	var track := preload("res://audio/flight/hangar.ogg").duplicate() as AudioStreamOggVorbis
	track.loop = true
	music.stream = track
	music.volume_db = -50.0
	add_child(music)
	music.play()
	create_tween().tween_property(music,"volume_db",-9.0,0.8).set_trans(Tween.TRANS_SINE)
	preview.process_mode = Node.PROCESS_MODE_DISABLED

func _unhandled_key_input(event: InputEvent) -> void:
	# Keep Enter available for dispatch until the player starts tab navigation.
	if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		if not get_viewport().gui_get_focus_owner():
			var active: Control = layout if layout.visible else operations
			var button := active.find_prev_valid_focus() if event.shift_pressed else active.find_next_valid_focus()
			if button:
				button.grab_focus()
				get_viewport().set_input_as_handled()
		return
	if layout.visible and event.pressed and not event.echo:
		if event.physical_keycode==KEY_F11 or (event.alt_pressed and event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER]):
			panel.sync_display.call_deferred()
		elif active_page==0 and not get_viewport().gui_get_focus_owner() and event.keycode in [KEY_LEFT,KEY_RIGHT]:
			get_viewport().set_input_as_handled()
			_cycle(-1 if event.keycode==KEY_LEFT else 1)
			return
	if layout.visible and event.is_action_pressed("ui_accept") and not event.alt_pressed and not get_viewport().gui_get_focus_owner():
		get_viewport().set_input_as_handled()
		_launch()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if layout.visible:
			_back()
		elif operations.details:
			operations.present(false)
		else:
			SceneWipe.go(Campaign.TITLE)

func _prepare(story: bool) -> void:
	_open_hangar(Mode.STORY if story else Mode.ENDLESS)

func _open_hangar(next: Mode) -> void:
	mode = next
	operations.hide()
	layout.show()
	layout.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	preview.process_mode = Node.PROCESS_MODE_INHERIT
	back_button.visible = mode != Mode.MANAGE
	back_button.text = "브리핑 복귀" if mode == Mode.STORY else "작전 선택"
	launch.text = "전투 시작" if mode != Mode.MANAGE else "작전 선택"
	_switch_page(0,false)

func _back() -> void:
	preview.drag = false
	layout.hide()
	preview.inspect("")
	preview.process_mode = Node.PROCESS_MODE_DISABLED
	operations.show()
	operations.present(mode == Mode.STORY)

func _launch() -> void:
	match mode:
		Mode.STORY:
			var i := operations.selected
			if i < 0 or i > Campaign.story_cleared or i >= Campaign.MISSIONS.size(): return
			Campaign.mission = i
			SceneWipe.go(Campaign.STORY,true)
		Mode.ENDLESS:
			SceneWipe.go(Campaign.FREE_FLIGHT)
		Mode.MANAGE:
			_back()

func _resize_layout() -> void:
	var factor := minf(size.x/960.0,size.y/540.0)
	layout.size = Vector2(960,540)
	layout.scale = Vector2.ONE*factor
	layout.position = (size-layout.size*factor)*0.5
	operations.scale = layout.scale
	operations.position = layout.position

func _place(item: Control,x: float,y: float,w: float,h: float) -> void:
	layout.add_child(item)
	item.position = Vector2(x,y)
	item.size = Vector2(w,h)

func _switch_page(index: int, animate := true) -> void:
	var changed := index!=active_page
	active_page = index
	aircraft_index = Campaign.aircraft
	if changed or not animate:
		gear_key = "gun"
		gear_index = Campaign.gun
	for i in tabs.size():
		tabs[i].queue_redraw()
	if tab_motion: tab_motion.kill()
	panel.modulate.a = 1.0
	var x := tabs[index].position.x
	if animate and changed:
		tab_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tab_motion.tween_property(tab_marker,"position:x",x,0.18)
		tab_motion.parallel().tween_property(panel,"modulate:a",1.0,0.16).from(0.45)
	else:
		tab_marker.position.x = x
	_refresh()

func _cycle(direction: int) -> void:
	_select(posmod(aircraft_index+direction,Campaign.AIRCRAFT.size()))

# Owned jets are fitted on the spot; a locked one is previewed until it is bought.
func _select(index: int) -> void:
	aircraft_index = index
	if index!=Campaign.aircraft and Campaign.owns_aircraft(index):
		_equip("air",index,0)
	else:
		_refresh()

# The same rule as the fleet: owned gear is fitted on the spot, the rest is tried on first.
func _inspect(key: String, index: int) -> void:
	gear_key = key
	gear_index = index
	if index!=Campaign.get(key) and key+str(index) in Campaign.owned:
		_equip(key,index,0)
	else:
		_refresh()

func _refresh() -> void:
	var gun := Campaign.gun
	var rack := Campaign.rack
	var part := ""
	if active_page==Icons.EQUIPMENT:
		if gear_key=="gun":
			gun = gear_index
			part = "gun_heavy" if gun==1 else "gun"
		else:
			rack = gear_index
			# The standard rack is the ammunition of the store itself.
			part = "ammo" if rack==1 else "store"
	preview.fit(aircraft_index,gun,rack)
	preview.inspect(part)
	hud.refresh(aircraft_index)
	fleet.visible = active_page==Icons.AIRFRAME
	fleet.present(aircraft_index)
	panel.present(active_page,aircraft_index,gear_key,gear_index)

func _draw_tab(button: Button, index: int) -> void:
	var active := index==active_page
	var lit := active or button.is_hovered() or button.has_focus()
	var tint := INK if lit else Action.DIM
	var width := FACE.get_string_size(TABS[index],HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	var x := roundf((button.size.x-width-30)*0.5)
	Icons.draw(button,index,Vector2(x+10,22),GOLD if active else tint)
	Action.lettering(button,Vector2(x+30,28),TABS[index],16,tint)

func _equip(key: String, index: int, cost: int) -> void:
	if Campaign.equip(key,index,cost):
		tone.stream = preload("res://audio/amber/upgrade.wav")
		tone.play()
	_refresh()

func _buy_flight_upgrade(slot: int) -> void:
	if Campaign.buy_flight_upgrade(slot):
		tone.stream = preload("res://audio/amber/upgrade.wav")
		tone.play()
	_refresh()
