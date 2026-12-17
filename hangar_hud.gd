extends Control
## Persistent readouts around the turntable: the airframe's name and the balance.

const Action := preload("res://menu_action.gd")
const FACE := Action.FACE
const NUM := Action.NUM
const INK := Action.INK
const DIM := Color("9dc9cf")
const GOLD := Action.GOLD
const RULE := Color("395765")
const ALERT := Color("ff877a")
const HangarPreview := preload("res://hangar_preview.gd")
var hint := Control.new()
var preview: HangarPreview
var airframe := 0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	hint.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(hint)
	hint.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hint.draw.connect(_drag_hint)
	hint.visible = not Campaign.hangar_turned
	preview.turned.connect(_hide_hint,CONNECT_ONE_SHOT)

func refresh(index: int) -> void:
	airframe = index
	oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	queue_redraw()

func _draw() -> void:
	for i in 3:
		var a := Vector2(32+i*7,39)
		draw_line(a,a+Vector2(7,-17),GOLD,4,true)
	_text(self,Vector2(65,39),"AMBER DRIFT",22,INK,NUM)
	_text(self,Vector2(198,38),"/",18,DIM,NUM)
	_text(self,Vector2(217,38),"격납고",16,DIM)
	draw_line(Vector2(30,462),Vector2(930,462),RULE,1.0)
	_wallet()
	_identity()

func _identity() -> void:
	var spec: Array = Campaign.AIRCRAFT[airframe]
	_text(self,Vector2(32,86),"F-%02d" % (airframe+1),22,GOLD,NUM)
	_text(self,Vector2(88,85),spec[1].split(" · ")[0],16,DIM)
	_text(self,Vector2(31,129),spec[0],36,INK)
	draw_line(Vector2(32,147),Vector2(276,147),Color(INK,0.45),1.0)
	draw_line(Vector2(32,147),Vector2(59,147),INK,2.0)

func _text(canvas: Control, at: Vector2, value: String, px: int, tint: Color, font: Font = FACE, align := 0.0) -> void:
	var width := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	Action.lettering(canvas,at-Vector2(width*align,0),value,px,tint,font,true)

func _wallet() -> void:
	var failed := Campaign.save_failed
	var amount := str(Campaign.credits)
	var x := 930.0
	_text(self,Vector2(x,40),"CR",18,GOLD,NUM,1.0)
	x -= NUM.get_string_size("CR",HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+7
	_text(self,Vector2(x,40),amount,28,INK,NUM,1.0)
	x -= NUM.get_string_size(amount,HORIZONTAL_ALIGNMENT_LEFT,-1,28).x+12
	_text(self,Vector2(x,38),"저장 오류" if failed else "보유 크레딧",14,ALERT if failed else DIM,FACE,1.0)

func _drag_hint() -> void:
	_text(hint,Vector2(preview.position.x+preview.size.x*0.5,72),"드래그로 회전",13,DIM,FACE,0.5)

func _hide_hint() -> void:
	if not hint.visible: return
	Campaign.hangar_turned = true
	Campaign.save_settings()
	create_tween().tween_property(hint,"modulate:a",0.0,0.4)
