extends Control

const Style := preload("res://flight_hud_style.gd")
const SHADER := preload("res://flight_hud_glow.gdshader")
const PADDING := 10

static var frame_masks: Dictionary[Vector2i, Texture2D] = {}
static var icon_masks: Dictionary[Texture2D, Texture2D] = {}
var stamps: Array[Array] = []
var draw_origin := Vector2.ZERO
var unit := 1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func begin(origin: Vector2, factor: float) -> void:
	stamps.clear()
	draw_origin = origin
	unit = factor
	queue_redraw()

func icon(texture: Texture2D, bounds: Rect2, tint: Color) -> void:
	var source_size := texture.get_size()
	if not icon_masks.has(texture):
		var source := texture.get_image()
		source.convert(Image.FORMAT_RGBA8)
		var padded := Image.create_empty(source.get_width()+2*PADDING,source.get_height()+2*PADDING,false,Image.FORMAT_RGBA8)
		padded.blit_rect(source,Rect2i(Vector2i.ZERO,source.get_size()),Vector2i.ONE*PADDING)
		icon_masks[texture] = ImageTexture.create_from_image(padded)
	var pad := PADDING*bounds.size/source_size
	stamps.append([icon_masks[texture],Rect2(bounds.position-pad,bounds.size+pad*2.0),tint])

func frame(bounds: Rect2, tint: Color) -> void:
	var size_key := Vector2i(bounds.size.round())
	if not frame_masks.has(size_key):
		frame_masks[size_key] = _frame_mask(size_key)
	var light := Color(tint,lerpf(0.7,1.0,tint.a))
	stamps.append([frame_masks[size_key],bounds.grow(PADDING),light])

func outline(mask: Texture2D, bounds: Rect2, tint: Color) -> void:
	stamps.append([mask,bounds,tint])

static func stroke_mask(size: Vector2i, rails: Array[PackedVector2Array], accents: Array[PackedVector2Array]) -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">' % [size.x,size.y]
	for rail in rails:
		svg += '<polyline points="%s" fill="none" stroke="white" stroke-width="1" opacity="0.6"/>' % _point_list(rail)
	for accent in accents:
		svg += '<polyline points="%s" fill="none" stroke="white" stroke-width="3" stroke-linejoin="round"/>' % _point_list(accent)
	var mask := Image.new()
	mask.load_svg_from_string(svg+"</svg>")
	return ImageTexture.create_from_image(mask)

func _draw() -> void:
	draw_set_transform(draw_origin,0,Vector2.ONE*unit)
	for stamp in stamps:
		draw_texture_rect(stamp[0],stamp[1],false,stamp[2])

static func _frame_mask(size_key: Vector2i) -> Texture2D:
	var bounds := Rect2(Vector2.ONE*PADDING,Vector2(size_key))
	var corners := Style.frame_outline(bounds)
	var accents := Style.frame_accents(corners)
	var extent := size_key+Vector2i.ONE*(PADDING*2)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">' % [extent.x,extent.y]
	svg += '<polygon points="%s" fill="none" stroke="white" stroke-width="1"/>' % _point_list(corners)
	for accent in accents:
		svg += '<polyline points="%s" fill="none" stroke="white" stroke-width="3" stroke-linejoin="round"/>' % _point_list(accent)
	var mask := Image.new()
	mask.load_svg_from_string(svg+"</svg>")
	return ImageTexture.create_from_image(mask)

static func _point_list(points: PackedVector2Array) -> String:
	var values := PackedStringArray()
	for point in points:
		values.append("%.2f,%.2f" % [point.x,point.y])
	return " ".join(values)
