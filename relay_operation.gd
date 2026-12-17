extends RefCounted
## M01. The flight scene owns every 3D node, including the disabled stations.
const Route := preload("res://maps/coast/relay_route.gd")
const Site := preload("res://maps/coast/relay_site.gd")
const Landscape := preload("res://maps/coast/occupation/relay_landscape.gd")
const EXPOSURE_TIME := 6.0
enum Phase { LOW, STRIKE, EXIT }
var phase := Phase.LOW
var gate := 0
var inside_zone := false
var exposure := 0.0
var destroyed := 0
var exit_point := Route.EXIT
var message := ""
var message_left := 0.0
var pilot
var fleet
var game
var focus: Core
var cores: Array[Core] = []
var landscape: Landscape

# A separate target lets the building stay in the world after the core goes dark.
class Core extends Node3D:
	const MAX_HP := 24
	var hp := MAX_HP
	var velocity := Vector3.ZERO
	var site: Site
	var code: String

	func hit(at: Vector3, damage: int) -> bool:
		if not visible or position.distance_squared_to(at) > 11.0*11.0: return false
		hp = maxi(0,hp-damage)
		if hp == 0:
			hide()
			site.disable_site()
		return true

func start(flight) -> void:
	game = flight
	pilot = game.get_node("View/Aircraft")
	fleet = game.get_node("View/Drones")
	fleet.suspended = true
	pilot.position = Route.point(Route.ENTRY,155.0)
	var direction := Route.ENTRY.direction_to(Route.GATES[0])
	pilot.heading = atan2(-direction.x,-direction.y)
	pilot.rotation.y = pilot.heading
	var world = game.get_node("View/World")
	landscape = Landscape.new()
	landscape.build(world)
	for i in Route.SITES.size():
		var xz: Vector2 = Route.SITES[i]
		var core := Core.new()
		core.code = String.chr(65+i)
		core.name = "Relay"+core.code
		core.position = Route.point(xz,maxf(0.0,world.height_at(xz.x,xz.y))+Site.CENTER_HEIGHT)
		core.hide()
		core.site = Site.new()
		core.site.position = core.position
		core.site.set_online(false)
		world.add_child(core.site)
		world.add_child(core)
		cores.append(core)
	_say("S로 하강  ·  첫 표식부터 고도 120 m 이하 유지",6.0)

func _say(text: String, duration := 3.5) -> void:
	message = text
	message_left = duration

func objective() -> String:
	match phase:
		Phase.LOW:
			return "저고도 침투    %02d / %02d" % [gate,Route.GATES.size()]
		Phase.STRIKE:
			return "기지 파괴    %d / %d" % [destroyed,cores.size()]
		_:
			return "해상 이탈    %.1f km" % (distance()/1000.0)

func waypoint() -> Vector3:
	if phase == Phase.LOW: return Route.point(Route.GATES[gate])
	if phase == Phase.STRIKE: return focus.position
	return Route.point(exit_point,155.0)

func distance() -> float:
	var gap: Vector3 = waypoint()-pilot.position
	return Vector2(gap.x,gap.z).length()

func advance(delta: float) -> void:
	landscape.advance(delta)
	message_left = maxf(0.0,message_left-delta)
	for core in cores:
		var gap: Vector3 = pilot.position-core.position
		var radius := 27.0 if gap.y < -26.0 else 19.0
		if gap.y < 15.0 and Vector2(gap.x,gap.z).length() < radius:
			game._begin_crash("중계 시설 충돌",true)
			return
	match phase:
		Phase.LOW: _infiltrate(delta)
		Phase.STRIKE: _update_sites()
		Phase.EXIT:
			if distance() <= Route.EXIT_RADIUS: game.operation.finish(true)

func _infiltrate(delta: float) -> void:
	# The first marker starts the altitude rule. It is always possible to correct
	# a short climb, but high passes cannot advance any of the checkpoints.
	var radius := 190.0 if gate < 2 else 78.0
	# Marker 09 turns sharply left at the canyon mouth. Allow a rounded turn.
	if gate == 8: radius = 145.0
	var reached := distance() <= radius
	if reached: inside_zone = true
	if inside_zone and pilot.position.y > Route.LIMIT:
		if exposure == 0.0: game.get_node("View/Audio").one_shot("warning_beep",-18)
		exposure = minf(1.0,exposure+delta/EXPOSURE_TIME)
		if is_equal_approx(exposure,1.0):
			game.operation.finish(false,"고도 초과로 발각됐다. 협곡에서는 120 m 이하를 유지하라.")
		return
	exposure = maxf(0.0,exposure-delta*0.45)
	if not reached: return
	gate += 1
	game.get_node("View/Audio").one_shot("lock",-22)
	match gate:
		1: _say("저고도 진입 확인  ·  120 m 이하를 유지하세요")
		2: _say("협곡 진입  ·  급커브에서는 Space로 감속하세요")
		8: _say("협곡 끝에서 왼쪽 수로로 진입하세요")
	if gate == Route.GATES.size():
		phase = Phase.STRIKE
		for core in cores:
			core.site.set_online(true)
			core.show()
			fleet.objectives.append(core)
		_update_sites()
		_say("고도 제한 해제  ·  중계 기지 %d곳을 파괴하세요" % cores.size(),5.0)

func _update_sites() -> void:
	var shots = game.get_node("View/Shots")
	var count := 0
	var best := INF
	focus = null
	for core in cores:
		if not core.visible:
			count += 1
			continue
		var score := core.position.distance_squared_to(pilot.position)
		if core == shots.designated: score = -2.0
		elif core == shots.locked: score = -1.0
		if score < best:
			best = score
			focus = core
	if count == destroyed: return
	destroyed = count
	fleet.start_pursuit(destroyed)
	if focus:
		_say("기지 파괴  ·  위험 %d단계  ·  적기 증원" % destroyed,2.6)
		return
	phase = Phase.EXIT
	fleet.objectives.clear()
	# A different strike order must not force a long return to the south.
	var here := Vector2(pilot.position.x,pilot.position.z)
	if here.distance_to(exit_point) > 1650.0:
		exit_point = Vector2(-3890,here.y+800.0)
	_say("전 기지 파괴  ·  추격기를 피해 이탈 지점으로 이동하세요",4.0)
