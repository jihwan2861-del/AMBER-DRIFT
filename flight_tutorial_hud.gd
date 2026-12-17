extends Control

const Style := preload("res://flight_hud_style.gd")
const Guide := preload("res://flight_tutorial.gd")
const Dodge := preload("res://training_target.gd").Dodge
var tutorial: Guide
const KEY_FONT := preload("res://art/fonts/Rajdhani-Bold.ttf")
const INK := Color("#ddffed")
var unit := 1.0
var origin := Vector2.ZERO

func _ready() -> void:
	hide()

var instruction := ""
var typed := 0.0

func _process(delta: float) -> void:
	if not visible or not tutorial: return
	var next := _radio_instruction()
	if next != instruction:
		instruction = next
		typed = 0.0
	var urgent := tutorial.step == Guide.Step.DODGE and tutorial.dodge_stage >= Dodge.NOW
	if tutorial.preparing_next() or urgent:
		typed = instruction.length()
	else:
		typed += delta*maxf(30.0,instruction.length()/0.85)
	queue_redraw()

func _radio_instruction() -> String:
	var step := tutorial.step
	var task: Array = Guide.QUESTS[step]
	if tutorial.preparing_next(): return "다음 단계까지 %d초" % ceili(tutorial.feedback_left)
	if tutorial.feedback_left > 0.0: return task[5]
	match step:
		Guide.Step.DODGE:
			if tutorial.dodge_stage == Dodge.AIM: return "적기가 조준 중이에요."
			if tutorial.dodge_stage >= Dodge.NOW: return "Q 또는 E를 길게 누르세요."
			if not tutorial.dodge_note.is_empty(): return tutorial.dodge_note
		Guide.Step.TAIL:
			if tutorial.can_fire(): return "꼬리를 잡았어요. 조준하고 좌클릭으로 적기를 격추하세요."
			if tutorial.loop_complete: return "루프 성공. 추격기 뒤에서 기수를 맞추고 잠시 유지하세요."
	return task[2]

func _center(y: float, value: String, pixels: int, tint: Color, full := "") -> void:
	var point_size := maxi(1,roundi(pixels*unit))
	var width := Style.KOREAN.get_string_size(value if full.is_empty() else full,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size).x/unit
	Style.Palette.draw_caption(self,origin,unit,Style.KOREAN,Vector2(480-width*0.5,y),value,pixels,tint,2,Color("041321ed"))

# Q and E stand on the sides they roll to: faint while the fighter aims, lit for the call,
# filled while held. Captions leave the canvas in the HUD's own 960x540 units, as drawn here.
func _dodge_call() -> void:
	var now := tutorial.dodge_stage >= Dodge.NOW
	var tint := Style.AMBER if now else INK
	draw_rect(Rect2(420,118,120,2),Color("04132180"))
	draw_rect(Rect2(420,118,120.0*(1.0 if now else tutorial.dodge_aim),2),tint)
	for side in [-1,1]:
		var held := Input.is_physical_key_pressed(KEY_Q if side < 0 else KEY_E)
		var at := Vector2(480+side*190,290)
		var line := INK if held else (tint if now else Color(tint,0.6))
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(INK,0.9) if held else Color("041321a6")
		plate.border_color = line
		plate.set_border_width_all(1)
		plate.set_corner_radius_all(5)
		draw_style_box(plate,Rect2(at-Vector2(17,17),Vector2(34,34)))
		var key := "Q" if side < 0 else "E"
		var width := KEY_FONT.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x
		Style.Palette.draw_caption(self,origin,unit,KEY_FONT,at+Vector2(-width*0.5,8),key,24,Color("06202b") if held else line,0,Color.TRANSPARENT)
		var tip := at+Vector2(side*32,0)
		var chevron := PackedVector2Array([tip+Vector2(-side*5,-7),tip,tip+Vector2(-side*5,7)])
		draw_polyline(chevron,Color("04132199"),4.0,true)
		draw_polyline(chevron,line,1.6,true)

func _draw() -> void:
	if not tutorial: return
	unit = minf(size.x/Style.SIZE.x,size.y/Style.SIZE.y)
	if unit<=0.0: return
	origin = (size-Style.SIZE*unit)*0.5
	var step := tutorial.step
	var task: Array = Guide.QUESTS[step]
	var complete := tutorial.feedback_left>0.0
	var final := tutorial.finished
	_center(80,"관제",13,Style.BASE)
	_center(104,instruction.left(floori(typed)),17,Color.WHITE,instruction)
	if step == Guide.Step.DODGE and not complete and tutorial.dodge_stage > Dodge.WAIT: _dodge_call()
	var status := "%02d / %02d    %s" % [step+1,Guide.QUESTS.size(),task[1]]
	_center(449,"훈련 완료" if final else status,16,Style.BASE)
	if complete or final:
		_center(475,"작전 선택 화면으로 이동합니다" if final else "과제 완료",16,Color.WHITE)
	else:
		var key: String = task[0]
		var progress := "%d / %d" % [floori(tutorial.held),int(task[4])]
		if step==Guide.Step.TAIL and tutorial.loop_complete and not tutorial.can_fire():
			progress = "%d%%" % roundi(100*clampf(tutorial.tail_hold/Guide.TAIL_HOLD_TIME,0,1))
		var objective: String = task[3]
		if step < Guide.Step.DODGE:
			progress = "%d%%" % floori(tutorial.held*100/float(task[4]))
		elif step==Guide.Step.TAIL and tutorial.loop_complete:
			key = "좌클릭" if tutorial.can_fire() else "조준"
			objective = "적기 격추" if tutorial.can_fire() else "적기 뒤에서 기수 유지"
		_center(475,"%s    %s    %s" % [key,objective,progress],15,Color.WHITE)
	_center(505,"F1   건너뛰기",12,Style.INK)
