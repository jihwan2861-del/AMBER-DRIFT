extends Control
## The left column: readings or rows for the station picked on the rail.
## The airframe name above it stays fixed when pages change.
signal inspect(key: String, index: int)
signal equip(key: String, index: int, cost: int)
signal upgrade(slot: int)

const Action := preload("res://menu_action.gd")
const Icons := preload("res://hangar_icons.gd")
const FACE := Action.FACE
const NUM := Action.NUM
const INK := Action.INK
const DIM := Action.DIM
const GOLD := Action.GOLD
const SKY := Action.SKY
const RULE := Color("294457")
const WIDTH := 244
const ALERT := Color("ff877a")
const STEP := 62
const ROW_HEIGHT := 56
const FOOT := STEP*3
const GAUGE_STEP := 54
# The buy button shares the fleet strip's baseline.
const GEAR_STEP := 51
const GEAR_HEIGHT := 46
const BUY := Rect2(0,210,WIDTH,66)
const FILL := Color("10273d55")
var row_skin := _surface(FILL)
var focus_skin := _surface(Color.TRANSPARENT,SKY)
var page := 0
var aircraft := 0
var capacity := 0
var gauges := Vector3.ZERO
var target_gauges := Vector3.ZERO
var display_choice: OptionButton

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_skin.set_border_width_all(1)
	oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED

func present(index: int, airframe: int, gear_key: String, gear_index: int) -> void:
	page = index
	aircraft = airframe
	display_choice = null
	for child in get_children():
		remove_child(child)
		child.queue_free()
	match page:
		Icons.AIRFRAME: _aircraft()
		Icons.EQUIPMENT:
			_options("gun",Campaign.GUNS,0,gear_key,gear_index)
			_options("rack",Campaign.STORES,2*GEAR_STEP,gear_key,gear_index)
		Icons.UPGRADE: _upgrades()
		Icons.SETTINGS: _settings()
	queue_redraw()

func _draw() -> void:
	if page!=Icons.AIRFRAME: return
	var spec: Array = Campaign.AIRCRAFT[aircraft]
	var now: Array = Campaign.AIRCRAFT[Campaign.aircraft]
	_gauge(0,"순항 속도",roundi(spec[3]*Campaign.KMH),"km/h",gauges.x,roundi((spec[3]-now[3])*Campaign.KMH))
	_gauge(1,"내구도",spec[4]*5,"HP",gauges.y,(spec[4]-now[4])*5)
	# Missiles and rockets are different weapons, so their counts are not compared.
	_gauge(2,spec[1].split(" · ")[1],capacity,"발",gauges.z,capacity-_capacity(Campaign.aircraft) if spec[5]==now[5] else 0)
	if aircraft!=Campaign.aircraft:
		Action.lettering(self,Vector2(0,BUY.position.y-13),"장착 중인 %s 기준" % now[0],13,DIM)

func _capacity(index: int) -> int:
	return (8 if Campaign.AIRCRAFT[index][5] else 12)+Campaign.rack*4+Campaign.flight_upgrades.y*2

func _process(delta: float) -> void:
	if page!=Icons.AIRFRAME or gauges==target_gauges or not is_visible_in_tree(): return
	gauges = gauges.move_toward(target_gauges,delta*5.0)
	queue_redraw()

func _gauge(slot: int, caption: String, reading: int, unit: String, fraction: float, change: int) -> void:
	var y := 22+GAUGE_STEP*slot
	var font := FACE if unit=="발" else NUM
	var unit_x := WIDTH-font.get_string_size(unit,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	var number_x := unit_x-6-NUM.get_string_size(str(reading),HORIZONTAL_ALIGNMENT_LEFT,-1,24).x
	Action.lettering(self,Vector2(0,y),caption,15,DIM)
	Action.lettering(self,Vector2(number_x,y+1),str(reading),24,INK,NUM)
	Action.lettering(self,Vector2(unit_x,y),unit,15,DIM,font)
	if change!=0:
		var text := "%+d" % change
		var width := NUM.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
		Action.lettering(self,Vector2(number_x-9-width,y),text,17,SKY if change>0 else ALERT,NUM)
	# Keep the AA fringe at one physical pixel as the menu scales.
	var density := maxf(1.0,get_global_transform_with_canvas().x.length())
	draw_set_transform(Vector2(0,y+13),0,Vector2.ONE/density)
	for i in 20:
		var a := Vector2(i*12.3*density,0)
		var amount := clampf(fraction*20-i,0,1)
		if amount<1:
			draw_line(a,a+Vector2(10.3*density,0),RULE,2.5*density,true)
		if amount>0:
			draw_line(a,a+Vector2(10.3*amount*density,0),INK,2.5*density,true)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

# Draw inert labels in the same atlas as the instrument readings.
func _label(parent: Control, value: String, rect: Rect2, pixels: int, tint := INK, font: Font = FACE, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var width := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	var x := 0.0
	if align==HORIZONTAL_ALIGNMENT_RIGHT: x = rect.size.x-width
	elif align==HORIZONTAL_ALIGNMENT_CENTER: x = (rect.size.x-width)*0.5
	var y := (rect.size.y+font.get_ascent(pixels)-font.get_descent(pixels))*0.5
	var text := Control.new()
	text.position = rect.position
	text.size = rect.size
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.accessibility_name = value
	parent.add_child(text)
	text.draw.connect(Action.lettering.bind(text,Vector2(x,roundf(y)),value,pixels,tint,font))

func _surface(fill: Color, accent := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(1)
	box.anti_aliasing_size = 0.55
	box.border_color = RULE if accent==Color.TRANSPARENT else accent
	if accent==Color.TRANSPARENT: box.border_width_bottom = 1
	else: box.border_width_left = 2
	return box

func _row(y: int, height: int, name_text: String, action: Callable, locked := false) -> Button:
	var item := Action.make(self,"",Rect2(0,y,WIDTH,height),action)
	item.accessibility_name = name_text
	item.add_theme_stylebox_override("normal",row_skin)
	item.add_theme_stylebox_override("focus",focus_skin)
	item.add_theme_stylebox_override("hover",_surface(Color("17384a"),SKY))
	item.add_theme_stylebox_override("pressed",_surface(Color("254556"),GOLD))
	if locked:
		item.disabled = true
		item.focus_mode = Control.FOCUS_NONE
		item.mouse_default_cursor_shape = CURSOR_ARROW
		var style := _surface(Color.TRANSPARENT)
		item.add_theme_stylebox_override("disabled",style)
	return item

func _value(item: Button, value: String, is_text := false, shortfall := false) -> void:
	var tint := SKY if is_text else (DIM if item.disabled else GOLD)
	var height := 34.0 if shortfall else item.size.y
	_label(item,value,Rect2(WIDTH-95,0,84,height),15 if is_text else 20,tint,FACE if is_text else NUM,HORIZONTAL_ALIGNMENT_RIGHT)
	item.accessibility_name += " "+value
	if shortfall:
		_label(item,"잔액 부족",Rect2(WIDTH-95,29,84,22),13,DIM,FACE,HORIZONTAL_ALIGNMENT_RIGHT)
		item.accessibility_name += " 잔액 부족"

func _aircraft() -> void:
	var spec: Array = Campaign.AIRCRAFT[aircraft]
	capacity = _capacity(aircraft)
	target_gauges = Vector3(spec[3]/84.0,spec[4]/6.0,capacity/(16.0+Campaign.flight_upgrades.y*2))
	if aircraft==Campaign.aircraft: return
	_offer("air",aircraft,spec[2],Campaign.owns_aircraft(aircraft))

# The button under a previewed item. Owned ones only get here when fitting could not be saved.
func _offer(key: String, index: int, cost: int, owned: bool) -> void:
	var shortfall := not owned and Campaign.credits<cost
	var caption := "장착" if owned else ("잔액 부족" if shortfall else "구매 후 장착")
	var item := _row(roundi(BUY.position.y),roundi(BUY.size.y),caption,equip.emit.bind(key,index,cost),shortfall)
	if not shortfall: item.add_theme_stylebox_override("normal",_surface(Color("17384a"),GOLD))
	_label(item,caption,Rect2(14,0,130,BUY.size.y),16,DIM if shortfall else INK)
	if not owned:
		var price := "%d CR" % cost
		item.accessibility_name += " "+price
		_label(item,price,Rect2(WIDTH-104,0,90,BUY.size.y),24,DIM if shortfall else GOLD,NUM,HORIZONTAL_ALIGNMENT_RIGHT)

func _options(key: String, entries: Array, y: int, gear_key: String, gear_index: int) -> void:
	var fitted: int = Campaign.get(key)
	for i in entries.size():
		var entry: Array = entries[i]
		var owned: bool = key+str(i) in Campaign.owned or entry[2]==0
		var shown := key==gear_key and i==gear_index
		var item := _row(y+i*GEAR_STEP,GEAR_HEIGHT,entry[0],inspect.emit.bind(key,i))
		if shown: item.add_theme_stylebox_override("normal",_surface(Color("1a3a4dd0"),GOLD))
		_label(item,entry[0],Rect2(11,2,134,23),15)
		_label(item,entry[1],Rect2(11,23,175,20),13,DIM)
		var status := "장착 중" if i==fitted else ("보유" if owned else "%d CR" % entry[2])
		_value(item,status,owned)
		if shown and i!=fitted: _offer(key,i,entry[2],owned)

func _upgrades() -> void:
	var names := ["기관포 피해 +1","탄약 용량 +2","부스트 속도 강화"]
	for slot in names.size():
		var level := Campaign.flight_upgrades[slot]
		var price := Campaign.flight_upgrade_price(slot)
		var capped := slot==2 and level>=23
		var item := _row(slot*STEP,ROW_HEIGHT,names[slot],upgrade.emit.bind(slot),Campaign.credits<price or capped)
		_label(item,names[slot],Rect2(11,4,152,26),16,DIM if item.disabled and not capped else INK)
		_label(item,"LV.  %02d" % level,Rect2(11,29,132,22),16,DIM,NUM)
		_value(item,"MAX" if capped else "%d CR" % price,false,not capped and Campaign.credits<price)
	_label(self,"SHIFT",Rect2(11,FOOT,52,ROW_HEIGHT),16,SKY,NUM)
	_label(self,"누르는 동안 부스트 유지",Rect2(60,FOOT,184,ROW_HEIGHT),14,DIM)

func _settings() -> void:
	for i in 2:
		var scene := Campaign.TRAINING if i==0 else Campaign.BOSS
		var name_text := "비행 훈련" if i==0 else "보스 패턴 연습"
		var item := _row(41*i,38,name_text,SceneWipe.go.bind(scene))
		_label(item,name_text,Rect2(11,0,180,38),16)
		_label(item,">",Rect2(WIDTH-26,0,20,38),20,SKY,NUM)
	var themes := PackedStringArray()
	for scheme in Campaign.Palette.THEMES: themes.append(scheme.name)
	_choice("비행 HUD",84,themes,Campaign.ui_palette_index,Campaign.select_palette)
	_choice("그래픽 품질",125,PackedStringArray(Campaign.PIXEL_EFFECTS),Campaign.pixel_effect,Campaign.set_pixel_effect)
	display_choice = _choice("화면",166,PackedStringArray(["전체 화면","창 모드"]),0 if Campaign.fullscreen else 1,_display_mode)
	_label(self,"F11  /  ALT + ENTER",Rect2(11,203,133,44),15,SKY,NUM)
	_label(self,"화면 전환",Rect2(146,203,87,44),14,DIM,FACE,HORIZONTAL_ALIGNMENT_RIGHT)

func _choice(caption: String, y: int, values: PackedStringArray, current: int, select: Callable) -> OptionButton:
	var option := OptionButton.new()
	option.position = Vector2(0,y)
	option.size = Vector2(WIDTH,38)
	option.accessibility_name = caption
	option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Action.sharp_text(option,15)
	option.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		option.add_theme_color_override(state,INK)
	var popup := option.get_popup()
	popup.add_theme_font_override("font",FACE)
	popup.add_theme_font_size_override("font_size",15)
	popup.add_theme_color_override("font_color",INK)
	popup.add_theme_color_override("font_hover_color",GOLD)
	popup.add_theme_constant_override("v_separation",12)
	var popup_bg := Action.style(Color("0c1b2c"),SKY)
	popup_bg.set_content_margin_all(7)
	popup_bg.shadow_color = Color(Action.BG,0.75)
	popup_bg.shadow_size = 4
	popup.add_theme_stylebox_override("panel",popup_bg)
	popup.add_theme_stylebox_override("hover",Action.style(Color("193654"),GOLD))
	option.add_theme_stylebox_override("focus",focus_skin)
	for state in ["normal","hover","pressed"]:
		var box := _surface(FILL) if state=="normal" else _surface(Color("17384a"),SKY)
		box.content_margin_right = 20
		option.add_theme_stylebox_override(state,box)
	for value in values: option.add_item(value)
	option.select(current)
	option.item_selected.connect(select)
	option.item_selected.connect(option.release_focus.unbind(1))
	add_child(option)
	_label(option,caption,Rect2(22,0,180,76),30,DIM)
	return option

func _display_mode(index: int) -> void:
	Campaign.set_fullscreen(index==0)

func sync_display() -> void:
	if is_instance_valid(display_choice):
		display_choice.select(0 if Campaign.fullscreen else 1)
