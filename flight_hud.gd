extends Control

const Overlay := preload("res://flight_overlay.gd")
const Style := preload("res://flight_hud_style.gd")
const Glow := preload("res://flight_hud_glow.gd")
const GLASS_FONT := preload("res://art/fonts/Rajdhani-Bold.ttf")
const GLASS_INK := Color("#ddffed")
const Squad := preload("res://squadron.gd")
const Relay := preload("res://relay_operation.gd")
const Defense := preload("res://defense_operation.gd")
const City := preload("res://city_operation.gd")
const Elevator := preload("res://elevator_operation.gd")
const Finale := preload("res://finale_operation.gd")
const POWER := Color("62fff0")
const SPEED_AT := Vector2(310,337)
const ALT_AT := Vector2(650,337)
const OBJECTIVE_AT := Vector2(122,67)
const READOUT_LEFT := 32.0
const READOUT_RIGHT := 226.0
const READOUT_Y := 89.0
const STORES_AT := Vector2(887,478)
const RADAR := Vector2(72,471)
const RADIUS := 49.0
const CENTER := Style.SIZE*0.5
const RETURN_BUTTON := Rect2(304,327,208,40)
const RETRY_BUTTON := Rect2(522,327,135,40)
const REPORT_PANEL := Rect2(150,40,660,460)
const REPORT_RETURN := Rect2(263,444,210,38)
const REPORT_RETRY := Rect2(487,444,210,38)
const REPORT_FILL := Color("#0b1a26f2")
const TARGET_AREA := Rect2(44,116,872,292)

@export_range(0, 120) var air_specks := 48
@export_range(0.0, 1.0) var speck_opacity := 0.7

@export_group("UI Glow")
@export var glow_color := Color("#fff3d6"):
	set(value):
		glow_color = value
		_update_glow()
@export_range(0.0, 1.0, 0.01) var glow_strength := 0.34:
	set(value):
		glow_strength = value
		_update_glow()
@export_range(0.0, 8.0, 0.1) var glow_radius := 4.0:
	set(value):
		glow_radius = value
		_update_glow()

@onready var game = get_parent().get_parent()
@onready var pilot = game.get_node("View/Aircraft")
@onready var camera: Camera3D = game.get_node("View/Camera")
@onready var enemies = game.get_node("View/Drones")
@onready var shots = game.get_node("View/Shots")
@onready var world = game.get_node("View/World")
@onready var audio = game.get_node("View/Audio")
var show_instruments := true
var mission_shade: GradientTexture2D
var font := Style.KOREAN
var display_font := Style.DISPLAY
var scale_factor := 1.0
var origin := Vector2.ZERO
var surface: Control
var glow_material := ShaderMaterial.new()
var glow_passes: Dictionary[Control, Glow] = {}
var glow: Glow
var parts: Array[Control] = []
var contacts: Array[Node3D] = []
var tracked: Node3D
var locked: Node3D
var hud_scale := Vector2.ONE
var streaks := preload("res://air_streaks.gd").new()
const THREAT_RANGE := 600.0
const MISSILE_WARNING := 420.0  # a tracking missile this close raises the warning
const KAMIKAZE_WARNING := 220.0
# Off-screen arrows sit on this ellipse; it is wide and deep enough that arrows for
# fighters behind land below the player's jet instead of on top of it.
const THREAT_RING := Vector2(392,196)
const THREAT_AVOID := [Rect2(6,411,131,124),Rect2(820,433,135,96)]
const NOTICE_MS := 2200
var hit_from := Vector3.ZERO
var hit_ms := -100000
var notice_text := ""
var notice_tint := Style.AMBER
var notice_until := 0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glow_material.shader = Glow.SHADER
	_update_glow()
	_bind($FlightEffects,_effects)
	_bind($NavigationOverlay,_navigation)
	_bind($CombatOverlay,_combat,true)
	_bind($ObjectiveIndicator,_objective)
	_bind($Compass,_compass)
	_bind($SpeedIndicator,_speed)
	_bind($AltitudeIndicator,_altitude)
	_bind($RadarPanel,_radar)
	_bind($WeaponPanel,_weapons)
	_glass($SpeedIndicator,SPEED_AT)
	_glass($ObjectiveIndicator,OBJECTIVE_AT)
	_glass($AltitudeIndicator,ALT_AT)
	_glass($RadarPanel,RADAR,true)
	_glass($WeaponPanel,STORES_AT,true)
	_bind($WarningPanel,_warnings,true)
	_bind($ResultsPanel,_results,true)
	# Shared between campaign sorties and endless flights.
	enemies.wave_incoming.connect(_on_wave_incoming)
	enemies.flagship_arrived.connect(_on_flagship_arrived)
	enemies.flagship_left.connect(_on_flagship_left)
	enemies.bonus_awarded.connect(_on_bonus)
	enemies.player_hit.connect(_on_player_hit)
	enemies.flagship_phase.connect(_on_flagship_phase)
	enemies.escorts_launched.connect(_flash_notice.bind("기함 함재기 출격  ·  자폭기 주의",Style.DANGER,2600))
	redraw()
	resized.connect(redraw)

func _on_wave_incoming(zone: String, side: int) -> void:
	var where := "후방"
	if zone == "front": where = "정면"
	elif zone == "flank": where = "우측면" if side > 0 else "좌측면"
	elif side != 0: where = "우측 후방" if side > 0 else "좌측 후방"
	_flash_notice("적 편대 접근  ·  %s" % where,Style.AMBER)

func _on_flagship_phase(phase: int) -> void:
	if game.operation and game.operation.city:
		notice_until = 0
		return
	if phase == 2: _flash_notice("기함 2단계  ·  함재기·유도탄",Style.DANGER,3200)
	else: _flash_notice("기함 3단계  ·  고리 탄막 주의",Style.DANGER,3200)

func _on_flagship_arrived() -> void:
	_flash_notice("적 기함 출현  ·  %d초 안에 격침" % roundi(enemies.flagship_stay),Style.DANGER,3200)

func _on_flagship_left(sunk: bool) -> void:
	if not sunk: _flash_notice("적 기함 이탈",Style.BASE)

func _on_player_hit(_at: Vector3, from: Vector3) -> void:
	hit_from = from
	hit_ms = Time.get_ticks_msec()

func _on_bonus(reason: String, credits: int) -> void:
	if game.story_mode: return
	_flash_notice("%s  +%d CR" % [reason,credits],Style.AMBER)

func _flash_notice(text: String, tint: Color, duration := NOTICE_MS) -> void:
	notice_text = text
	notice_tint = tint
	notice_until = Time.get_ticks_msec()+duration

func _update_glow() -> void:
	if not glow_material or not glow_material.shader: return
	glow_material.set_shader_parameter("glow_color",glow_color)
	glow_material.set_shader_parameter("glow_strength",glow_strength)
	glow_material.set_shader_parameter("glow_radius",glow_radius)

func _bind(part: Control, paint: Callable, lit := false) -> void:
	parts.append(part)
	part.draw.connect(_paint.bind(part,paint))
	if lit:
		var pass_view := Glow.new()
		pass_view.name = "Glow"
		pass_view.material = glow_material
		part.add_child(pass_view)
		glow_passes[part] = pass_view

func _paint(part: Control, paint: Callable) -> void:
	surface = part
	glow = glow_passes.get(part)
	if glow: glow.begin(origin,scale_factor)
	surface.draw_set_transform(origin,0,Vector2.ONE*scale_factor)
	paint.call()

func redraw() -> void:
	scale_factor = minf(size.x/Style.SIZE.x,size.y/Style.SIZE.y)
	origin = (size-Style.SIZE*scale_factor)*0.5
	hud_scale = Style.SIZE/Vector2(camera.get_viewport().size)
	contacts = shots.active_contacts()
	locked = shots.locked
	tracked = shots.designated if is_instance_valid(shots.designated) and shots.designated.visible else locked
	if is_instance_valid(tracked) and not tracked.visible: tracked = null
	if game.operation and game.operation.city and not game.operation.city.guards.is_empty() and not tracked:
		tracked = game.operation.city.guards.front()
	elif game.operation and game.operation.defense:
		if not tracked: tracked = game.operation.defense.urgent
	elif (game.free_flight or game.training) and not is_instance_valid(tracked):
		var best := INF
		for contact in contacts:
			var distance: float = pilot.position.distance_squared_to(contact.position)
			if distance < best:
				best = distance
				tracked = contact
	var crashed: bool = not game.crash_reason.is_empty()
	var active: bool = not crashed and not enemies.cleared and not enemies.failed and enemies.hull > 0 and game.report.is_empty()
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var climbing: bool = active and game.operation != null and game.operation.finale != null and game.operation.finale.entering
	$CenterReticle.visible = active and captured and not climbing
	$CenterReticle.hit = enemies.hit_flash > 0.0
	$CenterReticle.queue_redraw()
	$FlightEffects.visible = not crashed
	$WarningPanel.visible = active and not game.settled and not climbing
	$ResultsPanel.visible = not active
	for part in [$NavigationOverlay,$CombatOverlay,$Compass,$SpeedIndicator,$AltitudeIndicator,$RadarPanel,$WeaponPanel]:
		part.visible = active and show_instruments and not climbing
	$CombatOverlay.visible = active and show_instruments
	$ObjectiveIndicator.visible = active and show_instruments and not climbing and (game.operation != null or enemies.flagship.visible)
	$WeaponPanel.visible = active and show_instruments and not game.training and not climbing
	for part in parts:
		part.queue_redraw()

func _input(event: InputEvent) -> void:
	if not game.settled or not $ResultsPanel.visible: return
	if game.operation and game.operation.flyover: return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and scale_factor > 0.0:
		var local: Vector2 = (get_global_transform_with_canvas().affine_inverse()*event.position-origin)/scale_factor
		if not game.report.is_empty():
			if REPORT_RETURN.has_point(local):
				get_viewport().set_input_as_handled()
				SceneWipe.go(Campaign.HANGAR)
			elif REPORT_RETRY.has_point(local):
				get_viewport().set_input_as_handled()
				SceneWipe.retry()
			return
		if RETURN_BUTTON.has_point(local):
			get_viewport().set_input_as_handled()
			SceneWipe.go(Campaign.HANGAR)
		elif (game.training or game.crash_reason.is_empty()) and RETRY_BUTTON.has_point(local):
			get_viewport().set_input_as_handled()
			SceneWipe.retry()

func _effects() -> void:
	if game.operation and game.operation.flyover: return
	if not game.settled:
		streaks.draw(surface,camera,pilot,world,game.flight_motion,camera.get("rush"),hud_scale,air_specks,speck_opacity)
	var cockpit: float = camera.get("cockpit_opacity")
	if cockpit > 0.0:
		var rim := PackedVector2Array([Vector2(0,270),Vector2(54,401),Vector2(120,451),Vector2(303,471),Vector2(349,496),Vector2(611,496),Vector2(657,471),Vector2(840,451),Vector2(906,401),Vector2(960,270),Vector2(960,540),Vector2(0,540)])
		surface.draw_colored_polygon(rim,Color(Color("#293644"),cockpit))
		surface.draw_polyline(rim,Color(Color("#8ba7aa"),cockpit),3.0)
	if enemies.contact_flash > 0:
		surface.draw_rect(Rect2(Vector2.ZERO,Style.SIZE),Color(Style.DANGER,enemies.contact_flash*0.1))
	_hit_feedback()

# Red glow on the screen edges, strongest on the side the hit came from, and a "-1" over the jet.
func _hit_feedback() -> void:
	var t := (Time.get_ticks_msec()-hit_ms)/700.0
	if t < 0.0 or t >= 1.0: return
	var fade := 1.0-t
	var side := Vector2.ZERO
	if hit_from != Vector3.ZERO:
		var local := camera.global_basis.inverse()*hit_from
		side = Vector2(local.x,-local.y)
		if side.length() < 0.2: side = Vector2.DOWN  # straight from behind: bottom edge
		side = side.normalized()
	var edges := [[Vector2.LEFT,Rect2(0,0,1,540),Vector2.RIGHT],[Vector2.RIGHT,Rect2(959,0,1,540),Vector2.LEFT],
		[Vector2.UP,Rect2(0,0,960,1),Vector2.DOWN],[Vector2.DOWN,Rect2(0,539,960,1),Vector2.UP]]
	for edge in edges:
		var weight := 0.25+0.75*maxf(0.0,side.dot(edge[0]))
		var inward: Vector2 = edge[2]
		var strip: Rect2 = edge[1]
		for i in 7:
			var band := Rect2(strip.position+inward*i*9.0,strip.size+inward.abs()*9.0)
			if inward.x < 0.0 or inward.y < 0.0: band.position += inward*8.0
			surface.draw_rect(band,Color(Style.DANGER,0.42*weight*fade*(1.0-i/7.0)))
	if camera.is_position_behind(pilot.position): return
	var jet := camera.unproject_position(pilot.position)*hud_scale
	var rise := Vector2(26,-24-36.0*t)
	_display("-1",jet+rise,24,Color(Style.DANGER,fade))
	_caption("HULL  %d / %d" % [enemies.hull,enemies.max_hull],jet+rise+Vector2(26,-2),11,Color(Style.DANGER,fade))

func _glass(part: Control, anchor: Vector2, lower := false) -> void:
	var pane := ShaderMaterial.new()
	pane.shader = preload("res://hud_glass.gdshader")
	pane.set_shader_parameter("side",signf(anchor.x-CENTER.x))
	pane.set_shader_parameter("lower",lower)
	pane.set_shader_parameter("upper",anchor.y < CENTER.y)
	part.material = pane
	var fit := func():
		var unit := maxf(0.01,minf(size.x/Style.SIZE.x,size.y/Style.SIZE.y))
		pane.set_shader_parameter("center_px",size*0.5+(anchor-CENTER)*unit)
		pane.set_shader_parameter("unit",unit)
	resized.connect(fit)
	fit.call()

func _instrument(value: String, at: Vector2, pixels: int, tint := GLASS_INK) -> void:
	var width := GLASS_FONT.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	var left := at-Vector2(width*0.5,0)
	Style.caption(surface,origin,scale_factor,GLASS_FONT,left,value,pixels,tint,true)

func _compass() -> void:
	var degrees := posmod(roundi(-rad_to_deg(pilot.heading)),360)
	for tick in range(-7,9):
		var value := posmod(degrees-degrees%5+tick*5,360)
		var x := CENTER.x+(tick*5-degrees%5)*2.3
		if absf(x-CENTER.x) > 83.0: continue
		var top := 23 if value%15 == 0 else 26
		surface.draw_line(Vector2(x,30),Vector2(x,top),Style.SHADOW,2.0,true)
		surface.draw_line(Vector2(x,30),Vector2(x,top),GLASS_INK,0.95,true)
	_triangle(Vector2(CENTER.x,33),Vector2.UP,4.0,GLASS_INK)
	_instrument("%03d" % degrees,Vector2(CENTER.x,47),13)

func _speed() -> void:
	var speed := roundi(pilot.speed*Campaign.KMH/5.0)*5
	_instrument("SPD",SPEED_AT-Vector2(0,2),13)
	_instrument(str(speed),SPEED_AT+Vector2(0,11),15)

func _altitude() -> void:
	_instrument("ALT",ALT_AT-Vector2(0,2),13)
	_instrument("%03d" % roundi(pilot.position.y),ALT_AT+Vector2(0,11),15)

func _radar_offset(at: Vector3) -> Vector2:
	var relative: Vector3 = (at-pilot.position).rotated(Vector3.UP,-pilot.heading)
	if game.operation and game.operation.defense:
		return Vector2(relative.x,relative.z)*(RADIUS/1900.0)
	if game.operation and game.operation.city:
		return Vector2(relative.x,relative.z)*(RADIUS/1300.0)
	return Vector2(relative.x,relative.z)*(RADIUS/Squad.RADAR_RANGE)

func _radar() -> void:
	var line := Color(GLASS_INK,0.42)
	surface.draw_circle(RADAR,RADIUS,Color("#05171e75"),true,-1.0,true)
	surface.draw_arc(RADAR,RADIUS,0,TAU,80,Color(GLASS_INK,0.77),1.0,true)
	surface.draw_arc(RADAR,RADIUS*0.52,0,TAU,48,line,0.7,true)
	for axis in [Vector2.RIGHT,Vector2.DOWN]:
		surface.draw_line(RADAR-axis*RADIUS,RADAR+axis*RADIUS,line,0.65,true)
	var squad: Squad = game.squadron
	if game.operation and game.operation.elevator and not game.operation.elevator.in_eye:
		var beacon := RADAR+_radar_offset(game.operation.elevator.waypoint()).limit_length(RADIUS-6)
		surface.draw_arc(beacon,5,0,TAU,6,POWER,1.5,true)
		surface.draw_circle(beacon,1.5,POWER)
	if game.operation and game.operation.city:
		var city: City = game.operation.city
		if city.phase == City.Phase.APPROACH:
			var goal := RADAR+_radar_offset(city.waypoint()).limit_length(RADIUS-5)
			surface.draw_dashed_line(RADAR,goal,Color(Style.AMBER,0.85),1.3,4,true,true)
			_diamond(goal,4,Style.AMBER)
		elif city.phase == City.Phase.FLAGSHIP:
			var town := RADAR+_radar_offset(city.waypoint())
			if town.distance_to(RADAR)<RADIUS-11:
				surface.draw_arc(town,City.Layout.ORBIT*RADIUS/1300.0,0,TAU,32,Color(POWER,0.7),1,true)
			var ship := RADAR+_radar_offset(enemies.flagship.position).limit_length(RADIUS-5)
			surface.draw_arc(ship,5,0,TAU,6,Style.DANGER,1.6,true)
	if game.operation and game.operation.defense:
		var center := RADAR+_radar_offset(Defense.CENTER).limit_length(RADIUS-5)
		surface.draw_arc(center,5,0,TAU,6,POWER,1.6,true)
		for jet in contacts:
			if jet.passing: continue
			var blip := RADAR+_radar_offset(jet.position).limit_length(RADIUS-3)
			surface.draw_line(blip,blip.move_toward(center,8),Style.DANGER,1.25,true)
	if game.operation and game.operation.relay:
		var relay: Relay = game.operation.relay
		var at := relay.waypoint()
		if relay.phase == Relay.Phase.LOW:
			var path := PackedVector2Array([RADAR])
			for i in range(relay.gate,Relay.Route.GATES.size()):
				var offset := _radar_offset(Relay.Route.point(Relay.Route.GATES[i]))
				path.append(RADAR+offset.limit_length(RADIUS-3))
				if offset.length() >= RADIUS: break
			surface.draw_polyline(path,Color(GLASS_INK,0.7),1,true)
		_diamond(RADAR+_radar_offset(at).limit_length(RADIUS-4),4,Style.AMBER)
	if squad:
		for member in squad.members: _friendly_blip(member,Squad.FRIEND)
		for guest in get_tree().get_nodes_in_group("allied_flight"):
			if guest is Node3D: _friendly_blip(guest,Squad.SIGNAL)
		for ping in [squad.report,squad.goal,squad.warning]:
			if ping:
				var pos := RADAR+_radar_offset(ping.point).limit_length(RADIUS-4)
				surface.draw_arc(pos,4.5+0.5*sin(squad.clock*6.0),0,TAU,24,ping.tint,1.25,true)
	for enemy in contacts:
		var offset := _radar_offset(enemy.position)
		if offset.length() > RADIUS: continue
		var spot := RADAR+offset.limit_length(RADIUS-3)
		if enemy == tracked:
			_diamond(spot,3.5,Style.AMBER)
		else:
			var hot: bool = enemy == enemies.attacker or _pressing(enemy,pilot.position.distance_to(enemy.position))
			surface.draw_circle(spot,2.0,Style.DANGER if hot else Style.MUTED,true,-1.0,true)
	_triangle(RADAR,Vector2.UP,5.0,GLASS_INK)

func _friendly_blip(jet: Node3D, tint: Color) -> void:
	if not jet.is_visible_in_tree(): return
	var offset := _radar_offset(jet.global_position)
	if offset.length() > RADIUS: return
	# Spread close contacts around the leader while preserving their bearings.
	if offset.length() < 20.0:
		offset = offset.normalized()*(20.0*pow(offset.length()/20.0,0.32))
	var pos := RADAR+offset.limit_length(RADIUS-2)
	surface.draw_rect(Rect2(pos-Vector2(1.5,1.5),Vector2(3,3)),tint)

func _weapons() -> void:
	var store = shots.secondary
	_instrument("GUN",STORES_AT+Vector2(-26,-5),13)
	_instrument("FIRE" if shots.cannon_held else "RDY",STORES_AT+Vector2(25,-5),13)
	surface.draw_line(STORES_AT-Vector2(39,0),STORES_AT+Vector2(39,0),Color(GLASS_INK,0.8),1.0,true)
	_instrument("MSL" if store.guided else "RKT",STORES_AT+Vector2(-26,16),13)
	_instrument("%02d" % store.ammunition,STORES_AT+Vector2(25,17),17,GLASS_INK if store.ammunition else Style.DANGER)
	if _missile_locked(): _instrument("LOCK",STORES_AT+Vector2(0,15),10,Style.AMBER)

func _navigation() -> void:
	if game.operation and game.operation.relay:
		_relay_navigation(game.operation.relay)
	if game.operation and game.operation.defense:
		_defense_navigation(game.operation.defense)
	if game.operation and game.operation.city:
		_city_navigation(game.operation.city)
# One soft, cached shadow behind the whole readout for sunlit clouds.
func _mission_shadow() -> void:
	if not mission_shade:
		mission_shade = GradientTexture2D.new()
		mission_shade.width = 160
		mission_shade.height = 80
		mission_shade.fill = GradientTexture2D.FILL_RADIAL
		mission_shade.fill_from = Vector2(0.5,0.5)
		mission_shade.fill_to = Vector2(1.0,0.5)
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0,0.43,0.62,1.0])
		gradient.colors = PackedColorArray([Color.WHITE,Color.WHITE,Color(Color.WHITE,0.76),Color(Color.WHITE,0.0)])
		gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		mission_shade.gradient = gradient
	surface.draw_texture_rect(mission_shade,Rect2(-123,-62,480,244),false,Color("#031932",0.37))

# Project the local readouts only. The entry caption and world markers
# remain in screen space. HULL never shares a line with mission progress.
func _objective() -> void:
	if scale_factor <= 0.0: return
	var op = game.operation
	if not op and (game.story_mode or not enemies.flagship.visible): return
	_mission_shadow()
	if op:
		_objective_text("M%02d" % (op.index+1),Vector2(READOUT_LEFT,41),16,GLASS_INK,GLASS_FONT)
		_glass_rule(Vector2(65,31),Vector2(65,41))
		_objective_text(op.spec[0],Vector2(73,41),12)
	elif not game.squadron:
		_objective_text("적 기함  ·  %d단계" % enemies.flagship.phase,Vector2(READOUT_LEFT,41),12)
	var hull_color := Style.DANGER if enemies.critical_hull() else (Style.AMBER if enemies.hull * 2 <= enemies.max_hull else GLASS_INK)
	_objective_text("HULL  %02d" % enemies.hull,Vector2(READOUT_RIGHT,41),15,hull_color,GLASS_FONT,true)
	_glass_rule(Vector2(READOUT_LEFT,48),Vector2(READOUT_RIGHT,48))
	var bar := Rect2(READOUT_RIGHT-56,46,56,4)
	surface.draw_rect(bar,Style.SHADOW)
	bar.size.x *= float(enemies.hull)/enemies.max_hull
	surface.draw_rect(bar,hull_color)
	if not op: _flagship_panel()
	elif op.relay: _relay_panel(op.relay)
	elif op.defense: _defense_panel(op.defense)
	elif op.city: _city_panel(op.city)
	elif op.elevator: _elevator_panel(op.elevator)
	elif op.finale: _finale_panel(op.finale)

func _glass_rule(a: Vector2, b: Vector2) -> void:
	surface.draw_line(a,b,Style.SHADOW,1.8,true)
	surface.draw_line(a,b,Color(GLASS_INK,0.86),0.85,true)

# Measure and draw at the same pixel size before the glass shader projects
# the glyphs. Return the opposite edge in HUD units for mixed-script labels.
func _objective_text(value: String, at: Vector2, pixels: int, tint := GLASS_INK, face: Font = Style.KOREAN, right := false) -> float:
	var pos := (origin + at*scale_factor).round()
	var height := maxi(1,roundi(pixels*scale_factor))
	var width := 0.0
	var offsets := PackedVector2Array()
	# Rajdhani's digits are proportional. Give each the width of an 8 so
	# the decimal point, colon, slash and adjacent labels stay still.
	if face == GLASS_FONT:
		var cell := face.get_char_size("8".unicode_at(0),height).x
		for i in value.length():
			var code := value.unicode_at(i)
			var advance := face.get_char_size(code,height).x
			var slot := cell if code>=48 and code<=57 else advance
			offsets.append(Vector2(width+(slot-advance)*0.5,0))
			width += slot
	else:
		width = face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,height).x
	if right: pos.x -= width
	var shadow := Color("#041120")
	var soft := maxi(2,roundi(2.25*scale_factor))
	var rim := maxi(1,roundi(scale_factor*0.85))
	var drop := Vector2.DOWN*scale_factor
	surface.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	if offsets.is_empty():
		surface.draw_string_outline(face,pos+drop,value,HORIZONTAL_ALIGNMENT_LEFT,-1,height,soft,Color(shadow,0.32))
		surface.draw_string_outline(face,pos,value,HORIZONTAL_ALIGNMENT_LEFT,-1,height,rim,Color(shadow,0.86))
		surface.draw_string(face,pos,value,HORIZONTAL_ALIGNMENT_LEFT,-1,height,tint)
	else:
		for i in offsets.size():
			offsets[i] = (pos+offsets[i]).round()
			surface.draw_char_outline(face,offsets[i]+drop,value[i],height,soft,Color(shadow,0.32))
		for i in offsets.size():
			surface.draw_char_outline(face,offsets[i],value[i],height,rim,Color(shadow,0.86))
		for i in offsets.size():
			surface.draw_char(face,offsets[i],value[i],height,tint)
	surface.draw_set_transform(origin,0,Vector2.ONE*scale_factor)
	return (pos.x-origin.x+(0.0 if right else width))/scale_factor

func _mission_goal(title: String, value: String, label := "", tint := GLASS_INK) -> void:
	_objective_text(title,Vector2(READOUT_LEFT,70),15)
	var edge := _objective_text(value,Vector2(READOUT_RIGHT,70),21,tint,GLASS_FONT,true)
	if not label.is_empty():
		_objective_text(label,Vector2(edge-6,69),12,tint,Style.KOREAN,true)

func _mission_left(label: String, value := "", tint := GLASS_INK) -> void:
	var edge := _objective_text(label,Vector2(READOUT_LEFT,READOUT_Y),12,tint)
	if not value.is_empty():
		_objective_text(value,Vector2(edge+6,READOUT_Y),15,tint,GLASS_FONT)

func _mission_right(label: String, value := "", tint := GLASS_INK, suffix := "") -> void:
	var edge := READOUT_RIGHT
	if not suffix.is_empty():
		edge = _objective_text(suffix,Vector2(edge,READOUT_Y),12,tint,Style.KOREAN,true)-2
	if not value.is_empty():
		edge = _objective_text(value,Vector2(edge,READOUT_Y),16,tint,GLASS_FONT,true)-6
	if not label.is_empty():
		_objective_text(label,Vector2(edge,READOUT_Y),12,tint,Style.KOREAN,true)

func _elevator_panel(op: Elevator) -> void:
	if op.in_eye:
		_mission_goal(op.objective(),"%02d" % (enemies.remaining+enemies.wave_queue.size()),"남은 적기")
	else:
		_mission_goal(op.objective(),"%d m" % roundi(pilot.position.distance_to(op.waypoint())))
	_mission_left("신호 수신","%d / 3" % op.stage)
	_mission_right("적기","%02d" % enemies.remaining)

func _elevator_callout(op: Elevator) -> void:
	if not op.in_eye:
		_training_waypoint(op.waypoint(),op.objective(),POWER,true)
	if op.message_left>0:
		_centered(op.message,480,141,14,GLASS_INK)

func _city_navigation(city: City) -> void:
	if not city.guards.is_empty():
		for jet in contacts:
			var p := _project(jet.position)
			if not TARGET_AREA.has_point(p): continue
			if jet in city.guards:
				_centered("호위기",p.x,p.y+31,12,Style.AMBER)
			if jet != tracked:
				_diamond(p,5,Style.SHADOW)
				_diamond(p,3,Style.DANGER)
		return
	var boss := city.phase == City.Phase.FLAGSHIP
	if boss and tracked == enemies.flagship: return
	var at: Vector3 = enemies.flagship.position if boss else city.waypoint()
	var word := "적 기함" if boss else "도심"
	var point := _project(at)
	var tint := Style.DANGER if boss else Style.AMBER
	if Rect2(84,162,792,225).has_point(point):
		_brackets(point,true,tint,17)
		_centered(word,point.x,point.y-26,12,tint)
	else:
		var bearing := _edge_bearing(at)
		var edge := CENTER+bearing*Vector2(337,158)
		if edge.x<271: edge.y = maxf(edge.y,175)
		_threat_arrow(edge,bearing,16,Style.SHADOW)
		_threat_arrow(edge,bearing,12,tint)
		_centered(word,edge.x,edge.y+(21 if bearing.y>0 else -14),12,tint)

func _city_panel(city: City) -> void:
	if city.phase == City.Phase.FLAGSHIP:
		var ship := city.fleet.flagship
		var hp := "%d%%" % ceili(100.0*ship.hp/ship.durability)
		var seconds := ceili(maxf(0.0,enemies.flagship_stay))
		if ship.shielded:
			_mission_goal("기함 보호 중","%02d" % city.guards.size(),"호위기",Style.AMBER)
			_mission_left("기함 내구도",hp)
		else:
			_mission_goal("적 기함 격파",hp,"내구도")
			_mission_left("기함 %d단계" % ship.phase)
		_mission_right("이탈까지",_clock(seconds),Style.DANGER if seconds<=30 else GLASS_INK)
		return
	_mission_goal("기함 접근","%d m" % roundi(city.distance()))

func _defense_navigation(defense: Defense) -> void:
	var point := _project(defense.station.position+Vector3.UP*Defense.Station.RING_HEIGHT)
	var distance := roundi(pilot.position.distance_to(Defense.CENTER))
	if Rect2(85,164,790,262).has_point(point):
		var above := maxf(169,point.y-21)
		# Keep the marker over the tower but clear of the reticle and the wings.
		var dx := absf(point.x-CENTER.x)
		var limit := lerpf(201,302,smoothstep(62,120,dx))
		above = lerpf(minf(above,limit),above,smoothstep(207,242,dx))
		var spot := Vector2(point.x,above)
		surface.draw_arc(spot,7,0,TAU,6,Style.SHADOW,4,true)
		surface.draw_arc(spot,7,0,TAU,6,POWER,2,true)
		_centered("발전소  %d m" % distance,spot.x,spot.y-12,12,POWER)
	else:
		var bearing := _edge_bearing(Defense.CENTER)
		var edge := CENTER+bearing*Vector2(337,158)
		if edge.x<271: edge.y = maxf(edge.y,169)
		_threat_arrow(edge,bearing,14,Style.SHADOW)
		_threat_arrow(edge,bearing,10,POWER)
		_centered("발전소  %d m" % distance,edge.x,edge.y+(20 if bearing.y>0 else -13),12,POWER)
	for jet in contacts:
		if jet.passing: continue
		var pos := _project(jet.position)
		if not TARGET_AREA.has_point(pos):
			if jet == defense.urgent and jet != tracked: _training_waypoint(jet.position,"요격",Style.DANGER)
			continue
		if jet != tracked: _diamond(pos,4,Style.DANGER)
		if jet == defense.urgent:
			var eta := ceili(defense.seconds_to_fire)
			var label := "공격 중" if eta == 0 else "요격   %d초" % eta
			_centered(label,pos.x,pos.y+31,12,Style.DANGER if eta<7 else Style.BASE)

func _defense_panel(defense: Defense) -> void:
	var health := defense.integrity
	var tint := GLASS_INK if health>55 else (Style.AMBER if health>25 else Style.DANGER)
	if defense.hit_left>0.0: tint = Style.DANGER
	_mission_goal("발전소 방어","%d%%" % health,"내구도",tint)
	_mission_left("공습","%d / %d" % [defense.wave,Defense.WAVES.size()])
	if defense.urgent:
		var eta := ceili(defense.seconds_to_fire)
		if eta==0: _mission_right("발전소 공격 중","",Style.DANGER)
		else: _mission_right("공격까지",str(eta),Style.AMBER if eta<7 else GLASS_INK,"초")
	elif not defense.next_raid.is_empty():
		var raid := defense.next_raid
		var next := maxi(0,ceili(raid[0]-game.survival_seconds))
		_mission_right("%s쪽 진입까지" % Defense.DIRECTION[raid[1]],str(next),GLASS_INK,"초")
	else:
		_mission_right("공습 종료 확인 중")

func _defense_callout(defense: Defense) -> void:
	if defense.hit_left>0:
		_centered("발전소 피격  ·  내구도 %d%%" % defense.integrity,480,81,15,Style.DANGER)
	elif defense.message_left>0:
		_centered(defense.message,480,81,15,GLASS_INK)
	elif pilot.position.distance_to(Defense.CENTER)>1650:
		_centered("방어 구역에서 멀어지는 중  ·  발전소로 복귀하세요",480,81,14,Style.AMBER)

func _relay_navigation(relay: Relay) -> void:
	var at := relay.waypoint()
	var point := _project(at)
	var tint := GLASS_INK
	var word := "이탈"
	if relay.phase == Relay.Phase.EXIT:
		tint = POWER
	if relay.phase == Relay.Phase.LOW:
		word = "진입" if relay.gate == 0 else "경유 %02d" % (relay.gate+1)
		if relay.gate>0 and relay.gate+1<Relay.Route.GATES.size() and relay.distance()<275.0:
			var prev: Vector2 = Relay.Route.GATES[relay.gate-1]
			var turn: Vector2 = Relay.Route.GATES[relay.gate]
			var next: Vector2 = Relay.Route.GATES[relay.gate+1]
			var bend := (turn-prev).angle_to(next-turn)
			if absf(bend)>0.45:
				word += "  › 우선회" if bend>0 else "  ‹ 좌선회"
		# Preview turns without another opaque marker over the flight line.
		for i in range(relay.gate+1,mini(relay.gate+3,Relay.Route.GATES.size())):
			var ahead := _project(Relay.Route.point(Relay.Route.GATES[i]))
			if TARGET_AREA.has_point(ahead) and ahead.distance_to(point)>22:
				_diamond(ahead,5,Style.SHADOW)
				_diamond(ahead,3,GLASS_INK)
	elif relay.phase == Relay.Phase.STRIKE:
		word = "기지 "+relay.focus.code
		tint = Style.AMBER
		if locked == relay.focus: word += "   LOCK"
	if not Rect2(98,150,764,232).has_point(point):
		_training_waypoint(at,word,tint)
		return
	var radius := 14.0
	if relay.phase == Relay.Phase.STRIKE:
		radius = clampf(5700.0/maxf(1.0,pilot.position.distance_to(at)),14,48)
		var bar := Rect2(point+Vector2(-24,radius+6),Vector2(48,4))
		surface.draw_rect(bar.grow(1),Style.SHADOW)
		bar.size.x *= float(relay.focus.hp)/relay.focus.MAX_HP
		surface.draw_rect(bar,tint)
	_brackets(point,true,tint,radius)
	var baseline := point.y-radius-6
	if absf(point.x-CENTER.x)<90 and absf(baseline-CENTER.y)<27:
		baseline = CENTER.y-28
	_centered("%s   %d m" % [word,roundi(pilot.position.distance_to(at))],point.x,baseline,12,tint)

func _relay_panel(relay: Relay) -> void:
	if relay.phase == Relay.Phase.LOW:
		_mission_goal("저고도 침투","%02d / %02d" % [relay.gate,Relay.Route.GATES.size()])
		var high: bool = relay.inside_zone and pilot.position.y > Relay.Route.LIMIT
		_mission_left("고도","%d / %d m" % [roundi(pilot.position.y),Relay.Route.LIMIT],Style.DANGER if high else GLASS_INK)
		if high or relay.exposure>0.0:
			_mission_right("발각도","%d%%" % floori(100*relay.exposure),Style.DANGER if high else Style.AMBER)
		else:
			_mission_right("미발각" if relay.inside_zone else "진입 전")
		return
	if relay.phase == Relay.Phase.STRIKE:
		_mission_goal("중계 기지 파괴","%02d / %02d" % [relay.destroyed,relay.cores.size()])
	else:
		_mission_goal("해상 이탈","%.1f km" % (relay.distance()/1000.0))
	var level := relay.destroyed
	var tint := Style.DANGER if level>=4 else (Style.AMBER if level>=2 else GLASS_INK)
	_mission_left("위험 %d단계" % level if level else "미발각","",tint)
	_mission_right("적기","%02d" % enemies.remaining)

func _relay_callout(relay: Relay) -> void:
	if relay.phase == Relay.Phase.LOW and relay.inside_zone and pilot.position.y > Relay.Route.LIMIT:
		_centered("고도 초과   ·   %.1f초 내에 하강하세요" % ((1.0-relay.exposure)*Relay.EXPOSURE_TIME),480,83,16,Style.DANGER)
	elif relay.message_left>0 and not enemies.attacker and enemies.burst_flash<=0 and not audio.rear_threat:
		_centered(relay.message,480,83,15,GLASS_INK)

func _training_waypoint(destination: Vector3, label: String, tint := Style.AMBER, spatial := false) -> void:
	var zone := Rect2(132,142,696,233)
	var point := _project(destination)
	if zone.has_point(point):
		_brackets(point,true,tint)
	else:
		var bearing := _edge_bearing(destination)
		var spread := Vector2(294,99)
		var edge := CENTER+bearing/maxf(absf(bearing.x)/spread.x,absf(bearing.y)/spread.y)
		point = edge-bearing*16.0
		_threat_arrow(edge,bearing,11.0,Style.SHADOW)
		_threat_arrow(edge,bearing,8.0,tint)
	var distance := roundi(Vector2(pilot.position.x-destination.x,pilot.position.z-destination.z).length())
	if spatial: distance = roundi(pilot.position.distance_to(destination))
	var caption := "%s  ·  %d m" % [label,distance]
	var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x
	var at := Vector2(clampf(point.x-width*0.5,64.0,896.0-width),point.y-17.0)
	for instrument: Vector2 in [SPEED_AT,ALT_AT]:
		if Rect2(at-Vector2(0,11),Vector2(width,14)).intersects(Rect2(instrument-Vector2(22,17),Vector2(44,34))):
			at.y = instrument.y - 22
	_caption(caption,at,11,tint)

func _finale_panel(op: Finale) -> void:
	var phase: int = op.boss.phase
	_mission_goal("드레드노트","%d%%" % ceili(100.0*op.hull_share),"체력")
	_mission_left("%d단계 · %s" % [phase,Finale.TITLES[phase-1]])
	# The hull bar, with a notch where each phase ends.
	var bar := Rect2(READOUT_LEFT,98,READOUT_RIGHT-READOUT_LEFT,4)
	surface.draw_rect(bar.grow(1),Style.SHADOW)
	surface.draw_rect(bar,Color(GLASS_INK,0.2))
	surface.draw_rect(Rect2(bar.position,Vector2(bar.size.x*float(op.boss.trailing_hp)/Finale.TOTAL_HP,4)),Color(GLASS_INK,0.75))
	surface.draw_rect(Rect2(bar.position,Vector2(bar.size.x*op.hull_share,4)),Style.AMBER if op.overheated else Style.DANGER)
	for i in range(1,Finale.PHASES.size()):
		var x := bar.position.x+bar.size.x*float(Finale.PHASES[i])
		surface.draw_line(Vector2(x,97),Vector2(x,103),Style.SHADOW,2.0)
	if op.arena.duel and op.arena.duel.shielded(): _mission_right("보호막","",Style.DANGER)
	elif op.overheated: _mission_right("과열 · 피해 %d배" % op.arena.HEAT_DAMAGE,"%.1f" % maxf(0.1,op.arena.heat_left),Style.AMBER,"초")

func _flagship_panel() -> void:
	var ship = enemies.flagship
	var hp := "%d%%" % ceili(100.0*ship.hp/ship.durability)
	_mission_goal("기함 내구도",hp)
	if game.squadron: _mission_left("기함 %d단계" % ship.phase)
	if not (game.arena and game.arena.active()):
		_mission_right("이탈까지",_clock(ceili(maxf(0.0,enemies.flagship_stay))))

func _combat() -> void:
	if game.operation and game.operation.relay:
		_relay_callout(game.operation.relay)
	elif game.operation and game.operation.defense:
		_defense_callout(game.operation.defense)
	elif game.operation and game.operation.city:
		var city: City = game.operation.city
		if city.message_left>0: _centered(city.message,480,146,14,GLASS_INK)
	elif game.operation and game.operation.elevator:
		_elevator_callout(game.operation.elevator)
	elif game.operation and game.operation.finale and game.operation.finale.entering:
		_display("MISSION   05     /     FINAL",Vector2(45,411),16,Style.AMBER)
		_caption("구름 너머",Vector2(43,450),30,GLASS_INK)
		_caption("구름층 돌파  ·  드레드노트 추격",Vector2(45,481),14,GLASS_INK)
		surface.draw_rect(Rect2(45,461,192*game.operation.finale.entry_time/Finale.ENTRY_SECONDS,2),Style.AMBER)
		return
	if enemies.free_flight:
		_threat_ticks()
		_missile_marks()
	if not is_instance_valid(tracked) or not tracked.visible: return
	if tracked in enemies.objectives: return
	# Only the boss wears its own marker; its escorts get an ordinary one.
	var final: Finale = game.operation.finale if game.operation and game.arena and tracked == game.arena.boss else null
	var point := _project(final.mark_position() if final else tracked.position)
	var distance := roundi(pilot.position.distance_to(tracked.position))
	var obscured: bool = world.has_method("sensor_blocked") and world.sensor_blocked(pilot.position,tracked.position)
	if TARGET_AREA.has_point(point) and not obscured:
		var armed := _missile_locked() and tracked == locked
		var threat: bool = tracked == enemies.attacker
		var hot: bool = final != null and final.overheated
		var tint := Style.DANGER if threat else (Style.AMBER if armed or hot else Style.BASE)
		if hot:
			surface.draw_arc(point,21,0,TAU,40,Style.SHADOW,3.0,true)
			_contact_text("DMG x%d" % game.arena.HEAT_DAMAGE,point,13,tint,23)
			surface.draw_arc(point,21,-PI*0.5,TAU*game.arena.heat_left/Finale.EXPOSURE-PI*0.5,40,tint,1.6,true)
		else:
			_brackets(point,armed or threat,tint,16.0 if armed else 12.0)
		if final and game.arena.duel and game.arena.duel.shielded():
			_contact_text("SHIELD",point,12,Style.DANGER)
		elif enemies.free_flight and not hot:
			_contact_text("LOCK" if armed else "%d m" % distance,point,11,tint)
		elif not enemies.free_flight:
			_caption("훈련 표적  %d m" % distance,point+Vector2(17,-13),11)
	elif not enemies.free_flight:
		var local := camera.to_local(tracked.position)
		var bearing := _edge_bearing(tracked.position)
		var edge := CENTER+bearing*Vector2(322,104)
		_triangle(edge,bearing,7.0)
		var prefix := "구름 너머  " if obscured else ""
		if game.training and local.z > 0.0: prefix = "후방 표적  ·  "
		_caption("%s%d m" % [prefix,distance],edge+Vector2(-23,19),10)
	if tracked == locked and not obscured and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var lead := _project(shots.aim_point)
		if TARGET_AREA.has_point(lead) and lead.distance_to(CENTER) > 8:
			surface.draw_circle(lead,3.1,Style.SHADOW)
			surface.draw_circle(lead,1.8,Style.BASE)

# Keep the marker on the contact. Move only the caption if its usual spot
# falls over the mission readout or the center reticle.
func _contact_text(value: String, point: Vector2, pixels: int, tint: Color, lift := 20.0) -> void:
	var baseline := point.y-lift
	if $ObjectiveIndicator.visible and point.x<READOUT_RIGHT+32 and baseline<READOUT_Y+24:
		_display(value,point+Vector2(lift+4,4),pixels,tint)
		return
	if $CenterReticle.visible and absf(point.x-CENTER.x)<34 and absf(baseline-CENTER.y)<23:
		baseline = minf(baseline,CENTER.y-16)
	_centered(value,point.x,baseline,pixels,tint,true)

func _missile_locked() -> bool:
	return is_instance_valid(locked) and locked.visible and shots.secondary.guided and shots.secondary.ammunition > 0 and pilot.position.distance_to(locked.position) <= shots.secondary.max_range

# Leave other contacts on the radar. Use edge cues for the tracked target and immediate threats.
func _threat_ticks() -> void:
	for enemy in contacts:
		if enemy in enemies.objectives: continue
		if not enemy.visible: continue
		var distance: float = pilot.position.distance_to(enemy.position)
		if distance > THREAT_RANGE and enemy != tracked: continue
		var obscured: bool = world.has_method("sensor_blocked") and world.sensor_blocked(pilot.position,enemy.position)
		if TARGET_AREA.has_point(_project(enemy.position)) and not obscured: continue
		var bearing := _edge_bearing(enemy.position)
		var edge := CENTER+bearing*THREAT_RING
		for panel: Rect2 in THREAT_AVOID:
			if panel.grow(14).has_point(edge): edge.y = panel.position.y-16.0
		var locking: bool = enemy == enemies.attacker or _pressing(enemy,distance)
		if not locking and enemy != tracked: continue
		var tint := Style.DANGER if locking else Style.AMBER
		var size := 15.0 if locking else 12.0
		_threat_arrow(edge,bearing,size+3.0,Style.SHADOW)
		_threat_arrow(edge,bearing,size,tint)
		var detail := "후방" if camera.to_local(enemy.position).z > 0.0 else "%d m" % roundi(distance)
		var label := edge-bearing*(38.0 if absf(bearing.x)>0.7 else 22.0)
		_centered(detail,clampf(label.x,75.0,885.0),label.y+4.0,11,tint)


# Kamikazes closing in and carriers winding up a launch get the same pulsing arrow as a lock.
func _pressing(enemy: Node3D, distance: float) -> bool:
	if enemy.get("kind") == null: return false
	if enemy.get("charge") > 0.0: return true
	return enemy.get("kind") == enemies.Kind.KAMIKAZE and distance < KAMIKAZE_WARNING

# Homing missiles: a small diamond on screen; off screen, an amber arrow inside the fighter ring.
func _missile_marks() -> void:
	var labelled := false
	for missile in enemies.missiles.missiles:
		var distance: float = pilot.position.distance_to(missile.position)
		if distance > 420.0: continue
		var point := _project(missile.position)
		if TARGET_AREA.has_point(point):
			var size := 6.0 if missile.tracking else 4.0
			var diamond := PackedVector2Array([point+Vector2(0,-size),point+Vector2(size,0),point+Vector2(0,size),point+Vector2(-size,0),point+Vector2(0,-size)])
			surface.draw_polyline(diamond,Style.SHADOW,3.0)
			surface.draw_polyline(diamond,Style.DANGER if missile.tracking else Style.MUTED,1.4)
			if missile.tracking and not labelled:
				labelled = true
				_caption("MSL  %d m" % roundi(distance),point+Vector2(10,-6),10,Style.DANGER)
		elif missile.tracking:
			var bearing := _edge_bearing(missile.position)
			var edge := CENTER+bearing*(THREAT_RING-Vector2(34,26))
			_threat_arrow(edge,bearing,15.0,Color(Style.SHADOW,0.9))
			_threat_arrow(edge,bearing,12.0,Style.AMBER)
			if not labelled:
				labelled = true
				_caption("MSL  %d m" % roundi(distance),edge-bearing*20.0+Vector2(-22,4),10,Style.AMBER)

func _nearest_missile() -> float:
	var nearest := INF
	for missile in enemies.missiles.missiles:
		if missile.tracking: nearest = minf(nearest,pilot.position.distance_to(missile.position))
	return nearest

func _nearest_kamikaze() -> float:
	var nearest := INF
	for enemy in contacts:
		if enemy.visible and enemy.get("kind") == enemies.Kind.KAMIKAZE:
			nearest = minf(nearest,pilot.position.distance_to(enemy.position))
	return nearest

func _charging_carrier() -> Node3D:
	for enemy in contacts:
		if enemy.visible and enemy.get("charge") != null and enemy.get("charge") > 0.0: return enemy
	return null

# Arrowhead with a notched back so its direction reads at a glance.
func _threat_arrow(center: Vector2, direction: Vector2, length: float, tint: Color) -> void:
	var wing := direction.orthogonal()*length*0.42
	var tip := center+direction*length*0.6
	var back := center-direction*length*0.4
	var notch := center-direction*length*0.08
	surface.draw_colored_polygon(PackedVector2Array([tip,back+wing,notch,back-wing]),tint)

# Red targeting laser from the locking fighter to the jet: it brightens as the lock
# fills, its dashes run toward the jet, a ring closes in, and it blinks just before firing.
func _edge_bearing(point: Vector3) -> Vector2:
	var local := camera.to_local(point)
	var heading := atan2(local.x,-local.z)
	var bearing := Vector2(sin(heading),-local.y/maxf(25.0,local.length()*0.48))
	if local.z > 0.0: bearing.y += 0.6
	if bearing.length_squared() < 0.01: bearing = Vector2.DOWN if local.z > 0.0 else Vector2.UP
	return bearing.normalized()

func _warnings() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_notice("클릭해서 비행 조작 재개",Rect2(391,289,178,25),Style.BASE)
		return
	var missile_gap := _nearest_missile() if enemies.free_flight else INF
	var kamikaze_gap := _nearest_kamikaze() if enemies.free_flight else INF
	var carrier := _charging_carrier() if enemies.free_flight else null
	if missile_gap < MISSILE_WARNING:
		_notice("미사일 접근  ·  급선회 또는 부스트",Rect2(366,65,228,25),Style.DANGER)
		surface.draw_rect(Rect2(396,92,168,3),Color(Style.DANGER,0.24))
		surface.draw_rect(Rect2(396,92,168.0*clampf(1.0-missile_gap/MISSILE_WARNING,0.0,1.0),3),Style.DANGER)
	elif enemies.free_flight and enemies.burst_flash > 0.0:
		_notice("적기 사격  ·  회피 기동",Rect2(389,65,182,25),Style.DANGER)
	elif kamikaze_gap < KAMIKAZE_WARNING:
		_notice("자폭기 접근  ·  격추 또는 급선회",Rect2(366,65,228,25),Style.DANGER)
	elif enemies.free_flight and is_instance_valid(enemies.attacker):
		var from_rear: bool = (enemies.attacker.position-pilot.position).dot(pilot.basis.z) > 0.0
		var alert := "후방 록온  ·  A/D 또는 휠" if from_rear else "적 록온  ·  A/D 또는 휠"
		_notice(alert,Rect2(382,65,196,25),Style.DANGER)
		surface.draw_rect(Rect2(396,92,168,3),Color(Style.DANGER,0.24))
		surface.draw_rect(Rect2(396,92,168.0*enemies.lock_progress,3),Style.DANGER)
		var point := _project(enemies.attacker.position)
		if enemies.attacker != tracked and TARGET_AREA.has_point(point): _brackets(point,true,Style.DANGER)
	elif carrier:
		_notice("미사일 발사 징후  ·  %s" % _side_word(carrier.position),Rect2(372,65,216,25),Style.AMBER)
	elif enemies.free_flight and enemies.dodge_flash > 0.0:
		_notice("록온 끊음",Rect2(430,65,100,25),Style.BASE)
	elif audio.rear_threat:
		_notice("후방 위협",Rect2(437,65,86,25),Style.DANGER)
	var enemy_attack: bool = enemies.free_flight and (enemies.burst_flash > 0.0 or is_instance_valid(enemies.attacker))
	var danger_active: bool = enemy_attack or audio.rear_threat or carrier != null or missile_gap < MISSILE_WARNING or kamikaze_gap < KAMIKAZE_WARNING
	var city_call: bool = game.operation != null and game.operation.city != null and game.operation.city.message_left>0
	var lift: Elevator = game.operation.elevator if game.operation else null
	var lift_call := lift != null and lift.has_call()
	if enemies.free_flight and Time.get_ticks_msec() < notice_until and not danger_active and not city_call and not lift_call:
		_notice(notice_text,Rect2(362,101,236,22),notice_tint)

func _side_word(point: Vector3) -> String:
	var local := camera.to_local(point)
	if local.z > absf(local.x): return "후방"
	if -local.z > absf(local.x)*1.4: return "정면"
	return "우측" if local.x > 0.0 else "좌측"

func _notice(value: String, bounds: Rect2, tint: Color) -> void:
	var width := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x
	_caption(value,Vector2(bounds.get_center().x-width*0.5,bounds.end.y-6),11,tint)

func _results() -> void:
	var crashed: bool = not game.crash_reason.is_empty()
	if not game.settled: return
	if game.story_mode:
		_story_result()
		return
	if not game.report.is_empty():
		_report(game.report)
		return
	var success: bool = enemies.cleared and not crashed
	var tint := Overlay.AQUA if success else Overlay.ALERT
	_dim_results()
	Overlay.plate(surface,105,400,tint)
	var title: String = world.NAME if game.training else "무한 비행"
	if game.boss_practice: title = "보스 패턴 연습"
	_caption(title,Vector2(304,147),16,Overlay.INK)
	_readout("MISSION COMPLETE" if success else "MISSION FAILED",302,198,37,tint)
	Overlay.rule(surface,217)
	var reward: int = game.sortie_earnings if crashed else enemies.defeated*10+enemies.bonus_credits
	var summary := "격추 %d대  ·  획득 +%d CR" % [enemies.defeated,reward]
	if enemies.bonus_credits > 0: summary = "격추 %d대  ·  보너스 %d  ·  획득 +%d CR" % [enemies.defeated,enemies.bonus_credits,reward]
	if game.training: summary = "훈련을 다시 시작할 수 있습니다."
	_caption(summary,Vector2(304,250),16,Overlay.INK)
	if crashed: _caption(game.crash_reason,Vector2(304,277),14,tint)
	if game.free_flight: _caption(Campaign.survival_text(game.survival_seconds),Vector2(304,305),16,Overlay.INK)
	if Campaign.save_failed: _right("저장 실패",656,147,14,Overlay.ALERT)
	_action_button(RETURN_BUTTON,"ENTER","작전 선택")
	if not crashed or game.training: _action_button(RETRY_BUTTON,"R","재도전")

# ---- Sortie report ----
func _story_result() -> void:
	var data: Dictionary = game.report
	var op = game.operation
	if op.flyover:
		if op.finale:
			if op.finale.homecoming:
				_centered("해안 전역 탈환",480,92,24,GLASS_INK)
				_centered("AIRSPACE   SECURED",480,116,17,Style.AMBER,true)
			else:
				_centered("드레드노트 격파",480,100,23,GLASS_INK)
			return
		_centered("해안 도시 탈환",480,94,24,GLASS_INK)
		_centered("SECTOR   SECURED",480,117,17,POWER,true)
		return
	var tint := Overlay.AQUA if data.won else Overlay.ALERT
	_dim_results()
	Overlay.plate(surface,71,409,tint)
	_readout("MISSION   %02d" % (op.index+1),196,111,17,tint)
	_right(op.spec[0],764,111,17,Overlay.INK)
	var title := "MISSION FAILED"
	if data.won: title = "CAMPAIGN COMPLETE" if op.index == 4 else "MISSION COMPLETE"
	_readout(title,194,170,50,tint)
	_caption(data.reason,Vector2(196,208),17,Overlay.INK)
	Overlay.rule(surface,232)
	var stats := [["비행 시간",_clock(game.survival_seconds)],["격추",str(enemies.defeated)]]
	if op.relay: stats.append(["기지 파괴","%d / %d" % [op.relay.destroyed,op.relay.cores.size()]])
	if op.defense: stats.append(["발전소 내구도","%d%%" % op.defense.integrity])
	if op.city: stats.append(["기함 남은 체력","%d%%" % (100 if op.city.phase == City.Phase.APPROACH else ceili(100.0*enemies.flagship.hp/City.BOSS_HP))])
	if op.elevator: stats.append(["신호 수신","%d / 3" % op.elevator.stage])
	if op.finale:
		stats[1] = ["보스 남은 체력","%d%%" % ceili(100.0*op.finale.hull_share)]
		stats.append(["피격",str(op.finale.arena.hits)])
	stats.append(["획득 보상","+%d CR" % data.earned])
	for i in stats.size():
		var x := 196.0+i*576.0/stats.size()
		_caption(stats[i][0],Vector2(x,266),14,Overlay.MUTED)
		_readout(stats[i][1],x,304,29,Style.AMBER if i == stats.size()-1 else Overlay.INK)
	Overlay.rule(surface,330)
	var note := "격납고에서 기체를 정비하고 다시 도전하세요."
	if data.won:
		note = "해안 작전 종료   /   모든 작전을 다시 플레이할 수 있습니다." if op.index == 4 else "다음 작전    /    "+Campaign.MISSIONS[op.index+1][0]
	if Campaign.save_failed: note = "저장 실패   ·   진행 상황을 저장하지 못했습니다."
	_caption(note,Vector2(196,375),16,Overlay.ALERT if Campaign.save_failed else Overlay.INK)
	_action_button(REPORT_RETURN,"ENTER","작전 선택")
	_action_button(REPORT_RETRY,"R","다시 출격")

func _dim_results() -> void:
	surface.draw_rect(Rect2(-origin/scale_factor,size/scale_factor),Color("030e1aa0"))

func _readout(value: String,x: float,y: float,px: int,tint: Color) -> void:
	Style.caption(surface,origin,scale_factor,GLASS_FONT,Vector2(x,y),value,px,tint)

func _action_button(rect: Rect2,key: String,label: String) -> void:
	var hover := rect.has_point((get_local_mouse_position()-origin)/scale_factor)
	surface.draw_rect(rect,Color("14515c") if hover else Color("09232ff5"))
	surface.draw_rect(Rect2(rect.position,Vector2(3,rect.size.y)),Overlay.AQUA)
	_caption(label,rect.position+Vector2(13,25),15,Overlay.INK)
	var width := GLASS_FONT.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	_readout(key,rect.end.x-width-14,rect.position.y+25,16,Overlay.AQUA)

func _right(value: String, right: float, baseline: float, pixels: int, tint := Style.BASE, display := false) -> void:
	var face: Font = display_font if display else font
	var width := face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	Style.caption(surface,origin,scale_factor,face,Vector2(right-width,baseline),value,pixels,tint)

func _centered(value: String, center: float, baseline: float, pixels: int, tint := Style.BASE, display := false) -> void:
	var face: Font = display_font if display else font
	var width := face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	Style.caption(surface,origin,scale_factor,face,Vector2(center-width*0.5,baseline),value,pixels,tint)

func _badge(value: String, at: Vector2) -> float:
	var width := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x+12
	surface.draw_rect(Rect2(at,Vector2(width,17)),Style.AMBER)
	Style.caption(surface,origin,scale_factor,font,at+Vector2(6,13),value,11,Style.SHADOW)
	return width

func _dashes(y: float, from: float, to: float) -> void:
	var x := from
	while x < to:
		surface.draw_line(Vector2(x,y),Vector2(minf(x+4,to),y),Color(Style.BASE,0.16),1.0)
		x += 7

func _clock(seconds: float) -> String:
	var whole := floori(seconds+0.00001)
	return "%02d:%02d" % [floori(whole/60.0),whole%60]

# Shared frame: header, footer buttons and the count-up timing.
func _report(data: Dictionary) -> void:
	var t: float = (Time.get_ticks_msec()-int(data["shown_at"]))/1000.0
	var tint: Color = Style.DANGER if data["crashed"] else Style.BASE
	surface.draw_rect(Rect2(Vector2.ZERO,Style.SIZE),Color(Style.PANEL,0.62))
	Style.frame(surface,REPORT_PANEL,tint,REPORT_FILL)
	_caption("ENDLESS  ·  SORTIE REPORT",Vector2(174,68),12,Style.MUTED)
	var title := "RETURNED"
	if data["crashed"]: title = "SHOT DOWN" if data["reason"] == "적 공격으로 격추" else "CRASHED"
	_display(title,Vector2(172,108),38,tint)
	var lines := [data["reason"] if data["crashed"] else "무사 귀환",Campaign.AIRCRAFT[Campaign.aircraft][0]]
	_right(lines[0],786,84,12,Style.MUTED)
	_right(lines[1],786,102,12,Style.MUTED)
	_rule(Vector2(150,124),Vector2(810,124))
	_rule(Vector2(150,426),Vector2(810,426))
	var rows := _report_endless(data,t)
	# Total counts up once the rows are in.
	var start := 0.3+rows*0.18
	var shown: int = roundi(data["earned"]*clampf((t-start)/0.6,0.0,1.0))
	var total_y := 292.0
	surface.draw_line(Vector2(424,total_y),Vector2(786,total_y),Color(Style.BASE,0.7),1.0)
	_caption("합계",Vector2(424,total_y+38),16)
	if t >= start:
		_right("+%d CR" % shown,786,total_y+42,34,Style.AMBER,true)
		var wallet := "보유 크레딧  %d  →  %d CR" % [data["before"],data["before"]+shown]
		_right(wallet,786,total_y+64,12,Style.MUTED)
	_frame(REPORT_RETURN,tint)
	_centered("Enter   작전 선택",REPORT_RETURN.get_center().x,469,15,tint)
	_frame(REPORT_RETRY)
	_centered("R   다시 출격",REPORT_RETRY.get_center().x,469,15)
	if Campaign.save_failed: _caption("저장 실패",Vector2(174,416),12,Style.DANGER)

func _report_endless(data: Dictionary, t: float) -> int:
	_caption("생존 시간",Vector2(174,152),12,Style.MUTED)
	_display(_clock(data["seconds"]),Vector2(172,204),54,Style.INK)
	var time_record: bool = data["seconds"] > data["prev_seconds"] and data["prev_seconds"] > 0.0
	var kill_record: bool = data["kills"] > data["prev_kills"] and data["prev_kills"] > 0
	if time_record: _badge("NEW BEST",Vector2(174,212))
	_caption("격추 %d대" % data["kills"],Vector2(174,252),12,Style.MUTED)
	var names: Array = enemies.KIND_NAME
	var tally: Array = data["by_kind"]
	for i in names.size():
		var box := Rect2(174+i*44,260,40,46)
		surface.draw_rect(box,Color(Style.BASE,0.35),false,1.0)
		_centered(str(tally[i] if i < tally.size() else 0),box.get_center().x,286,22,Style.BASE,true)
		_centered(names[i],box.get_center().x,300,10,Style.MUTED)
	var best_time := maxf(data["seconds"],data["prev_seconds"])
	var best_kills := maxi(data["kills"],data["prev_kills"])
	var time_line := "최고 생존  %s" % _clock(best_time)
	if time_record: time_line += "  (이전 %s)" % _clock(data["prev_seconds"])
	_caption(time_line,Vector2(174,338),12,Style.AMBER if time_record else Style.MUTED)
	var kill_line := "최고 격추  %d대" % best_kills
	if kill_record: kill_line += "  (이전 %d대)" % data["prev_kills"]
	_caption(kill_line,Vector2(174,358),12,Style.AMBER if kill_record else Style.MUTED)
	surface.draw_line(Vector2(400,124),Vector2(400,426),Color(Style.BASE,0.34),1.0)
	_caption("획득 내역",Vector2(424,152),12,Style.MUTED)
	var rows := [["격추 보상","%d × 10" % data["kills"],data["kills"]*10,Style.BASE]]
	for label: String in data["bonus"]:
		var entry: Array = data["bonus"][label]
		rows.append([label,"× %d" % entry[0],entry[1],Style.AMBER])
	var visible_rows := mini(rows.size(),4)
	if rows.size() > 4:
		var rest := 0
		for i in range(3,rows.size()): rest += rows[i][2]
		rows = rows.slice(0,3)+[["기타 보너스","%d종" % (rows.size()-3),rest,Style.AMBER]]
	for i in visible_rows:
		if t < 0.3+i*0.18: break
		var y := 181+i*31
		var row: Array = rows[i]
		_caption(row[0],Vector2(424,y),14,row[3])
		var width := font.get_string_size(row[0],HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
		_caption(row[1],Vector2(432+width,y),11,Style.MUTED)
		_right(str(row[2]),786,y,15,row[3],true)
		_dashes(y+10,424,786)
	return visible_rows

func _project(point: Vector3) -> Vector2:
	return Vector2(-1,-1) if camera.is_position_behind(point) else camera.unproject_position(point)*hud_scale

func _brackets(point: Vector2, active: bool, tint := Style.BASE, radius := 12.0) -> void:
	for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var edge := point+corner*radius
		var lines := PackedVector2Array([edge-Vector2(corner.x*6,0),edge,edge-Vector2(0,corner.y*6)])
		surface.draw_polyline(lines,Style.SHADOW,3.0,true)
		surface.draw_polyline(lines,tint,1.6 if active else 1.0,true)

func _triangle(center: Vector2, direction: Vector2, length: float, tint := Style.BASE) -> void:
	var wing := direction.orthogonal()*length*0.58
	var base := center-direction*length*0.5
	surface.draw_colored_polygon(PackedVector2Array([center+direction*length,base+wing,base-wing]),tint)

func _diamond(center: Vector2, radius: float, tint: Color) -> void:
	surface.draw_colored_polygon(PackedVector2Array([center+Vector2(0,-radius),center+Vector2(radius,0),center+Vector2(0,radius),center+Vector2(-radius,0)]),tint)

func _frame(rect: Rect2, tint := Style.EDGE) -> void:
	Style.frame(surface,rect,tint)
	if glow: glow.frame(rect,tint)

func _rule(from: Vector2, to: Vector2) -> void:
	surface.draw_line(from,to,Color(Style.BASE,0.34),1.0,true)

func _caption(value: String, at: Vector2, pixels: int, tint := Style.BASE) -> void:
	Style.caption(surface,origin,scale_factor,font,at,value,pixels,tint)

func _display(value: String, at: Vector2, pixels: int, tint := Style.BASE, halo := false) -> void:
	Style.caption(surface,origin,scale_factor,display_font,at,value,pixels,tint,halo)
