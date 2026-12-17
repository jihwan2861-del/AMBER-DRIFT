extends CanvasLayer
# Esc in flight: pauses the tree and offers resume / restart / leave plus volume and
# mouse sensitivity. Runs while paused; the flight scene stays frozen underneath.

const Overlay := preload("res://flight_overlay.gd")
const DENSITY := 2.0

var game: Control
var layout := Control.new()
var volume_value: Label
var sensitivity_value: Label
var display_value: Label
var pixel_value: Label
var first_button: Button

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = _theme()
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.01,0.04,0.07,0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	layout.theme = _overlay_theme()
	root.add_child(layout)
	layout.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR # smooth text at any window size
	root.resized.connect(_fit.bind(root))
	_fit(root)
	layout.draw.connect(_draw_backdrop)
	_label("FLIGHT  /  HOLD",196,121,250,20,14,Overlay.AQUA,true)
	_label("일시정지",196,144,280,40,29)
	var mode := _label(_mode_name(),480,145,284,40,18)
	mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("01    /    FLIGHT",196,206,240,20,14,Overlay.MUTED,true)
	_label("02    /    SETTINGS",506,206,240,20,14,Overlay.MUTED,true)
	var y := 234
	for entry in _entries():
		var button := Button.new()
		button.text = entry[0]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size",32)
		button.pressed.connect(entry[1])
		_place(button,196,y,256,39)
		if first_button == null: first_button = button
		if entry[1] == resume or entry[1] == _tune:
			var key := _label("ESC" if entry[1] == resume else "F6",374,y,64,39,15,Overlay.AQUA,true)
			key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 46
		if entry.size() > 2:
			_label(entry[2],204,y-6,270,16,11,Overlay.MUTED)
			y += 12
	volume_value = _setting_row("음량",234,_nudge_volume)
	sensitivity_value = _setting_row("마우스 감도",280,_nudge_sensitivity)
	display_value = _setting_row("화면 모드",326,_toggle_display)
	pixel_value = _setting_row("그래픽 품질",372,_cycle_pixel_effect)
	_refresh_values()
	hide()

func _draw_backdrop() -> void:
	layout.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*DENSITY)
	Overlay.plate(layout,100,456,Overlay.AQUA)
	Overlay.rule(layout,194)
	layout.draw_line(Vector2(481,214),Vector2(471,413),Color(Overlay.INK,0.17),1,true)

func _label(value: String,x: int,y: int,w: int,h: int,px: int,tint := Overlay.INK,latin := false) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font",Overlay.LATIN if latin else Overlay.FACE)
	label.add_theme_font_size_override("font_size",roundi(px*DENSITY))
	label.add_theme_color_override("font_color",tint)
	_place(label,x,y,w,h)
	return label

func _fit(root: Control) -> void:
	var factor := minf(root.size.x/960.0,root.size.y/540.0)/DENSITY
	layout.size = Vector2(960,540)*DENSITY
	layout.scale = Vector2.ONE*factor
	layout.position = (root.size-layout.size*factor)*0.5

func _place(item: Control,x: float,y: float,w: float,h: float) -> void:
	layout.add_child(item)
	item.position = Vector2(x,y)*DENSITY
	item.size = Vector2(w,h)*DENSITY

func _mode_name() -> String:
	if game.story_mode: return Campaign.MISSIONS[Campaign.mission][0]
	if game.training: return "비행 훈련"
	if game.boss_practice: return "보스 패턴 연습"
	return "무한 모드"

# [label, action, optional note under the button]
func _entries() -> Array:
	var list := [["계속 비행",resume]]
	list.append(["조작감 튜닝",_tune])
	if game.training:
		list.append(["처음부터 다시",_restart])
		list.append(["훈련 건너뛰기",_leave])
	elif game.boss_practice or game.story_mode:
		list.append(["다시 시작",_restart])
		list.append(["작전 선택으로",_leave])
	else:
		list.append(["다시 시작",_restart,"지금까지의 격추·보상을 정산하고 새로 출격해요"])
		list.append(["작전 선택으로",_leave,"지금까지의 격추·보상을 정산해요"])
	return list

func _tune() -> void:
	hide()
	game.tuner.open(true)

func _setting_row(caption: String,y: int,nudge: Callable) -> Label:
	_label(caption,506,y,108,39,15)
	for direction in [-1,1]:
		var arrow := Button.new()
		arrow.text = "‹" if direction < 0 else "›"
		arrow.add_theme_font_size_override("font_size",46)
		arrow.pressed.connect(nudge.bind(direction))
		_place(arrow,614 if direction < 0 else 732,y,32,39)
	var value := _label("",646,y,86,39,15,Overlay.AQUA)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return value

func _nudge_volume(direction: int) -> void:
	Campaign.volume = clampi(Campaign.volume+5*direction,0,100)
	Campaign.save_settings()
	_refresh_values()

func _nudge_sensitivity(direction: int) -> void:
	Campaign.sensitivity = clampf(Campaign.sensitivity+0.1*direction,0.25,3.0)
	Campaign.save_settings()
	game.mouse_sensitivity = Campaign.sensitivity
	_refresh_values()

func _toggle_display(_direction: int) -> void:
	Campaign.set_fullscreen(not Campaign.fullscreen)
	_refresh_values()

func _cycle_pixel_effect(direction: int) -> void:
	Campaign.set_pixel_effect(Campaign.pixel_effect+direction)
	_refresh_values()

func _refresh_values() -> void:
	volume_value.text = "%d%%" % Campaign.volume
	sensitivity_value.text = "%.2f" % Campaign.sensitivity
	display_value.text = Campaign.display_text()
	pixel_value.text = Campaign.pixel_effect_text()

func open() -> void:
	if visible or SceneWipe.busy: return
	show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	first_button.grab_focus()

func resume() -> void:
	if not visible: return
	hide()
	get_tree().paused = false
	game._capture_mouse(true)

func _restart() -> void:
	hide()
	get_tree().paused = false
	game.restart_from_pause()

func _leave() -> void:
	hide()
	get_tree().paused = false
	game.leave_from_pause()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		resume()

func _overlay_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = Overlay.FACE
	for state in ["normal","hover","focus","pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(Overlay.AQUA,0.045 if state == "normal" else 0.16)
		box.border_width_left = 0 if state == "normal" else 5
		box.border_color = Overlay.AQUA
		box.content_margin_left = 18
		box.content_margin_right = 18
		theme.set_stylebox(state,"Button",box)
	for key in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
		theme.set_color(key,"Button",Overlay.INK)
	return theme

func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = preload("res://ui_palette.gd").make_font()
	for type in ["Button","Label"]:
		theme.set_color("font_color",type,Overlay.AQUA)
		theme.set_color("font_hover_color",type,Color.WHITE)
		theme.set_color("font_focus_color",type,Color.WHITE)
		if type == "Label": continue
		theme.set_stylebox("normal",type,_style(Color("082532"),Color("246777")))
		theme.set_stylebox("hover",type,_style(Color("104453"),Overlay.AQUA))
		theme.set_stylebox("focus",type,_style(Color("104453"),Overlay.AQUA))
		theme.set_stylebox("pressed",type,_style(Color("246777"),Overlay.AQUA))
	return theme

func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.content_margin_left = 12
	box.content_margin_right = 12
	return box
