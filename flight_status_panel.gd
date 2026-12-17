extends Control

const Style := preload("res://flight_hud_style.gd")
const Glow := preload("res://flight_hud_glow.gd")
const DISPLAY := Style.DISPLAY
const KOREAN := Style.KOREAN
const FUEL_ICON := preload("res://art/hud/fuel.svg")
const HULL_ICON := preload("res://art/hud/hull.svg")
const REFERENCE := Vector2(1920,1080)
const LEFT := 40.0
const BOTTOM := 30.0
const SINGLE_HEIGHT := 80
const DUAL_HEIGHT := 150
const WIDTH := 440
const MASK_MARGIN := 12
const BASE_LINE := 1.0
const ACCENT_LINE := 3.0

var glow := Glow.new()
var masks: Dictionary[int, Texture2D] = {}
var draw_origin := Vector2.ZERO
var unit := 1.0
var has_fuel := false
var fuel := 1.0
var hull := 1
var max_hull := 1
var boosting := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glow.name = "Glow"
	add_child(glow)

func set_glow_material(effect: ShaderMaterial) -> void:
	glow.material = effect

func update_status(fuel_visible: bool, fuel_ratio: float, hull_points: int, hull_capacity: int, boost_active: bool) -> void:
	has_fuel = fuel_visible
	fuel = clampf(fuel_ratio,0.0,1.0)
	max_hull = maxi(1,hull_capacity)
	hull = clampi(hull_points,0,max_hull)
	boosting = boost_active
	queue_redraw()

func _draw() -> void:
	var height := DUAL_HEIGHT if has_fuel else SINGLE_HEIGHT
	unit = minf(size.x/REFERENCE.x,size.y/REFERENCE.y)
	if unit <= 0.0: return
	var screen_margin := (size-REFERENCE*unit)*0.5
	draw_origin = screen_margin+Vector2(LEFT,REFERENCE.y-BOTTOM-height)*unit
	draw_set_transform(draw_origin,0,Vector2.ONE*unit)
	glow.begin(draw_origin,unit)
	_frame(height)
	if has_fuel:
		var fuel_tint := Style.AMBER if fuel <= 0.2 else Style.BASE
		var fuel_status := "가속 중" if boosting else ("충전 중" if fuel < 1.0 else "")
		_row(0.0,FUEL_ICON,"BOOST",str(roundi(fuel*100.0)),"%",fuel_status,12,fuel,fuel_tint,340.0)
	var ratio := float(hull)/max_hull
	var hull_tint := Style.DANGER if ratio <= 0.3 else Style.BASE
	_row(70.0 if has_fuel else 0.0,HULL_ICON,"HULL","%02d" % hull,"/ %02d" % max_hull,
		"내구도 위험" if ratio <= 0.3 else "",max_hull,ratio,hull_tint,322.0)

func _frame(height: int) -> void:
	var bottom := float(height)
	var face := PackedVector2Array([Vector2(1,29),Vector2(30,0),Vector2(WIDTH,0),Vector2(WIDTH-9,bottom-40),
		Vector2(WIDTH-48,bottom),Vector2(20,bottom),Vector2(1,bottom-19)])
	draw_colored_polygon(face,Color("#102331d1"))
	var rails: Array[PackedVector2Array] = [
		_poly([Vector2(1,bottom-32),Vector2(1,29),Vector2(30,0),Vector2(212,0)]),
		_poly([Vector2(20,bottom),Vector2(WIDTH-48,bottom),Vector2(WIDTH-10,bottom-38)]),
	]
	var accents: Array[PackedVector2Array] = [
		_poly([Vector2(1,39),Vector2(1,29),Vector2(30,0),Vector2(48,0)]),
		_poly([Vector2(WIDTH-68,bottom),Vector2(WIDTH-48,bottom),Vector2(WIDTH-31,bottom-17)]),
	]
	for rail in rails:
		draw_polyline(rail,Color(Style.BASE,0.82),BASE_LINE,true)
	for accent in accents:
		draw_polyline(accent,Style.BASE,ACCENT_LINE,true)
	if has_fuel:
		draw_line(Vector2(74,74),Vector2(WIDTH-35,74),Color(Style.BASE,0.26),BASE_LINE,true)
	if not masks.has(height):
		masks[height] = Glow.stroke_mask(Vector2i(WIDTH,height)+Vector2i.ONE*(2*MASK_MARGIN),
			_offset_paths(rails),_offset_paths(accents))
	glow.outline(masks[height],Rect2(-MASK_MARGIN,-MASK_MARGIN,WIDTH+2*MASK_MARGIN,height+2*MASK_MARGIN),Style.BASE)

func _row(y: float, icon: Texture2D, label: String, value: String, units: String, warning: String,
		count: int, ratio: float, tint: Color, length: float) -> void:
	var icon_rect := Rect2(12,y+17,52,52)
	draw_texture_rect(icon,icon_rect,false,tint)
	glow.icon(icon,icon_rect,Color(tint,0.28))
	_draw_text(DISPLAY,Vector2(76,y+36),label,23,tint)
	_draw_text(DISPLAY,Vector2(169,y+37),value,34,tint,true)
	var digits := DISPLAY.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,34).x
	_draw_text(DISPLAY,Vector2(174+digits,y+35),units,18,tint)
	if not warning.is_empty():
		var width := KOREAN.get_string_size(warning,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		_draw_text(KOREAN,Vector2(416-width,y+35),warning,15,tint)
	_gauge(Rect2(76,y+47,length,15),count,ratio,tint)

func _gauge(bounds: Rect2, count: int, ratio: float, tint: Color) -> void:
	const PAD := 3.0
	const GAP := 2.6
	const SKEW := 7.0
	var corner := bounds.position
	var end := bounds.end
	var outline := _poly([corner+Vector2(SKEW,0),Vector2(end.x,corner.y),end-Vector2(SKEW,0),
		Vector2(corner.x,end.y),corner+Vector2(SKEW,0)])
	draw_polyline(outline,Color(tint,0.82),BASE_LINE,true)
	var width := (bounds.size.x-SKEW-2.0*PAD-(count-1)*GAP)/count
	var rise := Vector2(SKEW,-bounds.size.y+2.0*PAD)
	for i in count:
		var start := Vector2(corner.x+PAD+(width+GAP)*i,end.y-PAD)
		var run := Vector2(width,0)
		draw_colored_polygon(_poly([start,start+rise,start+rise+run,start+run]),Color(tint,0.19))
		var fraction := clampf(ratio*count-i,0.0,1.0)
		if fraction > 0.0:
			run *= fraction
			draw_colored_polygon(_poly([start,start+rise,start+rise+run,start+run]),tint)

func _draw_text(face: Font, at: Vector2, value: String, pixels: int, tint: Color, halo := false) -> void:
	Style.caption(self,draw_origin,unit,face,at,value,pixels,tint,halo)

static func _poly(points: Array[Vector2]) -> PackedVector2Array:
	return PackedVector2Array(points)

static func _offset_paths(paths: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for path in paths:
		var offset := PackedVector2Array()
		for point in path:
			offset.append(point+Vector2.ONE*MASK_MARGIN)
		result.append(offset)
	return result
