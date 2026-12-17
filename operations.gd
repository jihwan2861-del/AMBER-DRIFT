extends Control
## The board owns the tentative selection. Only dispatch commits it to Campaign.
signal prepare(story: bool)
signal manage_requested
const Action := preload("res://menu_action.gd")
const FACE := Action.FACE
const NUM := Action.NUM
const GOLD := Action.GOLD
const INK := Action.INK
const DIM := Action.DIM
const SKY := Action.SKY
const BG := Action.BG
const RULE := Action.RULE
var selected := 0
var details := false
var map := preload("res://operation_map.gd").new()
var briefing := preload("res://briefing.gd").new()
var page: Control
var playback: Button

func _ready() -> void:
	name = "Operations"
	size = Vector2(960,540)
	oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	add_child(map)
	add_child(briefing)
	briefing.hide()
	briefing.playback_changed.connect(_playback_changed)
	_action("작전 선택",Rect2(30,478,154,44),present.bind(false),false,"ESC",briefing)
	playback = _action("건너뛰기",Rect2(390,478,180,44),briefing.toggle,false,"SPACE",briefing)
	_action("격납고로",Rect2(722,478,208,44),prepare.emit.bind(true),true,"ENTER",briefing)
	selected = mini(Campaign.story_cleared,Campaign.MISSIONS.size()-1)
	present(false)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),BG)

func _chrome() -> void:
	for y in [60,462]:
		page.draw_line(Vector2(30,y),Vector2(930,y),RULE)
	for i in 3:
		var a := Vector2(32+i*7,39)
		page.draw_line(a,a+Vector2(7,-17),GOLD,4,true)
	var count := Campaign.MISSIONS.size()
	for i in count:
		page.draw_rect(Rect2(930-(count-i)*19,29,15,5),GOLD if i<Campaign.story_cleared else RULE)
	page.draw_line(Vector2(334,86),Vector2(334,434),RULE)

func _label(value: String, at: Vector2, pixels: int, tint := INK, face: Font = FACE) -> Label:
	var item := Label.new()
	item.text = value
	item.position = at
	item.mouse_filter = MOUSE_FILTER_IGNORE
	item.add_theme_font_override("font",face)
	Action.sharp_text(item,pixels)
	item.add_theme_color_override("font_color",tint)
	item.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	page.add_child(item)
	return item

func _action(value: String, rect: Rect2, action: Callable, primary := false, key := "", parent: Control = page) -> Button:
	var button := Action.make(parent,value,rect,action,primary,key)
	if parent==briefing:
		for state in ["normal","hover","pressed","focus","disabled"]:
			var box := button.get_theme_stylebox(state)
			var empty := StyleBoxEmpty.new()
			empty.content_margin_right = box.content_margin_right
			button.add_theme_stylebox_override(state,empty)
		button.add_theme_color_override("font_color",GOLD if primary else INK)
		for state in ["font_hover_color","font_pressed_color","font_focus_color"]:
			button.add_theme_color_override(state,Color.WHITE)
		button.get_child(0).add_theme_color_override("font_color",SKY)
	return button

func _select(index: int) -> void:
	if index < 0 or index >= Campaign.MISSIONS.size() or index > Campaign.story_cleared: return
	selected = index
	present(false)

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.alt_pressed: return
	if get_viewport().gui_get_focus_owner() and event.is_action_pressed("ui_accept"): return
	if details and event.is_pressed() and not event.is_echo() and event.keycode == KEY_SPACE:
		briefing.toggle()
	elif event.is_action_pressed("ui_accept"):
		if details: prepare.emit(true)
		else: present(true)
	elif not details and event.is_action_pressed("ui_up"):
		_select(selected-1)
	elif not details and event.is_action_pressed("ui_down"):
		_select(selected+1)
	else:
		return
	get_viewport().set_input_as_handled()

func _playback_changed(playing: bool) -> void:
	playback.text = "건너뛰기" if playing else "다시 보기"

func present(brief: bool) -> void:
	if brief:
		var returning := details
		details = true
		briefing.begin(map,page,selected,returning)
		return
	details = false
	briefing.hide()
	if page:
		page.hide()
		page.queue_free()
	page = Control.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.draw.connect(_chrome)
	map.present(selected)
	var spec: Array = Campaign.MISSIONS[selected]
	_label("AMBER DRIFT",Vector2(65,17),22,INK,NUM)
	_label("/    CAMPAIGN",Vector2(200,21),16,DIM,NUM)
	_label("작전 완료",Vector2(681,21),14,DIM)
	_label("%02d  /  %02d" % [Campaign.story_cleared,Campaign.MISSIONS.size()],Vector2(753,18),18,INK,NUM)
	_label("작전 선택",Vector2(32,78),27)
	_label(briefing.REGIONS[selected],Vector2(361,82),17,INK)
	_label("MISSION   /   %02d" % (selected+1),Vector2(361,104),14,SKY,NUM)
	for i in Campaign.MISSIONS.size():
		var y := 130+i*65
		var row := _action("",Rect2(30,y,280,58),_select.bind(i))
		row.disabled = i > Campaign.story_cleared
		row.accessibility_name = Campaign.MISSIONS[i][0]
		if row.disabled:
			row.focus_mode = Control.FOCUS_NONE
			row.mouse_default_cursor_shape = CURSOR_ARROW
		if i==selected:
			row.add_theme_stylebox_override("normal",Action.style(Color("1e3446"),GOLD))
		var tint := GOLD if i==selected else (Color("91a9bc") if row.disabled else INK)
		_label("%02d" % (i+1),Vector2(43,y+13),25,tint,NUM)
		_label(Campaign.MISSIONS[i][0],Vector2(83,y+8),17,tint)
		_label(Campaign.MISSIONS[i][1],Vector2(84,y+31),13,DIM if not row.disabled else tint)
		var status := "잠김" if row.disabled else ("완료" if i<Campaign.story_cleared else "진행")
		_label(status,Vector2(267,y+20),13,DIM if row.disabled else SKY)
	_label("목표",Vector2(364,420),14,GOLD)
	_label(spec[2],Vector2(407,416),19)
	if selected < Campaign.story_cleared:
		_label("재도전   ·   최초 보상 수령 완료",Vector2(731,420),14,DIM)
	else:
		_label("최초 완료 보상",Vector2(731,420),14,DIM)
		_label("+%d CR" % Campaign.FIRST_CLEAR_REWARD,Vector2(828,417),18,INK,NUM)
	_action("타이틀",Rect2(30,478,98,44),SceneWipe.go.bind(Campaign.TITLE))
	_action("기체 관리",Rect2(136,478,114,44),manage_requested.emit)
	_action("무한 모드",Rect2(258,478,114,44),prepare.emit.bind(false))
	_action("브리핑 보기",Rect2(722,478,208,44),present.bind(true),true,"ENTER")
