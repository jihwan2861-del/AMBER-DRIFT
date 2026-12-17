extends Node3D
## The four permanent wingmates. Mission guests can join the "allied_flight" group
## to receive escort pings without becoming part of the command roster.

const Visual := preload("res://aircraft_visual.gd")
enum Order { FORM, SPREAD, COVER, FREE, HOLD, LEAVE, MOVE, FOLLOW, OBJECTIVE }
const LABELS := ["집합","산개","엄호","자유 행동","대기","철수","이동","적기 추적","목표 집중"]
const REPLIES := ["대장에게 합류한다.","전원 산개한다.","엄호 위치로 간다.","각자 움직인다.","여기서 선회한다.","전장 이탈한다.","지정 위치로 간다.","지정한 적기 확인.","임무 지점 확인."]
const OFFSETS := [Vector3(-21,2,-21),Vector3(21,2,-21),Vector3(-25,14,-59),Vector3(25,14,-59)]
const HOLD_TIME := 0.24
const DOUBLE_TIME := 0.26
const RADAR_RANGE := 650.0
const FRIEND := Color("#63f5cf")
const ALERT := Color("#ff735e")
const SIGNAL := Color("#79caff")

class Ping:
	var point: Vector3
	var target: Node3D
	var text: String
	var tint: Color
	var remaining: float
	var attached: bool

	func _init(at: Vector3, node: Node3D, label: String, color: Color, seconds := INF):
		point = at
		target = node
		attached = node != null
		text = label
		tint = color
		remaining = seconds

	func tick(dt: float) -> bool:
		remaining -= dt
		if remaining <= 0.0: return false
		if attached:
			if not is_instance_valid(target) or not target.is_visible_in_tree(): return false
			point = target.global_position
		return true

var game
var pilot
var world
var camera: Camera3D
var members: Array[Node3D] = []
var velocity: Array[Vector3] = []
var order := Order.FORM
var goal: Ping
var warning: Ping
var report: Ping
var holding := false
var held := 0.0
var cursor := Vector2.ZERO
var selection := -1
var pending: Ping
var delay := 0.0
var second_click := false
var radio := ""
var radio_member := 0
var radio_left := 0.0
var speaker := 0
var clock := 0.0
var scan_left := 0.0
var last_seen: Node3D
var previous: Vector3
var exit_direction: Vector3

func setup(flight: Node) -> void:
	name = "Squadron"
	game = flight
	pilot = game.get_node("View/Aircraft")
	camera = game.get_node("View/Camera")
	world = game.get_node("View/World")
	previous = pilot.position
	for i in OFFSETS.size():
		var jet := Visual.new()
		jet.name = "Wing%d" % (i+2)
		jet.paint = world.airframe_paint
		add_child(jet)
		jet.fit(i+1,0,0)
		game.get_node("View/Trails").follow(jet,[jet.wingtip(-1.0),jet.wingtip(1.0)],0.3,0.28)
		jet.position = previous + OFFSETS[i].rotated(Vector3.UP,pilot.heading)
		jet.rotation.y = pilot.heading
		members.append(jet)
		velocity.append(-pilot.basis.z*pilot.speed)

func menu_open() -> bool:
	return holding and held >= HOLD_TIME

func cancel_input() -> void:
	holding = false
	held = 0.0
	cursor = Vector2.ZERO
	selection = -1
	pending = null
	second_click = false

func handle_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var index: int = event.physical_keycode - KEY_1
		if index >= 0 and index < 6:
			cancel_input()
			command(index)
			return true
	if event is InputEventMouseMotion and holding:
		cursor = (cursor+event.screen_relative).limit_length(90.0)
		selection = -1 if cursor.length() < 15.0 else posmod(roundi((cursor.angle()+PI/2.0)*6.0/TAU),6)
		return true
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE): return false
	if event.pressed:
		second_click = pending != null or event.double_click
		holding = true
		held = 0.0
		cursor = Vector2.ZERO
		selection = -1
	elif holding:
		if menu_open():
			if selection >= 0: command(selection)
			cancel_input()
		elif second_click:
			warning = pending if pending else _pick()
			warning.text = "위험"
			warning.tint = ALERT
			warning.remaining = 5.0
			_say("위험 지점 확인!")
			cancel_input()
		else:
			pending = _pick()
			delay = DOUBLE_TIME
			holding = false
	return true

func _floor_at(p: Vector3) -> float:
	return maxf(0.0,world.height_at(p.x,p.z))

# The ocean and the procedural coast are height fields, not physics bodies.
func _pick() -> Ping:
	var origin := camera.global_position
	var ray := -camera.global_basis.z
	var end := origin + ray*520.0
	var depth := 1100.0
	for i in range(1,111):
		var sample := origin + ray*(i*10.0)
		if sample.y <= _floor_at(sample):
			depth = i*10.0
			end = sample
			end.y = _floor_at(sample)
			break
	var result := Ping.new(end,null,"이동",SIGNAL)
	var best := 0.065
	var candidates: Array = []
	candidates.append_array(game.get_node("View/Shots").active_contacts())
	candidates.append_array(members)
	candidates.append_array(get_tree().get_nodes_in_group("allied_flight"))
	candidates.append_array(get_tree().get_nodes_in_group("mission_objective"))
	for node in candidates:
		if not node is Node3D or not node.is_visible_in_tree() or node == pilot: continue
		var offset: Vector3 = node.global_position-origin
		var along := offset.dot(ray)
		if along < 1.0 or along > depth: continue
		var miss := (offset-ray*along).length()/along
		if miss >= best: continue
		best = miss
		var friendly: bool = node in members or node.is_in_group("allied_flight")
		var label := "엄호" if friendly else ("임무 목표" if node.is_in_group("mission_objective") else "적기")
		result = Ping.new(node.global_position,node,label,FRIEND if friendly else SIGNAL)
	return result

func _send_ping(mark: Ping) -> void:
	if not mark.tick(0.0): return
	if mark.target == null: command(Order.MOVE,mark)
	elif mark.target in members or mark.target.is_in_group("allied_flight"): command(Order.COVER,mark)
	elif mark.target.is_in_group("mission_objective"): command(Order.OBJECTIVE,mark)
	else: command(Order.FOLLOW,mark)

func command(index: int, mark: Ping = null) -> void:
	order = index
	goal = mark
	if order == Order.HOLD: goal = Ping.new(pilot.position,null,"대기",SIGNAL)
	if order == Order.LEAVE:
		exit_direction = Vector3.BACK.rotated(Vector3.UP,pilot.heading)
		report = null
	if goal and report and goal.target == report.target: report = null
	_say(REPLIES[index])

func _say(message: String, member := -1) -> void:
	if member == -1:
		member = speaker
		speaker = (speaker+1)%members.size()
	radio_member = member
	radio = message
	radio_left = 2.3
	game.get_node("View/Audio").one_shot("lock",-21,1.3)

func _scan() -> void:
	if order == Order.LEAVE or radio_left > 0.0 or report or warning: return
	var contacts: Array = []
	contacts.append_array(game.get_node("View/Shots").active_contacts())
	contacts.append_array(get_tree().get_nodes_in_group("mission_objective"))
	if not is_instance_valid(last_seen) or last_seen not in contacts: last_seen = null
	var nearest := RADAR_RANGE
	var found: Node3D
	var observer := 0
	for node in contacts:
		if not node is Node3D or not node.is_visible_in_tree() or node == last_seen or (goal and node == goal.target): continue
		if pilot.position.distance_to(node.global_position) > RADAR_RANGE: continue
		for i in members.size():
			var gap := members[i].position.distance_to(node.global_position)
			if gap >= nearest: continue
			nearest = gap
			found = node
			observer = i
	if not found: return
	last_seen = found
	var objective := found.is_in_group("mission_objective")
	var danger: bool = found == game.get_node("View/Drones").attacker or nearest < 120.0
	var label := "임무 목표" if objective else ("위험" if danger else "적기 발견")
	report = Ping.new(found.global_position,found,label,ALERT if danger and not objective else FRIEND,3.5)
	_say(label+"!",observer)
	scan_left = 12.0

func advance(dt: float) -> void:
	clock += dt
	radio_left -= dt
	scan_left -= dt
	if holding: held += dt
	elif pending:
		delay -= dt
		if delay <= 0.0:
			_send_ping(pending)
			pending = null
	if warning and not warning.tick(dt): warning = null
	if report and not report.tick(dt): report = null
	if goal and not goal.tick(dt):
		command(Order.FORM)
	if scan_left <= 0.0:
		scan_left = 0.5
		_scan()
	var lead: Vector3 = (pilot.position-previous)/maxf(0.0001,dt)
	previous = pilot.position
	var arrived := true
	for i in members.size():
		_fly(i,dt,lead)
		if order == Order.MOVE and members[i].position.distance_to(_safe(goal.point)) > 78.0: arrived = false
	if order == Order.MOVE and arrived:
		goal = null
		order = Order.FORM
		_say("도착했다. 대장에게 복귀한다.")

func _safe(at: Vector3) -> Vector3:
	at.y = clampf(at.y,_floor_at(at)+14.0,pilot.ceiling+30.0)
	return at

func _fly(i: int, dt: float, lead: Vector3) -> void:
	var jet := members[i]
	var slot: Vector3 = OFFSETS[i]
	var heading: float = pilot.heading
	var anchor: Vector3 = pilot.position
	var drift := lead
	var phase := clock*0.62+i*PI*0.5
	match order:
		Order.SPREAD:
			slot = slot*3.8 + Vector3(18*cos(phase),12*sin(phase),35*sin(phase))
		Order.FREE:
			slot = Vector3(140*cos(phase),25*sin(phase*2),140*sin(phase))
		Order.COVER:
			if goal and jet != goal.target:
				anchor = goal.point
				slot.z *= -1.0
				var index := members.find(goal.target)
				if index >= 0: drift = velocity[index]
			else:
				slot *= 1.35
		Order.MOVE, Order.HOLD, Order.FOLLOW, Order.OBJECTIVE:
			anchor = _safe(goal.point)
			drift = Vector3.ZERO
			heading = 0.0
			slot = Vector3(cos(phase),0.15*sin(phase*2),sin(phase))*42.0 if order != Order.MOVE else slot*0.55
		Order.LEAVE:
			drift = exit_direction*105.0
			anchor = jet.position
			slot = Vector3(signf(slot.x)*12.0,5.0,0.0)
	var dest := _safe(anchor+slot.rotated(Vector3.UP,heading))
	var desired := drift + (dest-jet.position)*1.8
	for other in members + [pilot]:
		if other == jet: continue
		var away: Vector3 = jet.position-other.position
		if away.length_squared() < 225.0: desired += away.normalized()*(15.0-away.length())*5.0
	var cap := maxf(150.0,pilot.speed+85.0)
	velocity[i] = velocity[i].lerp(desired.limit_length(cap),1.0-exp(-5.0*dt))
	jet.position = _safe(jet.position+velocity[i]*dt)
	jet.visible = jet.position.distance_to(camera.position) > 6.0
	if velocity[i].length_squared() < 1.0: return
	var forward := velocity[i].normalized()
	if absf(forward.y) > 0.995: return
	var bank := clampf(-jet.basis.x.dot(forward)*1.8,-0.92,0.92)
	var facing := Basis.looking_at(forward,Vector3.UP)*Basis(Vector3.BACK,bank)
	jet.basis = jet.basis.slerp(facing,1.0-exp(-7.5*dt)).orthonormalized()
