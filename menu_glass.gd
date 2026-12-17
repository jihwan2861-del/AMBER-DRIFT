extends Control
## Perspective belongs to the readouts. Keep the controls underneath in
## 960 x 540 layout space so pointer and keyboard focus always match.
const Action := preload("res://menu_action.gd")
const FACE := Action.FACE
const NUM := Action.NUM
const GLASS := preload("res://hud_glass.gdshader")
const INK := Action.INK
const DIM := Color("9dc9cf")
const GOLD := Action.GOLD

var anchors: Dictionary[Control,Vector2] = {}

func _ready() -> void:
	size = Vector2(960,540)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_notify_transform(true)

func _pane(anchor: Vector2, paint: Callable, lower := false) -> Control:
	var part := Control.new()
	part.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(part)
	part.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var glass := ShaderMaterial.new()
	glass.shader = GLASS
	glass.set_shader_parameter("side",signf(anchor.x-480))
	glass.set_shader_parameter("upper",not lower)
	glass.set_shader_parameter("lower",lower)
	part.material = glass
	anchors[part] = anchor
	part.draw.connect(paint)
	_fit_glass()
	return part

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
		_fit_glass()

func _fit_glass() -> void:
	var world := get_global_transform()
	for part: Control in anchors:
		part.material.set_shader_parameter("center_px",world * anchors[part])
		part.material.set_shader_parameter("unit",maxf(0.01,world.x.length()))

func _text(canvas: Control, at: Vector2, value: String, px: int, tint: Color, font: Font = FACE, align := 0.0) -> void:
	var w := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var p := at - Vector2(w*align,0)
	Action.lettering(canvas,p,value,px,tint,font,true)

func _rule(canvas: Control, x: float, dir: float, y := 86.0, length := 205.0) -> void:
	var a := Vector2(x,y)
	canvas.draw_line(a,a+Vector2(length*dir,0),Color(INK,0.68),1.0,true)
	canvas.draw_line(a,a+Vector2(27*dir,0),INK,2.0,true)
	for i in 4:
		var b := a + Vector2(dir*(length-i*6),0)
		canvas.draw_line(b,b+Vector2(0,-4),DIM,1.0,true)
