extends Control
## One projection for the coast's height slices, reference points and entry beacon.
const L := preload("res://maps/coast/coast_layout.gd")
const Route := preload("res://maps/coast/relay_route.gd")
const Defense := preload("res://maps/coast/defense_layout.gd")
const City := preload("res://maps/coast/city_layout.gd")
const Elevator := preload("res://maps/coast/elevator_layout.gd")
const Finale := preload("res://maps/coast/finale_layout.gd")
const GOLD := Color("ffc26a")
const ICE := Color("a1e5ff")
const FONT := preload("res://art/fonts/Pretendard-Bold.otf")
const NUM := preload("res://art/fonts/Rajdhani-Bold.ttf")
const ANGLE := -0.27
const SCALE := 0.055
const MINI := Rect2(338,62,604,373)
const INK := Color("ddffed")
const BG := Color("091528")
const Wires := preload("res://wire_stage.gd")
# The hologram at the right: who each cue is about, [model, name, note]. "player" is the chosen jet.
const SUBJECT_AT := Vector2(826,243)
const SUBJECTS := [
	[["player"],["scout","정찰기","기지를 파괴할 때마다 증원"],["player"],["scout","정찰기","기지를 파괴할 때마다 증원"]],
	[["player"],["scout","정찰기","첫 공습의 선두"],["heavy","중형기","높은 내구도"],["heavy","중형기","높은 내구도"]],
	[["flagship","적 기함","도심 상공 장악"],["raider","돌격기","기함 보호막을 유지"],["flagship","적 기함","도심 상공 장악"],["flagship","적 기함","도심 상공 장악"]],
	[["player"],["raider","돌격기","빠른 조준과 선회"],["heavy","중장갑기","폭풍 중심 매복"],["scout","정찰기","폭풍벽 초계"]],
	[["player"],["dreadnought","드레드노트","고고도 지휘기"],["dreadnought","드레드노트","과열되면 피해 2배"],["dreadnought","드레드노트","고고도 지휘기"]],
]
const ASIDE := 92.0 # the map moves over this far to make room for it
const THREAT := Color("ff8274")
const OVERVIEW := 3
const ENTRIES := [Route.ENTRY,Defense.ENTRY,City.ENTRY,Elevator.ENTRY,Finale.ENTRY]
var projection: Transform2D
var principal: Vector2
var perspective := 0.0
var zoom := SCALE
var terrain := ShaderMaterial.new()
var markers := Control.new()
var instruments := Control.new()
var wires := Wires.new()
var backing := Control.new()
var shade := GradientTexture2D.new() # dims the map behind the hologram
var drawn := 0 # wireframes put on the map so far this frame
var elapsed := 0.0
var mission := 0
var stage := -1
var part := 0.0
var progress := 0.0
var expansion := 0.0
var tag_opacity := 1.0
var cameras := PackedVector3Array()
var briefing: bool:
	get: return stage >= 0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	var plane := ColorRect.new()
	plane.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(plane)
	plane.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	plane.material = terrain
	terrain.shader = preload("res://maps/coast/briefing_map.gdshader")
	terrain.set_shader_parameter("heights",ImageTexture.create_from_image(preload("res://maps/coast/height.res")))
	terrain.set_shader_parameter("span",L.HALF*2.0)
	for layer: Control in [markers,backing,wires,instruments]:
		if layer == wires:
			add_child(wires)
			continue
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(layer)
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		# The hangar fits the board to the window after creating the map.
		layer.set_deferred("oversampling_with_scale",CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED)
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5,0.5)
	shade.fill_to = Vector2(1.0,0.5)
	shade.width = 256
	shade.height = 256
	shade.gradient = Gradient.new()
	shade.gradient.set_color(0,Color("050f1d",0.93))
	shade.gradient.set_color(1,Color("050f1d",0.0))
	shade.gradient.add_point(0.62,Color("050f1d",0.86))
	backing.draw.connect(func(): if briefing: backing.draw_texture_rect(shade,Rect2(SUBJECT_AT-Vector2(160,150),Vector2(320,330)),false,Color(1,1,1,expansion)))
	markers.draw.connect(_overlay)
	instruments.draw.connect(_compass)

# Forward projection for all X/Z landmarks. The terrain shader inverts
# this same perspective divide before sampling the original height field.
func _ground(xz: Vector2) -> Vector2:
	var delta := projection*xz-principal
	return principal+delta/maxf(0.25,1.0-delta.y*perspective)

func _project(focus: Vector2, magnification: float) -> void:
	zoom = magnification
	projection = Transform2D(ANGLE,Vector2.ZERO).scaled(Vector2(zoom,zoom*0.52))
	var y := 327.0 if mission == 4 else 218.0
	principal = Vector2(size.x*0.5-ASIDE*expansion,lerpf(MINI.size.y*0.5+15,y,expansion))
	perspective = expansion/870.0
	projection.origin = principal - projection.basis_xform(focus)
	var inverse := projection.affine_inverse()
	terrain.set_shader_parameter("principal",principal)
	terrain.set_shader_parameter("perspective",perspective)
	terrain.set_shader_parameter("origin",inverse.origin)
	terrain.set_shader_parameter("axis_x",inverse.x)
	terrain.set_shader_parameter("axis_y",inverse.y)
	terrain.set_shader_parameter("extent",size)
	terrain.set_shader_parameter("expand",expansion)
	terrain.set_shader_parameter("relief",lerpf(0.5,1.22,expansion))
	markers.queue_redraw()
	instruments.queue_redraw()
	backing.queue_redraw()

func present(index: int) -> void:
	mission = index
	elapsed = 0.0
	stage = -1
	expansion = 0.0
	tag_opacity = 1.0
	markers.modulate.a = 1.0
	position = MINI.position
	size = MINI.size
	cameras = _shots()
	_project(Vector2.ZERO,SCALE)

# Camera keys contain the X/Z target in metres and the map scale. The
# overview is a fourth, stationary shot; replay starts from that framing.
func _shot(center: Vector2, scale_px: float) -> Vector3:
	return Vector3(center.x,center.y,scale_px)

func _shots() -> PackedVector3Array:
	match mission:
		0:
			return PackedVector3Array([
				_shot(Route.ENTRY.lerp(Route.GATES.back(),0.55),0.107),
				_shot(Route.SITES[2],0.127),
				_shot(Route.SITES.back().lerp(Route.EXIT,0.5),0.174),
				_shot(Route.ENTRY.lerp(Route.SITES.front(),0.53),0.094)])
		1:
			return PackedVector3Array([
				_shot(Defense.STATION.lerp(Defense.ENTRY,0.38),0.163),
				_shot(Defense.STATION.lerp(Defense.approach(0),0.40),0.194),
				_shot(Defense.STATION,0.148),_shot(Defense.STATION,0.122)])
		2:
			return PackedVector3Array([
				_shot(City.ENTRY.lerp(City.CENTER,0.55),0.134),
				_shot(City.CENTER.lerp(City.ENTRY,0.12),0.169),
				_shot(City.CENTER,0.191),
				_shot(City.CENTER,0.124)])
		3:
			return PackedVector3Array([
				_shot(Elevator.ENTRY.lerp(Elevator.FIXES[0],0.6),0.158),
				_shot(Elevator.FIXES[1],0.148),_shot(Elevator.CENTER,0.170),_shot(Elevator.FIXES[1],0.104)])
		_:
			return PackedVector3Array([
				_shot(Finale.ENTRY,0.109),_shot(Finale.CONTACT,0.157),
				_shot(Finale.CONTACT,0.202),_shot(Finale.ENTRY,0.123)])

func follow(step: int, progress: float, expand: float, replay: bool) -> void:
	stage = step
	self.progress = progress
	expansion = 1.0 if replay else expand
	position = MINI.position.lerp(Vector2.ZERO,expansion)
	size = MINI.size.lerp(Vector2(960,540),expansion)
	var start := cameras[OVERVIEW] if replay else _shot(Vector2.ZERO,SCALE)
	var blend := expand
	if step > 0:
		start = cameras[step-1]
		blend = smoothstep(0.0,1.0 if step == OVERVIEW else 0.32,progress)
	part = smoothstep(0.03,0.92,progress)
	var target := cameras[stage]
	# Let the camera clear the previous landmark before labelling the next.
	tag_opacity = smoothstep(0.06,0.23,progress)*(1.0-smoothstep(0.94,1.0,progress))
	if stage == 0:
		# A slight push along the initial leg keeps the moving cursor in view.
		target = target.lerp(_shot(ENTRIES[mission],target.z*0.65),0.22*(1.0-part))
		tag_opacity = smoothstep(0.72,1.0,expand)*(1.0-smoothstep(0.94,1.0,progress))
	elif stage == OVERVIEW:
		tag_opacity = smoothstep(0.66,0.94,progress)
	# Fade in the full route only after it clears the upper glass panels.
	markers.modulate.a = smoothstep(0.31,0.72,progress) if stage==OVERVIEW else 1.0
	if stage==2: markers.modulate.a *= 1.0-smoothstep(0.95,1.0,progress)
	var camera := start.lerp(target,blend)
	_project(Vector2(camera.x,camera.y),camera.z)

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	elapsed += dt
	markers.queue_redraw()
	instruments.queue_redraw()

func _tag(at: Vector2, offset: Vector2, caption: String, color: Color) -> void:
	if tag_opacity <= 0.0 or (briefing and not Rect2(24,64,700,313).has_point(at)): return
	var end := at + offset
	var sign_x := signf(offset.x)
	var width := FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x + 14.0
	if briefing:
		end.y = clampf(end.y,148.0 if end.x>665.0 or end.x<295.0 else 105.0,368.0)
		end.x = clampf(end.x,35+width if sign_x<0 else 35.0,716-width if sign_x>0 else 716.0)
	var left := end.x if sign_x > 0 else end.x - width
	color.a = tag_opacity
	markers.draw_line(at,end,Color(color,0.82*tag_opacity),1,true)
	if briefing:
		markers.draw_string_outline(FONT,Vector2(left+7,end.y-6),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13,2,Color("061322",tag_opacity))
	else:
		markers.draw_rect(Rect2(left,end.y-21,width,21),Color("061322",0.94*tag_opacity))
	markers.draw_line(end,end+Vector2(sign_x*width,0),color,1,true)
	markers.draw_string(FONT,Vector2(left+7,end.y-6),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)

# Move at a uniform distance along the projected route, even when adjacent
# gates are close together. This is a map cursor, not the flight controller.
func _trace(path: PackedVector2Array, t: float, color := GOLD) -> void:
	var length := 0.0
	for i in range(1,path.size()):
		length += path[i-1].distance_to(path[i])
	var left := length*t
	var trail := PackedVector2Array([path[0]])
	for i in range(1,path.size()):
		var a := path[i-1]
		var b := path[i]
		var segment := a.distance_to(b)
		if left > segment and i < path.size()-1:
			trail.append(b)
			left -= segment
			continue
		var tip := a.move_toward(b,left)
		var dir := a.direction_to(b)
		# Rotate through the corner while still passing through the exact gate.
		var turn := minf(12.0,segment*0.5)
		if i>1 and left<turn:
			var inbound := path[i-2].direction_to(a)
			dir = inbound.slerp(dir,0.5+0.5*smoothstep(0.0,turn,left))
		elif i<path.size()-1 and segment-left<turn:
			var outbound := b.direction_to(path[i+1])
			dir = dir.slerp(outbound,0.5*smoothstep(segment-turn,segment,left))
		if left > 0.01: trail.append(tip)
		if trail.size()>1:
			markers.draw_polyline(trail,Color(color,0.26),7.0,true)
			markers.draw_polyline(trail,color,2.3,true)
		_aircraft(tip,dir,color)
		break

func _aircraft(at: Vector2, dir: Vector2, tint: Color) -> void:
	markers.draw_set_transform(at,0,Vector2(1,0.52))
	markers.draw_circle(Vector2.ZERO,23,Color(tint,0.15))
	markers.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	_craft(Wires.PLAYER[Campaign.aircraft],at,dir,lerpf(30.0,50.0,expansion),INK)

# An aircraft as a wireframe flying over the map. It rocks its wings a little.
func _craft(title: String, at: Vector2, dir: Vector2, span: float, tint: Color) -> void:
	drawn += 1
	wires.put("map%d" % drawn,title,at,span,Wires.heading(dir,0.22*sin(elapsed*1.7+drawn),0.95),tint,true,markers.modulate.a)

func _subject() -> void:
	if not briefing:
		wires.hide_model("subject")
		return
	var entry: Array = SUBJECTS[mission][stage]
	var title: String = entry[0]
	var tint := THREAT
	var caption: String = "" if title == "player" else entry[1]
	var note: String = "" if title == "player" else entry[2]
	if title == "player":
		title = Wires.PLAYER[Campaign.aircraft]
		caption = Campaign.AIRCRAFT[Campaign.aircraft][0]
		note = "출격 기체"
		tint = ICE
	var big := title in ["dreadnought","flagship"]
	# It is drawn in from the nose, and stays as it is while the next cue is about the same one.
	var kept: bool = stage > 0 and SUBJECTS[mission][stage-1][0] == entry[0]
	var going: bool = stage < OVERVIEW and SUBJECTS[mission][stage+1][0] != entry[0]
	var build := 1.0 if kept else smoothstep(0.02,0.36,progress)
	if stage == 0: build *= expansion
	var alpha := smoothstep(0.2,0.8,build)
	if going:
		build *= 1.0-smoothstep(0.93,1.0,progress)
		alpha *= 1.0-smoothstep(0.93,1.0,progress)
	var hot := mission == 4 and stage == 2
	if hot: tint = THREAT.lerp(GOLD,smoothstep(0.15,0.45,progress))
	var base := SUBJECT_AT+Vector2(0,55)
	instruments.draw_set_transform(base,0,Vector2(1,0.36))
	instruments.draw_circle(Vector2.ZERO,88,Color(tint,0.05*alpha))
	instruments.draw_arc(Vector2.ZERO,88,0,TAU,72,Color(tint,0.5*alpha),1.2,true)
	instruments.draw_arc(Vector2.ZERO,60,0,TAU,60,Color(tint,0.2*alpha),1.0,true)
	for i in 24:
		var way := Vector2.from_angle(TAU*i/24.0+elapsed*0.12)
		instruments.draw_line(way*(90 if i%6 else 82),way*97,Color(tint,(0.4 if i%6 else 0.85)*alpha),1.0,true)
	instruments.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	var spin := elapsed*0.5+0.6
	wires.put("subject",title,SUBJECT_AT+Vector2(0,3*sin(elapsed*1.3)),196.0 if big else 150.0,Basis(Vector3.RIGHT,0.46)*Basis(Vector3.UP,spin),tint,false,build)
	var width := FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	instruments.draw_string(FONT,Vector2(SUBJECT_AT.x-width*0.5,base.y+55),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color(tint,alpha))
	width = FONT.get_string_size(note,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
	instruments.draw_string(FONT,Vector2(SUBJECT_AT.x-width*0.5,base.y+73),note,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color(INK,0.8*alpha))

func _focus(at: Vector2, tint: Color, radius := 16.0) -> void:
	var pulse := fmod(elapsed*0.82,1.0)
	markers.draw_arc(at,radius+18*pulse,0,TAU,48,Color(tint,0.68*(1.0-pulse)),1.3,true)
	for dir: Vector2 in [Vector2.ONE,Vector2(-1,1),Vector2(1,-1),-Vector2.ONE]:
		var corner := at+dir*radius
		var hook := PackedVector2Array([corner-Vector2(dir.x*7,0),corner,corner-Vector2(0,dir.y*7)])
		markers.draw_polyline(hook,BG,3.0,true)
		markers.draw_polyline(hook,tint,1.6,true)

func _relay_route() -> void:
	var line := PackedVector2Array([_ground(Route.ENTRY)])
	for gate: Vector2 in Route.GATES: line.append(_ground(gate))
	line.append(_ground(Route.SITES[0]))
	if stage != 2:
		markers.draw_polyline(line,BG,4.0,true)
		var route_ink := Color(GOLD,0.42) if stage in [0,1] else GOLD
		markers.draw_polyline(line,route_ink,1.8,true)
		for point in line:
			markers.draw_circle(point,2.4,route_ink,true,-1,true)
	var exit := _ground(Route.EXIT)
	if stage not in [0,1]:
		markers.draw_dashed_line(_ground(Route.SITES.back()),exit,ICE,1.6,5,true,true)
		markers.draw_arc(exit,6,0,TAU,30,ICE,2,true)
	var sites := PackedVector2Array()
	for xz: Vector2 in Route.SITES:
		var site := _ground(xz)
		sites.append(site)
		if stage==2 and xz!=Route.SITES.back(): continue
		markers.draw_rect(Rect2(site-Vector2(5,5),Vector2(10,10)),BG)
		markers.draw_rect(Rect2(site-Vector2(4,4),Vector2(8,8)),Color("ff7065"),false,2)
	if stage==0:
		_trace(line.slice(0,-1),part)
	elif stage==1:
		for i in sites.size():
			if part >= i*0.18:
				markers.draw_circle(sites[i],10,Color(THREAT,0.24))
		_focus(sites[mini(floori(part*sites.size()),sites.size()-1)],THREAT,13)
	elif stage==2:
		_trace(PackedVector2Array([sites[-1],exit]),part,ICE)
		_focus(exit,ICE)
	if stage in [2,OVERVIEW]:
		_tag(exit,Vector2(46,25),"예상 이탈 지점",ICE)
	if stage in [1,OVERVIEW]:
		_tag(sites[2],Vector2(-43,25),"중계 기지 %d곳" % Route.SITES.size(),THREAT)
	if stage in [0,OVERVIEW]:
		_tag(line[5],Vector2(46,-37),"%d m 이하" % Route.LIMIT,GOLD)

func _defense_route() -> void:
	var center := _ground(Defense.STATION)
	var tint := Color("58f4eb")
	var hostile := THREAT
	var entry := _ground(Defense.ENTRY)
	markers.draw_set_transform(center,0,Vector2(1,0.52))
	markers.draw_circle(Vector2.ZERO,53,Color(tint,0.12))
	markers.draw_arc(Vector2.ZERO,53,0,TAU,64,tint,1,true)
	markers.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	for bearing: int in Defense.BEARINGS:
		if stage==1 and bearing!=0: continue
		var start := _ground(Defense.approach(bearing))
		var axis := start.direction_to(center)
		var tip := center-axis*16
		var side := axis.orthogonal()*4
		var active := stage==2 or (stage==1 and bearing==0)
		var ink := Color(hostile,0.32) if stage in [0,1] and not active else hostile
		markers.draw_line(start,tip,BG,4,true)
		markers.draw_line(start,tip,ink,1.7,true)
		markers.draw_colored_polygon(PackedVector2Array([tip,tip-axis*9+side,tip-axis*9-side]),ink)
		if active:
			var lead := start.lerp(tip,part)
			markers.draw_line(start,lead,hostile,3,true)
			_craft("scout" if stage==1 else ["heavy","scout","raider","scout"][drawn%4],lead,axis,42,hostile)
	markers.draw_circle(center,9,BG)
	markers.draw_arc(center,7,0,TAU,6,tint,2,true)
	markers.draw_circle(center,3,tint)
	if stage==0:
		_trace(PackedVector2Array([entry,entry.lerp(center,0.75)]),part)
	if briefing:
		_focus(center,tint,18)
		_tag(center,Vector2(-64,-46),"해상 발전소",tint)
	if stage==1:
		_tag(_ground(Defense.approach(0)),Vector2(38,-25),"북쪽  ·  첫 공습",hostile)
	if stage in [2,OVERVIEW]:
		_tag(_ground(Defense.approach(90)),Vector2(35,-32),"적기 진입",hostile)

func _city_route() -> void:
	var center := _ground(City.CENTER)
	var route := PackedVector2Array([_ground(City.ENTRY),center])
	if stage != 2:
		markers.draw_polyline(route,BG,4,true)
		markers.draw_polyline(route,Color(GOLD,0.45) if stage in [0,1] else GOLD,1.8,true)
	var orbit := PackedVector2Array()
	for n in 49:
		orbit.append(_ground(City.CENTER+Vector2.RIGHT.rotated(TAU*n/48.0)*City.ORBIT))
	var hostile := THREAT
	markers.draw_polyline(orbit,hostile,1.5,true)
	markers.draw_circle(center,4,hostile)
	# The flagship on its round above the city.
	var round_at := elapsed*0.16
	var ship := _ground(City.CENTER+Vector2.RIGHT.rotated(round_at)*City.ORBIT)
	_craft("flagship",ship,ship.direction_to(_ground(City.CENTER+Vector2.RIGHT.rotated(round_at+0.05)*City.ORBIT)),lerpf(26.0,74.0 if stage==2 else 50.0,expansion),hostile)
	if stage==0: _trace(route,part)
	if stage in [1,2]: _focus(center,hostile,19)
	if stage in [0,1,2,OVERVIEW]:
		_tag(center,Vector2(35,-80),"도심  ·  적 기함",hostile)

func _elevator_zone() -> void:
	var center := _ground(Elevator.CENTER)
	var path := PackedVector2Array([_ground(Elevator.ENTRY)])
	for fix: Vector2 in Elevator.FIXES: path.append(_ground(fix))
	path.append(center)
	for arm in 4:
		var arc := PackedVector2Array()
		for i in 64:
			var t := i/63.0
			var angle := arm*PI*0.5+elapsed*0.18+t*3.8
			arc.append(_ground(Elevator.CENTER+Vector2.from_angle(angle)*(240+1450*t)))
		markers.draw_polyline(arc,Color(ICE,0.23),4,true)
	markers.draw_polyline(path,BG,4,true)
	markers.draw_polyline(path,GOLD,1.6,true)
	for i in Elevator.FIXES.size():
		var p := path[i+1]
		markers.draw_circle(p,10,BG)
		markers.draw_arc(p,10,0,TAU,32,GOLD,1.5,true)
		markers.draw_string(NUM,p+Vector2(-4,5),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,14,GOLD)
	if stage==0: _trace(path.slice(0,2),part)
	if stage==1: _trace(path.slice(1,4),part)
	if stage==2: _trace(path.slice(3),part)
	_focus(center,ICE,17)
	_tag(center,Vector2(40,-32),"폭풍의 눈",ICE)
	if stage in [1,OVERVIEW]: _tag(path[2],Vector2(-62,36),"신호 수신",GOLD)
	if stage==2:
		for i in 3:
			var d := Vector2.from_angle(i*TAU/3.0+elapsed*0.25)
			_craft("raider",center+d*48,-d,32,THREAT)

# Show the vertical separation from the relief without changing the X/Z grid.
func _finale_route() -> void:
	var red := Color("ff826e")
	var rise := lerpf(0.155,0.30,expansion)
	var entry := _ground(Finale.ENTRY)
	var contact := _ground(Finale.CONTACT)
	var top := contact+Vector2.UP*575.0*rise
	var layer := entry+Vector2.UP*500.0*rise
	var span := Vector2(103,32).lerp(Vector2(196,46),expansion)
	for end: int in [-1,1]:
		var at := Vector2.RIGHT*span.x*end
		markers.draw_dashed_line(entry+at,layer+at,Color(ICE,0.35),1,5)
	# The cloud ceiling is a translucent, contoured disc above the coast.
	for ring in 4:
		var path := PackedVector2Array()
		for j in 101:
			var angle := TAU*j/100.0
			var edge := 1.0+0.05*sin(angle*7.0)+0.025*cos(angle*13.0)
			path.append(layer+span*Vector2.from_angle(angle)*(edge-ring*0.09)-Vector2.UP*ring*6)
		markers.draw_colored_polygon(path,Color("56bbff",0.075))
		markers.draw_polyline(path,Color(ICE,0.66-ring*0.14),1.1,true)
	markers.draw_line(entry,top,BG,4,true)
	markers.draw_dashed_line(entry,top,GOLD,1.8,5,true,true)
	markers.draw_circle(entry,6,GOLD,false,1.6,true)
	markers.draw_circle(entry,2.5,GOLD)
	if stage==0:
		_trace(PackedVector2Array([entry,entry.lerp(top,0.62)]),part)
	elif stage in [1,2]:
		_aircraft(entry.lerp(top,0.52+0.035*sin(elapsed*2.1)),entry.direction_to(top),GOLD)
	else:
		var jet := entry.lerp(top,0.18+0.48*fmod(elapsed*0.35,1.0))
		_aircraft(jet,entry.direction_to(top),GOLD)
	var span_scale := 0.68+expansion*(zoom*11.0-0.68)
	# Head on to whoever comes up at it, turning a little from side to side.
	var sway := 0.5*sin(elapsed*0.55)
	var heat := smoothstep(0.15,0.45,part) if stage==2 else 0.0
	wires.put("boss","dreadnought",top+Vector2(0,2*sin(elapsed*1.1)),104.0*span_scale,Wires.heading(Vector2.DOWN.rotated(sway),-0.5*sway),red.lerp(GOLD,heat),false,markers.modulate.a)
	if stage==2:
		_focus(top,GOLD,52)
		_tag(top+Vector2(20,14),Vector2(67,69),"과열  ·  피해 2배",GOLD)
	_tag(top+Vector2(28*span_scale,0),Vector2(48,-28),"드레드노트",red)
	if stage in [-1,0,OVERVIEW]:
		_tag(entry,Vector2(47,27),"고고도 진입",GOLD)
	if stage in [0,OVERVIEW]:
		_tag(layer-Vector2(85,0),Vector2(-50,53),"구름층  %d m" % Finale.CLOUD_LINE,ICE)
	if stage in [1,OVERVIEW]:
		_tag(top-Vector2(36*span_scale,0),Vector2(-52,-16),"교전 고도  %d m" % Finale.ALTITUDE,red)

func _overlay() -> void:
	wires.clear()
	drawn = 0
	match mission:
		0: _relay_route()
		1: _defense_route()
		2: _city_route()
		3: _elevator_zone()
		4: _finale_route()
	if mission != 4 and stage not in [1,2]:
		_entry_beacon(_ground(ENTRIES[mission]))

func _entry_beacon(entry: Vector2) -> void:
	var pulse := fmod(elapsed*0.55,1.0)
	var beacon_scale := 0.34 if mission in [1,2,3] else 1.0
	markers.draw_set_transform(entry,0,Vector2(1,0.52)*beacon_scale)
	markers.draw_arc(Vector2.ZERO,12+62*pulse,0,TAU,80,Color(GOLD,0.9*(1-pulse)),1.5,true)
	for radius in [19,65]:
		markers.draw_arc(Vector2.ZERO,radius,0,TAU,80,Color(GOLD,0.57),1,true)
	markers.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	markers.draw_circle(entry,6,GOLD,false,1.5,true)
	markers.draw_circle(entry,3,GOLD)
	var top := entry-Vector2(0,20)*beacon_scale
	markers.draw_line(entry,top,GOLD,1,true)
	markers.draw_colored_polygon(PackedVector2Array([top,top+Vector2(-7,-12),top+Vector2(7,-12)]),GOLD)
	_tag(entry,Vector2(44,33),"진입 지점",GOLD)

func _compass() -> void:
	_subject()
	var north := (projection.basis_xform(Vector2.UP)).normalized()
	var compass := Vector2(size.x-40,50).lerp(Vector2(480,42),expansion)
	instruments.draw_arc(compass,15,0,TAU,48,Color(ICE,0.48),1,true)
	for i in 12:
		var tick := north.rotated(TAU*i/12.0)
		instruments.draw_line(compass+tick*15,compass+tick*(19 if i%3==0 else 17),Color(ICE,0.75),1,true)
	var wing := north.orthogonal()*3
	instruments.draw_colored_polygon(PackedVector2Array([compass+north*14,compass+wing,compass-north*3,compass-wing]),INK)
	instruments.draw_line(compass,compass-north*10,ICE,1,true)
	instruments.draw_string(NUM,compass+north*29+Vector2(-4,4),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,14,INK)
	var origin := Vector2(29,size.y-23).lerp(Vector2(36,369),expansion)
	# Horizontal scale varies with depth. Measure at the ruler's baseline.
	var bar := Vector2(zoom*1000*(1.0+(origin.y-principal.y)*perspective),0)
	instruments.draw_line(origin,origin+bar,ICE,1,true)
	for end: Vector2 in [origin,origin+bar]:
		instruments.draw_line(end,end-Vector2(0,5),ICE)
	instruments.draw_string(NUM,origin+Vector2(0,-8),"1 KM",HORIZONTAL_ALIGNMENT_LEFT,-1,13,ICE)
