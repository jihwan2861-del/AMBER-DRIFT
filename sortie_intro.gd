extends Control

const FACE := preload("res://art/fonts/Pretendard-Bold.otf")
const DIGITS := preload("res://art/fonts/Rajdhani-Bold.ttf")
const SECTORS := [
	["서해안 협곡","C-07","0530"],
	["해상 발전소","D-04","1030"],
	["해안 도시 상공","E-12","1740"],
	["폭풍 중심 해역","F-09","1820"],
	["구름층 상공","F-11","1845"],
]
const GOLD := Color("ffbd66")
var elapsed := 0.0
var lines: Array[String] = []

func setup(index: int) -> void:
	var sector: Array = SECTORS[index]
	lines = ["OPERATION   %02d" % (index+1), Campaign.MISSIONS[index][0],
		"%s    /    SECTOR %s" % [sector[0],sector[1]],sector[2]+"  HRS"]
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _input(event: InputEvent) -> void:
	if elapsed < 0.3 or elapsed >= 3.4: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE,KEY_ENTER,KEY_ESCAPE]:
		elapsed = 3.4
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()
	if elapsed >= 4.65: queue_free()

func _type_line(i: int, y: float, font: Font, px: int, tint: Color, start: float, duration: float) -> void:
	var t := (elapsed-start)/duration
	if t < 0.0: return
	var value := lines[i]
	# Rasterize glyphs at the display resolution, independently of the emblem.
	var scale_factor := minf(size.x/960.0,size.y/540.0)
	px = maxi(1,roundi(px*scale_factor))
	var width := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at := (size*0.5+Vector2(-width*0.5,y*scale_factor)).round()
	var part := value.left(mini(value.length(),floori(t*value.length())))
	draw_string(font,at,part,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
	if t < 1.0:
		at.x += font.get_string_size(part,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		draw_rect(Rect2(at+Vector2(2*scale_factor,-px*0.77),Vector2(roundf(2*scale_factor),px*0.85)),GOLD)

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO,size)
	var flash := smoothstep(3.4,3.95,elapsed)
	if elapsed < 3.95:
		draw_rect(rect,Color("030811"))
		var s := minf(size.x/960.0,size.y/540.0)
		draw_set_transform(size*0.5,0.0,Vector2.ONE*s)
		var ink := Color(GOLD,0.19*smoothstep(0.,0.6,elapsed))
		for i in 48:
			var a := TAU*i/48.0
			var ray := Vector2.from_angle(a)
			draw_line(ray*149,ray*(163 if i%6==0 else 153),ink,1,true)
			if i%12==0:
				draw_arc(Vector2.ZERO,143,a+0.08,a+1.49,48,ink,1,true)
		for side in [-1,1]:
			var wing := PackedVector2Array([Vector2(0,-103),Vector2(100*side,76),Vector2(20*side,42),Vector2(0,91)])
			draw_colored_polygon(wing,Color(GOLD,ink.a*0.32))
			draw_line(Vector2(185*side,0),Vector2(320*side,0),ink,1)
		draw_set_transform(Vector2.ZERO)
		_type_line(0,-52,DIGITS,21,GOLD,0.18,0.56)
		_type_line(1,0,FACE,35,Color.WHITE,0.74,0.56)
		_type_line(2,42,FACE,16,Color("bdd7e1"),1.30,0.76)
		_type_line(3,72,DIGITS,19,GOLD,2.06,0.38)
	draw_rect(rect,Color(1.,0.98,0.94,flash*(1.-smoothstep(3.95,4.65,elapsed))))
