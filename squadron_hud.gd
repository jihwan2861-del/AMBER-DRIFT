extends Control

const Squad := preload("res://squadron.gd")
const Style := preload("res://flight_hud_style.gd")
const CENTER := Style.SIZE*0.5
const DARK := Color("#081d2dee")
var hud
var squad: Squad

func setup(root: Control, flight: Squad) -> void:
	name = "SquadronHUD"
	hud = root
	squad = flight
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.parts.append(self)

func _text(value: String, at: Vector2, pixels: int, tint: Color, centered := false) -> void:
	if centered: at.x -= Style.KOREAN.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x*0.5
	Style.caption(self,hud.origin,hud.scale_factor,Style.KOREAN,at,value,pixels,tint)

func _draw() -> void:
	if hud.game.settled or not hud.game.crash_reason.is_empty(): return
	draw_set_transform(hud.origin,0,Vector2.ONE*hud.scale_factor)
	if hud.show_instruments:
		_roster()
		for i in squad.members.size(): _ally(squad.members[i],i)
		for jet in get_tree().get_nodes_in_group("allied_flight"):
			if jet is Node3D: _ally(jet,-1)
		for mark in [squad.report,squad.goal,squad.warning]:
			if mark: _ping(mark)
	if squad.menu_open(): _wheel()

func _roster() -> void:
	var accent := Color("#bfffe0")
	for i in 3:
		var p := Vector2(22+i*9,32 if i!=1 else 26)
		var mark := PackedVector2Array([p+Vector2(-3,2),p-Vector2(0,1),p+Vector2(3,2)])
		draw_polyline(mark,Style.SHADOW,3.0,true)
		draw_polyline(mark,accent,1.6,true)
	_text("편대   "+Squad.LABELS[squad.order],Vector2(52,34),11,accent)
	if squad.radio_left <= 0.0: return
	var alpha := smoothstep(0.0,0.25,squad.radio_left)
	var bg := Color(0.025,0.095,0.13,0.77*alpha)
	var clear := Color(bg,0.0)
	draw_polygon(PackedVector2Array([Vector2(716,18),Vector2(762,18),Vector2(940,18),Vector2(940,66),Vector2(762,66),Vector2(716,66)]),
		PackedColorArray([clear,bg,bg,bg,bg,clear]))
	var ink := Color(accent,alpha)
	Style.caption(self,hud.origin,hud.scale_factor,hud.GLASS_FONT,Vector2(768,36),"AMBER  %02d" % (squad.radio_member+2),13,ink)
	for i in 26:
		var wave := sin(i*1.57+squad.clock*16.0)*sin(i*0.38-squad.clock*6.0)
		var h := 0.6+absf(wave)*4.4
		var x := 848+i*3
		draw_line(Vector2(x,32-h),Vector2(x,32+h),ink,1.1,true)
	_text(squad.radio,Vector2(768,56),12,Color(Color.WHITE,alpha))

func _ally(jet: Node3D, number: int) -> void:
	if not jet.is_visible_in_tree(): return
	var tint := Squad.FRIEND if number >= 0 else Squad.SIGNAL
	var point: Vector2 = hud._project(jet.global_position)
	if not Rect2(22,50,916,426).has_point(point): return
	if squad.goal and squad.goal.target == jet: return
	var gap := squad.camera.position.distance_to(jet.global_position)
	point.y -= clampf(1350.0/maxf(gap,1.0),10.0,50.0)
	var tick := PackedVector2Array([point+Vector2(-5,-3),point,point+Vector2(5,-3)])
	draw_polyline(tick,Style.SHADOW,3.0,true)
	draw_polyline(tick,tint,1.6,true)
	if number >= 0: _text("%02d" % (number+2),point-Vector2(0,6),10,tint,true)

func _ping(mark: Squad.Ping) -> void:
	var tint := mark.tint
	var point: Vector2 = hud._project(mark.point)
	var pulse := 0.5+0.5*sin(squad.clock*6.0)
	if not Rect2(62,78,836,355).has_point(point):
		var direction: Vector2 = hud._edge_bearing(mark.point)
		point = CENTER+direction*Vector2(360,147)
		if point.x < 180.0: point.y = clampf(point.y,120,368)
		var tip := point+direction*13
		draw_colored_polygon(PackedVector2Array([tip+direction*6,tip-direction.orthogonal()*4,tip+direction.orthogonal()*4]),tint)
	var diamond := PackedVector2Array([point+Vector2.UP*10,point+Vector2.RIGHT*8,point+Vector2.DOWN*10,point+Vector2.LEFT*8,point+Vector2.UP*10])
	draw_polyline(diamond,Style.SHADOW,3.5,true)
	draw_polyline(diamond,tint,1.7,true)
	draw_arc(point,12+pulse*5,0,TAU,32,Color(tint,0.6-0.5*pulse),1.0,true)
	var meters := roundi(squad.pilot.position.distance_to(mark.point))
	var at := point+Vector2(0,27)
	draw_rect(Rect2(at-Vector2(53,13),Vector2(106,17)),DARK)
	_text("%s  ·  %d m" % [mark.text,meters],at,11,tint,true)

func _wheel() -> void:
	var accent := Squad.FRIEND
	for i in 6:
		var angle := -PI/2.0+i*TAU/6.0
		var mid := Vector2.from_angle(angle)
		var selected := squad.selection == i
		var start := angle-PI/6.0+0.018
		var end := angle+PI/6.0-0.018
		var slice := PackedVector2Array()
		for j in 17: slice.append(CENTER+Vector2.from_angle(lerpf(start,end,j/16.0))*122)
		for j in range(16,-1,-1): slice.append(CENTER+Vector2.from_angle(lerpf(start,end,j/16.0))*47)
		draw_colored_polygon(slice,Color("#10555bee") if selected else DARK)
		draw_arc(CENTER,121,start,end,20,accent if selected else Style.EDGE,3.0 if selected else 1.0,true)
		var at := CENTER+mid*85
		_text(str(i+1),at-Vector2(0,4),11,accent,true)
		_text(Squad.LABELS[i],at+Vector2(0,13),13,accent if selected else Style.INK,true)
	draw_circle(CENTER,44,DARK)
	_text("편대 명령",CENTER-Vector2(0,3),12,accent,true)
	_text("놓아서 선택" if squad.selection >= 0 else "중앙 취소",CENTER+Vector2(0,14),10,Style.INK,true)
	if squad.selection >= 0:
		draw_circle(CENTER+squad.cursor.normalized()*53,4,accent)
