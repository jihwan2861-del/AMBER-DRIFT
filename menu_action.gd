extends RefCounted

const FACE := preload("res://art/fonts/Pretendard-Bold.otf")
const NUM := preload("res://art/fonts/Rajdhani-Bold.ttf")
const GOLD := Color("ffc26a")
const INK := Color("ddffed")
const DIM := Color("9dbcc7")
const SKY := Color("91dfdd")
const BG := Color("040c19")
const WORD_SPACING := TextServer.JUSTIFICATION_KASHIDA | TextServer.JUSTIFICATION_WORD_BOUND
const RULE := Color("203a55")

static func style(fill: Color, accent := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_width_left = 3
	box.border_color = accent
	return box

# Keep each text control's footprint while giving scaled menu layouts
# a denser glyph atlas. Empty buttons host separately drawn content.
static func sharp_text(control: Control, pixels: int) -> void:
	control.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
	control.size *= 2.0
	control.scale = Vector2.ONE*0.5
	control.add_theme_font_size_override("font_size",pixels*2)

static func make(parent: Control, value: String, rect: Rect2, action: Callable, primary := false, key := "") -> Button:
	var b := Button.new()
	b.text = value
	b.position = rect.position
	b.size = rect.size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",FACE)
	if not value.is_empty(): sharp_text(b,17 if primary else 15)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state,BG if primary else INK)
	var fill := Color("102139") if key.is_empty() else Color.TRANSPARENT
	b.add_theme_stylebox_override("normal",style(GOLD if primary else fill))
	b.add_theme_stylebox_override("hover",style(Color("ffdc98") if primary else Color("193654"), SKY if not primary else GOLD))
	b.add_theme_stylebox_override("pressed",style(SKY if primary else RULE))
	b.add_theme_stylebox_override("disabled",style(Color("091525")))
	var focus := style(Color.TRANSPARENT,SKY)
	focus.set_border_width_all(1)
	b.add_theme_stylebox_override("focus",focus)
	b.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	if not key.is_empty():
		var shortcut := Label.new()
		shortcut.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
		shortcut.text = key
		shortcut.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shortcut.add_theme_font_override("font",NUM)
		shortcut.add_theme_font_size_override("font_size",32)
		shortcut.add_theme_color_override("font_color",BG if primary else SKY)
		shortcut.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
		var key_width := NUM.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,32).x
		var pad := key_width + 28
		b.add_theme_constant_override("h_separation",0)
		b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var gap := (b.size.x-pad-FACE.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,34 if primary else 30).x)*0.5
		shortcut.position = Vector2(gap,0)
		shortcut.size = Vector2(key_width+2,b.size.y)
		shortcut.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for state in ["normal","hover","pressed"]:
			b.get_theme_stylebox(state).content_margin_right = gap
		b.add_child(shortcut)
	b.pressed.connect(b.release_focus)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

# Immediate-mode drawing needs an explicit font atlas scale when the
# layout is transformed. Round up to avoid a new atlas per resize pixel.
static func lettering(canvas: Control, at: Vector2, value: String, px: int, tint: Color, font: Font = FACE, outline := false) -> void:
	var density := clampf(ceilf(canvas.get_global_transform_with_canvas().x.length()*1.25),2.0,5.0)
	if outline:
		canvas.draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,2,Color("041121",tint.a*0.78),WORD_SPACING,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,density)
	canvas.draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint,WORD_SPACING,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,density)
