extends RefCounted

const INK := Color("ddffed")
const MUTED := Color("99bfbe")
const AQUA := Color("67fff0")
const ALERT := Color("ff907e")
const LATIN := preload("res://art/fonts/Rajdhani-Bold.ttf")
const FACE := preload("res://art/fonts/Pretendard-Bold.otf")

static func plate(canvas: CanvasItem, top: float, bottom: float, accent: Color) -> void:
	var a := Vector2(168,top)
	var b := Vector2(812,top)
	var c := Vector2(792,bottom)
	var d := Vector2(148,bottom)
	canvas.draw_colored_polygon(PackedVector2Array([a,b,c,d]),Color("071c28ef"))
	canvas.draw_line(a,b,Color(accent,0.55),1,true)
	canvas.draw_line(a,a+Vector2(68,0),accent,3,true)
	canvas.draw_line(d,c,Color(accent,0.45),1,true)
	canvas.draw_line(c-Vector2(68,0),c,accent,3,true)

static func rule(canvas: CanvasItem, y: float) -> void:
	canvas.draw_line(Vector2(196,y),Vector2(764,y),Color(INK,0.23),1,true)
