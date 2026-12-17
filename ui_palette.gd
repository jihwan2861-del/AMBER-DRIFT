extends RefCounted

const THEMES := [
	{"name":"심해 청록", "surface":"#0b222a", "card":"#14363e", "edge":"#386974", "accent":"#72e2cd", "ink":"#effcf8", "muted":"#a0c5c5"},
	{"name":"황혼 구리", "surface":"#281b24", "card":"#402b32", "edge":"#775154", "accent":"#ffc183", "ink":"#fff4e7", "muted":"#d1adb0"},
	{"name":"극야 보라", "surface":"#17182d", "card":"#252846", "edge":"#514f80", "accent":"#c5b4ff", "ink":"#f7f3ff", "muted":"#b4b3d0"},
	{"name":"격납고 금색", "surface":"#101c2b", "card":"#172739", "edge":"#4e617a", "accent":"#ffad4d", "ink":"#f3f5fa", "muted":"#a7b6cb"},
]
const FONT_FAMILIES := ["Malgun Gothic","Noto Sans CJK KR","Apple SD Gothic Neo","Arial Unicode MS"]

# Captions use the same design coordinates as the HUD, but glyphs are rasterized
# at the window's pixel size. Restore the transform for subsequent geometry.
static func draw_caption(canvas: CanvasItem, origin: Vector2, factor: float, face: Font, at: Vector2, value: String, pixels: int, color: Color, outline: int, outline_color: Color) -> void:
	if factor <= 0.0: return
	var baseline := (origin+at*factor).round()
	var point_size := maxi(1,roundi(pixels*factor))
	canvas.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	if outline > 0:
		canvas.draw_string_outline(face,baseline,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,maxi(1,roundi(outline*factor)),outline_color)
	canvas.draw_string(face,baseline,value,HORIZONTAL_ALIGNMENT_LEFT,-1,point_size,color)
	canvas.draw_set_transform(origin,0,Vector2.ONE*factor)

static func make_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(FONT_FAMILIES)
	return font
