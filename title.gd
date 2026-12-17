extends Control

const WORDMARK := preload("res://title_wordmark.gd")
const FACE := preload("res://art/fonts/Pretendard-Bold.otf")
const NUM := preload("res://art/fonts/Rajdhani-Bold.ttf")
const WHITE := Color("f3f8ff")
const GOLD := Color("ffbd55")
const DIM := Color("a3bdd4")
const DANGER := Color("ff9287")
const DESIGN := Vector2(960,540)
const BACK := Rect2(34,465,99,52)
const OPTION_CENTER := 313.0
# Locations in atlas.png, ordered as the five campaign missions.
const ROUTE := [Vector2(320,330), Vector2(478,287), Vector2(661,175), Vector2(829,197), Vector2(878,304)]

enum Page { MAIN, NEW, CONTINUE, SETTINGS, CONFIRM, DELETE_CONFIRM, DEVELOPER_CONFIRM }
@onready var backdrop: ShaderMaterial = $Backdrop.material
var page := Page.MAIN
var cursor := 0
var pending := 0
var rows := []
var records := []
var slot_progress: Array[int] = []
var error := ""
var factor := 1.0
var origin := Vector2.ZERO
var elapsed := 0.0
var busy := false
var detail := 0.0
var atlas := Rect2()
var focus_y := 0.0
var developer_return_page := Page.MAIN
var developer_return_cursor := 0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh_records()
	show_page(Page.MAIN)
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	factor = maxf(0.001, minf(size.x / DESIGN.x, size.y / DESIGN.y))
	origin = (size - DESIGN * factor) * Vector2(0.18,0.5)
	_update_atlas()

func _update_atlas() -> void:
	if size.x <= 0 or size.y <= 0: return
	var extent := DESIGN * (size.x / DESIGN.x) * (1.0 - 0.23 * detail)
	atlas = Rect2(Vector2(size.x - extent.x,(size.y - extent.y) * 0.5),extent)
	backdrop.set_shader_parameter("atlas_rect",Vector4(atlas.position.x / size.x,atlas.position.y / size.y,extent.x / size.x,extent.y / size.y))
	backdrop.set_shader_parameter("detail",detail)

func refresh_records() -> void:
	records.clear()
	slot_progress.clear()
	for i in range(1,Campaign.DEVELOPER_SLOT + 1):
		if i == Campaign.DEVELOPER_SLOT and not FileAccess.file_exists(Campaign.slot_path(i)):
			break
		slot_progress.append(-1)
		var path := Campaign.slot_path(i)
		var cfg := ConfigFile.new()
		if not FileAccess.file_exists(path):
			records.append("빈 슬롯")
		elif cfg.load(path)!=OK:
			records.append("읽기 오류")
		else:
			slot_progress[i-1] = clampi(int(cfg.get_value("campaign","story_cleared",0)),0,Campaign.MISSIONS.size())
			var plane := clampi(cfg.get_value("loadout","aircraft",0),0,Campaign.AIRCRAFT.size()-1)
			var best := Campaign.best_short(float(cfg.get_value("free_flight","best_seconds",0.0)),int(cfg.get_value("free_flight","best_kills",0)))
			var name_text: String = "개발자 슬롯" if i == Campaign.DEVELOPER_SLOT else Campaign.AIRCRAFT[plane][0]
			records.append("%s\n%s    |    %d CR" % [name_text,best,cfg.get_value("campaign","credits",0)])

func show_page(next: int,selected := 0) -> void:
	page = next
	cursor = selected
	error = ""
	match page:
		Page.MAIN: rows = ["새로하기","이어하기","설정","나가기"]
		Page.NEW: rows = records.slice(0,Campaign.DEVELOPER_SLOT - 1)
		Page.CONTINUE: rows = records
		Page.CONFIRM: rows = ["취소","덮어쓰기"]
		Page.DELETE_CONFIRM: rows = ["취소","삭제"]
		Page.DEVELOPER_CONFIRM: rows = ["아니요","네"]
		Page.SETTINGS: rows = ["전체 음량","마우스 감도","화면 모드","그래픽 품질","돌아가기"]
	focus_y = bounds(cursor).get_center().y

func _process(dt: float) -> void:
	elapsed += dt
	var target := 0.0 if page == Page.MAIN else 1.0
	if detail != target:
		detail = move_toward(detail,target,dt * 4.5)
		_update_atlas()
	focus_y = lerpf(focus_y, bounds(cursor).get_center().y, 1.0 - exp(-26.0 * dt))
	var at := origin + Vector2(64,focus_y) * factor
	backdrop.set_shader_parameter("focus",Vector3(at.x,at.y,factor if page == Page.MAIN else 0.0))
	queue_redraw()

func bounds(i: int) -> Rect2:
	match page:
		Page.MAIN: return Rect2(57,171 + i*48,187,46)
		Page.CONTINUE:
			if rows.size() == Campaign.DEVELOPER_SLOT: return Rect2(61,161 + i*72,366,66)
			return Rect2(61,167 + i*84,366,75)
		Page.NEW: return Rect2(61,167 + i*84,366,75)
		Page.SETTINGS: return Rect2(60,162 + i*53,348,48)
		Page.CONFIRM,Page.DELETE_CONFIRM,Page.DEVELOPER_CONFIRM: return Rect2(58,250 + i*51,220,47)
	return Rect2()

func delete_bounds(i: int) -> Rect2:
	return Rect2(bounds(i).position + Vector2(300,13),Vector2(54,30))

func back() -> void:
	if page==Page.DEVELOPER_CONFIRM: show_page(developer_return_page,developer_return_cursor)
	elif page==Page.CONFIRM: show_page(Page.NEW,pending-1)
	elif page==Page.DELETE_CONFIRM: show_page(Page.CONTINUE,pending-1)
	elif page!=Page.MAIN: show_page(Page.MAIN,page-1)

func confirm_delete(index: int) -> void:
	if records[index]=="빈 슬롯": return
	pending = index+1
	show_page(Page.DELETE_CONFIRM)

func delete_record() -> void:
	var result := Campaign.delete_slot(pending)
	if result != OK:
		error = "저장 슬롯을 삭제할 수 없습니다."
		return
	refresh_records()
	show_page(Page.CONTINUE,mini(pending-1,records.size()-1))

func adjust(direction: int) -> void:
	if cursor==0: Campaign.volume = clampi(Campaign.volume+5*direction,0,100)
	elif cursor==1: Campaign.sensitivity = clampf(Campaign.sensitivity+0.1*direction,0.25,3.0)
	elif cursor==2:
		Campaign.fullscreen = not Campaign.fullscreen
		Campaign.apply_display()
	elif cursor==3: Campaign.pixel_effect = posmod(Campaign.pixel_effect+direction,Campaign.PIXEL_EFFECTS.size())
	error = "" if Campaign.save_settings() else "설정을 저장할 수 없습니다."

func start(index: int,fresh: bool) -> void:
	if Campaign.open_slot(index,fresh):
		busy = true
		SceneWipe.go(Campaign.TRAINING if not Campaign.tutorial_seen else Campaign.HANGAR)
	else: error = "저장 파일을 열거나 기록할 수 없습니다."

func activate() -> void:
	match page:
		Page.MAIN:
			if cursor==0:
				var empty := records.find("빈 슬롯")
				if empty >= 0: start(empty+1,true)
				else: show_page(Page.NEW)
			elif cursor==3: get_tree().quit()
			else: show_page(cursor+1)
		Page.NEW:
			pending = cursor+1
			if records[cursor]=="빈 슬롯": start(pending,true)
			else: show_page(Page.CONFIRM)
		Page.CONTINUE:
			if records[cursor] in ["빈 슬롯","읽기 오류"]: error = "이어갈 수 있는 기록이 없습니다."
			else: start(cursor+1,false)
		Page.CONFIRM:
			if cursor==0: back()
			else: start(pending,true)
		Page.DELETE_CONFIRM:
			if cursor==0: back()
			else: delete_record()
		Page.DEVELOPER_CONFIRM:
			if cursor == 0:
				back()
			elif Campaign.enable_developer_mode():
				refresh_records()
				show_page(Page.CONTINUE,Campaign.DEVELOPER_SLOT - 1)
			else:
				error = "개발자 슬롯을 저장할 수 없습니다."
		Page.SETTINGS:
			if cursor==4: back()
			else: adjust(1)

func _input(event: InputEvent) -> void:
	if busy: return
	var key: bool = event is InputEventKey and event.pressed and not event.echo and not event.alt_pressed
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if key:
		if event.physical_keycode == KEY_BACKSLASH or event.keycode == KEY_BACKSLASH:
			if Campaign.developer_mode:
				Campaign.disable_developer_mode()
			elif page == Page.DEVELOPER_CONFIRM:
				back()
			else:
				developer_return_page = page
				developer_return_cursor = cursor
				show_page(Page.DEVELOPER_CONFIRM)
			get_viewport().set_input_as_handled()
			return
		match event.keycode:
			KEY_UP,KEY_DOWN:
				cursor = posmod(cursor + (-1 if event.keycode == KEY_UP else 1),rows.size())
				error = ""
			KEY_LEFT,KEY_RIGHT:
				if page == Page.SETTINGS and cursor < 4: adjust(-1 if event.keycode == KEY_LEFT else 1)
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: activate()
			KEY_ESCAPE: back()
			KEY_DELETE:
				if page == Page.CONTINUE: confirm_delete(cursor)
		return
	if not click and not event is InputEventMouseMotion: return
	var p: Vector2 = (event.position-origin)/factor
	if click and page != Page.MAIN and BACK.has_point(p):
		back()
		return
	for i in rows.size():
		if not bounds(i).has_point(p): continue
		if cursor != i: error = ""
		cursor = i
		if click:
			if page == Page.SETTINGS and i < 4: adjust(-1 if p.x < OPTION_CENTER else 1)
			elif page == Page.CONTINUE and delete_bounds(i).has_point(p) and records[i] != "빈 슬롯": confirm_delete(i)
			else: activate()
		return

func caption(p: Vector2, value: String, n: int, c: Color, face: Font = FACE) -> void:
	preload("res://ui_palette.gd").draw_caption(self,origin,factor,face,p,value,n,c,0,Color.TRANSPARENT)

func _draw() -> void:
	_draw_route()
	draw_set_transform(origin,0,Vector2.ONE * factor)
	WORDMARK.draw(self,Vector2(198,74),268.0)
	if page == Page.MAIN:
		_draw_main()
	else:
		_draw_submenu()
	if not error.is_empty(): caption(Vector2(62,455),error,15,DANGER)
	if Campaign.developer_mode:
		var speed: int = Campaign.DEVELOPER_SPEEDS[Campaign.developer_speed_index]
		caption(Vector2(315,496),"개발자 모드    [  %d×  ]" % speed,13,GOLD)

func _draw_route() -> void:
	draw_set_transform(atlas.position,0,atlas.size / DESIGN)
	var progress := -1
	if page in [Page.NEW,Page.CONTINUE]:
		progress = slot_progress[cursor]
	elif page in [Page.DELETE_CONFIRM,Page.CONFIRM]:
		progress = slot_progress[pending-1]
	for i in ROUTE.size():
		var point: Vector2 = ROUTE[i]
		var tint := GOLD if progress < 0 or i <= progress else DIM
		if i > 0:
			var a: Vector2 = ROUTE[i-1]
			var path := PackedVector2Array()
			for j in 33:
				var t := j / 32.0
				path.append(a.lerp(point,t) - Vector2(0,4*t*(1-t)*a.distance_to(point)*0.22))
			draw_polyline(path,Color(tint,0.83),0.95,true)
		for r in 6:
			draw_circle(point,4 + 1.8*r,Color(tint,0.08))
		draw_circle(point,6.7,Color(tint,0.84),false,0.85,true)
		draw_circle(point,3.4,tint,true,-1,true)
		draw_circle(point,1.8,WHITE,true,-1,true)
		if i == progress or progress == -1:
			var wave := fposmod(elapsed * 0.43 - 0.17 * i,1.0)
			draw_circle(point,7 + 15 * wave,Color(tint,(1.0-wave) * 0.78),false,1.1,true)

func _draw_main() -> void:
	var y := focus_y
	var left := 64.0
	draw_rect(Rect2(left,y-12,4,24),GOLD)
	draw_line(Vector2(83,y+20),Vector2(233,y+20),GOLD,1.35,true)
	draw_colored_polygon(PackedVector2Array([Vector2(218,y+20),Vector2(230,y+20),Vector2(224,y+23)]),GOLD)
	for i in rows.size():
		caption(Vector2(83,bounds(i).get_center().y+8),rows[i],23,WHITE if i == cursor else Color(WHITE,0.91))
	var footer := (size.y-origin.y) / factor - 45.0
	caption(Vector2(42,footer),"↑  ↓    이동",13,WHITE)
	caption(Vector2(135,footer),"ENTER    선택",13,WHITE)

func _draw_submenu() -> void:
	var titles := ["","새로하기","이어하기","설정","%02d번 기록을 덮어쓸까요?" % pending,"%02d번 슬롯을 삭제할까요?" % pending,"개발자 모드를 켤까요?"]
	var danger := page == Page.DELETE_CONFIRM
	caption(Vector2(62,141),titles[page],24,DANGER if danger else WHITE)
	if page in [Page.CONTINUE,Page.NEW]:
		caption(Vector2(187,140),"저장 슬롯 선택",14,DIM)
		_draw_slots()
	elif page == Page.SETTINGS:
		_draw_options()
	elif page == Page.DEVELOPER_CONFIRM:
		caption(Vector2(63,180),"모든 작전이 완료된 개발자 슬롯에 100,000 CR을 지급합니다.",15,WHITE)
		if FileAccess.file_exists(Campaign.DEVELOPER_SAVE):
			caption(Vector2(63,205),"기존 개발자 슬롯을 초기화합니다.",15,DANGER)
		_draw_confirmation()
	else:
		caption(Vector2(63,180),"진행한 작전과 기체, 크레딧, 강화 기록이 사라집니다.",15,WHITE)
		caption(Vector2(63,205),"이 작업은 되돌릴 수 없습니다.",15,DANGER)
		_draw_confirmation()
	var pointer := (get_local_mouse_position() - origin) / factor
	caption(Vector2(43,496),"ESC    뒤로",13,GOLD if BACK.has_point(pointer) else WHITE)
	if page == Page.CONTINUE and records[cursor] != "빈 슬롯":
		caption(Vector2(146,496),"DEL    슬롯 삭제",13,DIM)
	elif page == Page.SETTINGS:
		caption(Vector2(146,496),"←  →    변경",13,DIM)

func _draw_confirmation() -> void:
	draw_rect(Rect2(62,focus_y-10,3,21),GOLD)
	for i in rows.size():
		var c := GOLD if cursor == i else WHITE
		if i == 1 and page == Page.DELETE_CONFIRM: c = DANGER
		caption(Vector2(81,bounds(i).get_center().y+7),rows[i],20,c)

func _draw_slots() -> void:
	if page == Page.CONTINUE and slot_progress[cursor] >= 0 and detail == 1.0:
		_draw_next_mission(slot_progress[cursor])
	var pointer := (get_local_mouse_position() - origin) / factor
	for i in rows.size():
		var rect := bounds(i)
		var p := rect.position
		var active := cursor == i
		var c := GOLD if active else DIM
		draw_rect(rect,Color("102942eb") if active else Color("081a2ddc"))
		draw_rect(Rect2(p,Vector2(3,rect.size.y)),c)
		caption(p+Vector2(16,47),"%02d" % (i+1),28,c,NUM)
		var parts: PackedStringArray = rows[i].split("\n")
		if parts.size() > 1:
			caption(p+Vector2(65,31),parts[0],18,WHITE)
			caption(p+Vector2(161,30),"작전 %d / %d 완료" % [slot_progress[i], Campaign.MISSIONS.size()],13,c)
			caption(p+Vector2(65,56),parts[1],13,DIM)
		else:
			caption(p+Vector2(65,44),parts[0],17,DIM if parts[0] == "빈 슬롯" else DANGER)
		if page == Page.CONTINUE and records[i] != "빈 슬롯":
			var button := delete_bounds(i)
			if button.has_point(pointer): draw_rect(button,Color("663036"))
			draw_rect(button,Color(DANGER,0.6),false,1.0)
			caption(button.position+Vector2(15,20),"삭제",13,DANGER)

func _draw_next_mission(progress: int) -> void:
	var index := mini(progress,ROUTE.size()-1)
	var point: Vector2 = (atlas.position + ROUTE[index] * atlas.size / DESIGN - origin) / factor
	var label := "전 작전 완료" if progress == Campaign.MISSIONS.size() else "%02d   %s" % [index+1,Campaign.MISSIONS[index][0]]
	var width := FACE.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x + 26
	var p := point + Vector2(10 if index < 3 else -width-10,13)
	draw_rect(Rect2(p,Vector2(width,29)),Color("041425ef"))
	draw_rect(Rect2(p,Vector2(2,29)),GOLD)
	caption(p + Vector2(13,20),label,14,WHITE)

func _draw_options() -> void:
	var values := ["%d%%" % Campaign.volume,"%.2f" % Campaign.sensitivity,Campaign.display_text(),Campaign.pixel_effect_text()]
	draw_rect(Rect2(60,focus_y-23,348,46),Color("132e49cf"))
	draw_rect(Rect2(60,focus_y-23,3,46),GOLD)
	for i in rows.size():
		var y := bounds(i).get_center().y
		var c := GOLD if i == cursor else WHITE
		caption(Vector2(77,y+6),rows[i],17,c)
		if i >= values.size(): continue
		var x := OPTION_CENTER - FACE.get_string_size(values[i],HORIZONTAL_ALIGNMENT_LEFT,-1,16).x * 0.5
		caption(Vector2(x,y+6),values[i],16,c)
		for side in [-1,1]:
			var tip := Vector2(OPTION_CENTER + side * 74,y)
			draw_polyline(PackedVector2Array([tip-Vector2(side*5,5),tip,tip-Vector2(side*5,-5)]),c,1.6,true)
