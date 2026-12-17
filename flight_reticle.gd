extends Control

const INK := Color("#ddffed")
const Style := preload("res://flight_hud_style.gd")
var hit := false

func _draw() -> void:
	var unit := minf(get_viewport_rect().size.x/Style.SIZE.x,get_viewport_rect().size.y/Style.SIZE.y)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*unit)
	for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		draw_line(direction*4,direction*8,Style.SHADOW,3.0,true)
		draw_line(direction*4,direction*8,INK,1.2,true)
	draw_circle(Vector2.ZERO,2.0,Style.SHADOW,true,-1.0,true)
	draw_circle(Vector2.ZERO,1.1,INK,true,-1.0,true)
	if hit:
		for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			draw_line(corner*6,corner*9,Style.AMBER,1.5,true)

