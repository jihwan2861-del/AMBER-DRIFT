extends RefCounted

const Palette := preload("res://ui_palette.gd")
const SIZE := Vector2(960,540)
const BASE := Color("#FFE29A")
const AMBER := Color("#FFAA42")
const DANGER := Color("#FF5353")
const INK := Color("#fff2cd")
const MUTED := Color("#c8b589")
const PANEL := Color("#102331c2")
const EDGE := Color("#ffe29a91")
const SHADOW := Color("#102331e0")
const DISPLAY := preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const KOREAN := preload("res://art/fonts/Pretendard-Bold.otf")

static func frame_outline(bounds: Rect2) -> PackedVector2Array:
	var p := bounds.position
	var end := bounds.end
	var major := minf(15.0,bounds.size.y*0.32)
	var minor := minf(6.0,bounds.size.y*0.22)
	return PackedVector2Array([
		p+Vector2(0,major),p+Vector2(major,0),Vector2(end.x-minor,p.y),Vector2(end.x,p.y+minor),
		end-Vector2(0,major),end-Vector2(major,0),Vector2(p.x+minor,end.y),Vector2(p.x,end.y-minor),
	])

static func frame_accents(corners: PackedVector2Array) -> Array[PackedVector2Array]:
	return [
		PackedVector2Array([corners[0].move_toward(corners[7],6.0),corners[0],corners[1],corners[1].move_toward(corners[2],12.0)]),
		PackedVector2Array([corners[4].move_toward(corners[3],6.0),corners[4],corners[5],corners[5].move_toward(corners[6],12.0)]),
	]

static func frame(canvas: CanvasItem, bounds: Rect2, tint := EDGE, fill := PANEL) -> void:
	var corners := frame_outline(bounds)
	var accents := frame_accents(corners)
	canvas.draw_colored_polygon(corners,fill)
	corners.append(corners[0])
	canvas.draw_polyline(corners,tint,1.0,true)
	for accent in accents:
		canvas.draw_polyline(accent,Color(tint,maxf(tint.a,0.85)),1.75,true)

static func caption(canvas: CanvasItem, origin: Vector2, scale_factor: float, font: Font, at: Vector2, value: String, pixels: int, tint := BASE, halo := false) -> void:
	if not halo:
		Palette.draw_caption(canvas,origin,scale_factor,font,at,value,pixels,tint,1,SHADOW)
		return
	if scale_factor <= 0.0: return
	var baseline := (origin+at*scale_factor).round()
	var point_size := maxi(1,roundi(pixels*scale_factor))
	var rim := maxi(1,roundi(point_size*0.045))
	canvas.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	canvas.draw_string_outline(font,baseline,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,rim+3,Color(tint,0.09))
	canvas.draw_string_outline(font,baseline,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,rim+1,Color(tint,0.18))
	canvas.draw_string_outline(font,baseline,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,rim,SHADOW)
	canvas.draw_string(font,baseline,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,tint)
	canvas.draw_set_transform(origin,0,Vector2.ONE*scale_factor)

static func segments(canvas: CanvasItem, bounds: Rect2, count: int, progress: float, tint := BASE) -> void:
	const GAP := 3.0
	var width := (bounds.size.x-(count-1)*GAP)/count
	var offset := Vector2(width+GAP,0)
	for i in count:
		var slot := Rect2(bounds.position+offset*i,Vector2(width,bounds.size.y))
		canvas.draw_rect(slot,Color(BASE,0.18))
		var filled := clampf(progress*count-i,0.0,1.0)
		if filled > 0.0:
			canvas.draw_rect(Rect2(slot.position,Vector2(width*filled,slot.size.y)),tint)


