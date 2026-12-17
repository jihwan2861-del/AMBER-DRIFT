extends CanvasLayer

const FILE := "user://flight_tuning.cfg"
const MINT := Color("83fff5")
const MUTED := Color("98b7ca")
const GOLD := Color("ffcd78")
# Target, property, caption, range, step, display multiplier, unit, hint
const ROWS := [
	[0,"steering_decay","마우스 복귀",2,12,0.1,1,"","높을수록 마우스를 멈춘 뒤 남는 회전 입력이 빨리 사라집니다."],
	[1,"turn_rate","마우스 선회",0.4,2,0.05,1,"","마우스를 좌우로 움직일 때의 최대 선회 속도입니다."],
	[1,"mouse_pitch_degrees","마우스 상하",10,45,1,1,"°","마우스를 위아래로 움직일 때의 최대 기수 각도입니다."],
	[1,"rotation_response_seconds","회전 반응 시간",0.05,0.4,0.01,1000," ms","짧을수록 기수가 입력과 방향 전환에 빠르게 반응합니다."],
	[1,"strafe_response_seconds","A / D 반응 시간",0.05,0.5,0.01,1000," ms","짧을수록 좌우 이동을 빠르게 시작하고 멈춥니다."],
	[1,"keyboard_pitch_degrees","W / S 상하",5,45,1,1,"°","키를 누르고 있을 때 기수를 들거나 내리는 각도입니다."],
	[1,"bank_turn_degrees","Q / E 선회",0,80,1,1,"°/s","기체를 기울여 선회할 때의 최대 회전 속도입니다."],
	[1,"wheel_degrees_per_tick","휠 한 칸",5,40,1,1,"°","한 칸의 회전량이 클수록 적은 휠 입력으로 루프에 진입합니다."],
	[2,"loop_tracking","휠 기동 추적 보정",0,1,0.05,100,"%","높을수록 급기동 중 카메라가 기체 위치를 더 밀착해 따라갑니다."],
	[2,"chase_pitch_follow","기수 상하 추적",0.15,1,0.05,100,"%","낮추면 상승과 하강 중 수평선의 움직임이 작아집니다."],
	[2,"surge_distance","고속 후퇴 거리",0,8,0.1,1," m","속도가 높을 때 카메라가 뒤로 물러나는 거리입니다."],
	[2,"lunge_distance","가속 순간 후퇴",0,8,0.1,1," m","가속하는 동안에만 추가로 물러나는 거리입니다."],
	[2,"rush_fov","고속 시야각 증가",0,12,0.5,1,"°","높을수록 가속할 때 주변 시야가 넓어집니다."],
	[0,"smear_amount","가장자리 흐림",0,1,0.05,100,"%","고속 비행 중 화면 가장자리의 흐림 효과입니다."],
	[1,"boost_kick","부스터 기체 진동",0,1,0.05,100,"%","부스터가 작동하는 동안 기체가 계속 떨립니다. 0%에서 꺼집니다."],
	[2,"hit_scale","피격 진동",0,1,0.05,100,"%","피격 시 카메라 흔들림을 조절합니다. 0%에서 꺼집니다."]
]
var game
var targets: Array
var original := {}
var custom := {}
var use_b := false
var panel := Control.new()
var layout := Control.new()
var hint: Label
var badge: Label
var toast: Label
var sliders := []
var values := []
var timer := 0.0
var from_pause := false
var snapshot := {}
var previous_b := false

func _ready() -> void:
	layer = 65
	process_mode = Node.PROCESS_MODE_ALWAYS
	targets = [game,game.get_node("View/Aircraft"),game.get_node("View/Camera")]
	for r in ROWS: original[r[1]] = targets[r[0]].get(r[1])
	custom = _recommended()
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		for r in ROWS:
			var v = cfg.get_value("B",r[1],custom[r[1]])
			if (v is float or v is int) and is_finite(v):
				custom[r[1]] = clampf(v,r[3],r[4])
		use_b = cfg.get_value("mode","custom",false) == true
		_apply()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.theme = game.pause_menu.layout.get_parent().theme.duplicate()
	panel.theme.default_font = preload("res://art/fonts/Pretendard-Bold.otf")
	layout.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var shade := ColorRect.new()
	shade.color = Color("020c19c9")
	panel.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(layout)
	panel.resized.connect(_fit)
	_fit()
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel",game.pause_menu._style(Color("041523fa"),Color("366779")))
	_put(frame,28,30,904,480)
	_label("FLIGHT   /   조작감 튜닝",54,42,450,23,MINT)
	badge = _label("",550,42,354,16,GOLD)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("01    조종 반응",54,88,380,16,MINT)
	_label("02    카메라와 속도감",504,88,380,16,MINT)
	for i in ROWS.size(): _row(i)
	hint = _label("",54,397,850,14,MUTED)
	_button("원본 복사",54,112,_preset.bind(false))
	_button("추천값",176,100,_preset.bind(true))
	_button("취소   Esc",462,114,_cancel)
	_button("시험 비행   F6",586,150,_test)
	_button("B 저장 후 비행",746,158,_save)
	panel.hide()
	toast = Label.new()
	toast.theme = panel.theme
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_stylebox_override("normal",game.pause_menu._style(Color("041523e0"),MINT))
	add_child(toast)
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.position = Vector2(-140,78)
	toast.size = Vector2(280,36)
	toast.hide()

func _recommended() -> Dictionary:
	var data := original.duplicate()
	data.merge({"steering_decay":7.5,"loop_tracking":0.7,"surge_distance":1.8,
		"lunge_distance":2.0,"rush_fov":4.0,"smear_amount":0.5,"boost_kick":0.25,"hit_scale":0.6},true)
	return data

func _fit() -> void:
	var scale_factor := minf(panel.size.x/960.0,panel.size.y/540.0)
	layout.scale = Vector2.ONE * scale_factor
	layout.position = (panel.size - Vector2(960,540)*scale_factor)*0.5

func _put(node: Control,x:int,y:int,w:int,h:int) -> void:
	layout.add_child(node)
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)

func _label(s:String,x:int,y:int,w:int,pt:int,color:Color) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_color_override("font_color",color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_put(l,x,y,w,34)
	preload("res://menu_action.gd").sharp_text(l,pt)
	return l

func _button(s:String,x:int,w:int,action:Callable) -> void:
	var b := Button.new()
	b.text = s
	b.pressed.connect(action)
	_put(b,x,448,w,40)
	preload("res://menu_action.gd").sharp_text(b,15)

func _row(i:int) -> void:
	var r: Array = ROWS[i]
	var x := 54 if i < 8 else 504
	var y := 122 + (i%8)*34
	_label(r[2],x,y,150,15,Color("dfeff7"))
	var slider := HSlider.new()
	slider.min_value = r[3]
	slider.max_value = r[4]
	slider.step = r[5]
	slider.scrollable = false
	for key in ["slider","grabber_area","grabber_area_highlight"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("244556") if key == "slider" else MINT
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		slider.add_theme_stylebox_override(key,style)
	_put(slider,x+152,y+3,170,28)
	slider.value_changed.connect(_change.bind(i))
	slider.mouse_entered.connect(_describe.bind(i))
	slider.focus_entered.connect(_describe.bind(i))
	sliders.append(slider)
	var number := _label("",x+325,y,75,14,GOLD)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	values.append(number)

func _describe(i:int) -> void:
	hint.text = ROWS[i][8] + "    원본  " + _format(i,original[ROWS[i][1]])

func _format(i:int,v:float) -> String:
	var shown: float = v*ROWS[i][6]
	var number := str(roundi(shown)) if is_equal_approx(shown,roundf(shown)) else String.num(shown,2)
	return number + ROWS[i][7]

func _change(v:float,i:int) -> void:
	custom[ROWS[i][1]] = v
	values[i].text = _format(i,v)
	_describe(i)

func _preset(recommended:bool) -> void:
	custom = _recommended() if recommended else original.duplicate()
	_refresh()

func _refresh() -> void:
	for i in ROWS.size():
		var v:float = custom[ROWS[i][1]]
		sliders[i].set_value_no_signal(v)
		values[i].text = _format(i,v)
	hint.text = "시험 비행은 이번 출격에만 적용됩니다. 비행 중 F7로 원본과 조정값을 전환하세요."

func editing() -> bool:
	return panel.visible

func open(paused := false) -> void:
	if editing(): return
	from_pause = paused
	snapshot = custom.duplicate()
	previous_b = use_b
	game._capture_mouse(false)
	get_tree().paused = true
	toast.hide()
	panel.show()
	badge.text = "B 편집     /     현재 비행   " + ("B 조정값" if use_b else "A 원본")
	_refresh()

func _apply() -> void:
	var data := custom if use_b else original
	for r in ROWS: targets[r[0]].set(r[1],data[r[1]])

func _save() -> void:
	var cfg := ConfigFile.new()
	for key in custom: cfg.set_value("B",key,custom[key])
	cfg.set_value("mode","custom",custom != original)
	if cfg.save(FILE) != OK:
		hint.text = "저장하지 못했습니다. 저장 공간을 확인해 주세요."
		return
	_test()

func _cancel() -> void:
	custom = snapshot
	use_b = previous_b
	panel.hide()
	if from_pause: game.pause_menu.open()
	else:
		get_tree().paused = false
		game._capture_mouse(true)

func _test() -> void:
	panel.hide()
	get_tree().paused = false
	game._capture_mouse(true)
	use_b = true
	_switch()

func compare() -> void:
	use_b = not use_b
	_switch()

func _switch() -> void:
	_apply()
	toast.text = ("B   조정값" if use_b else "A   원본") + "     /     F7 전환"
	timer = 1.5
	toast.show()

func _process(delta:float) -> void:
	if toast.visible:
		timer -= delta
		if timer <= 0: toast.hide()

func _input(event:InputEvent) -> void:
	if not editing() or not event is InputEventKey or not event.pressed or event.echo: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()
	elif event.physical_keycode == KEY_F6:
		get_viewport().set_input_as_handled()
		_test()
