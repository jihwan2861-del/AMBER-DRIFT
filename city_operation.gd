extends RefCounted
## M03. One fight: the flagship circling above the city, with the pairs that hold its shield.
const Layout := preload("res://maps/coast/city_layout.gd")
const District := preload("res://maps/coast/city_district.gd")
const Fleet := preload("res://drones.gd")
const Kind := Fleet.Kind
const BOSS_HP := 760
enum Phase { APPROACH, FLAGSHIP }
var phase := Phase.APPROACH
var game
var pilot: Node3D
var world: Node3D
var fleet: Fleet
var district := District.new()
var guards: Array[Fleet.Drone] = []
var shield := MeshInstance3D.new()
var message := ""
var message_left := 0.0

func start(flight) -> void:
	game = flight
	pilot = game.get_node("View/Aircraft")
	fleet = game.get_node("View/Drones")
	world = game.get_node("View/World")
	game.get_node("View/Aircraft").ceiling = Layout.ALTITUDE+900.0
	world.daylight.set_shader_parameter("cloud_base",Layout.ALTITUDE+1875.0)
	world.airframe_paint.set_shader_parameter("cloud_base",Layout.ALTITUDE+1875.0)
	game.clouds.configure_layer(Layout.ALTITUDE-75.0)
	pilot.position = Vector3(Layout.ENTRY.x,Layout.ALTITUDE,Layout.ENTRY.y)
	district.name = "Waterfront"
	world.add_child(district)
	district.setup(world)
	# Keep normal dogfighting, but own all arrivals for this sortie.
	fleet.reserve_drones(5)
	fleet.deployed = true
	fleet.entry_delay = INF
	fleet.break_orbits = true
	fleet.flagship_left.connect(_flagship_left)
	fleet.flagship_phase.connect(_guard_phase)
	var bubble := SphereMesh.new()
	bubble.radius = 1.0
	bubble.height = 2.0
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://fleet/city_shield.gdshader")
	bubble.material = surface
	shield.mesh = bubble
	shield.scale = Vector3(29,14,28)
	shield.layers = 2
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield.hide()
	fleet.flagship.add_child(shield)
	_say("고도 2,000 m  ·  도심 상공의 적 기함을 격파하세요")

func _say(text: String) -> void:
	message = text
	message_left = 4.0

func waypoint() -> Vector3:
	return Vector3(Layout.CENTER.x,Layout.ALTITUDE,Layout.CENTER.y)

func distance() -> float:
	var delta := waypoint()-pilot.position
	return Vector2(delta.x,delta.z).length()

func objective() -> String:
	if phase == Phase.APPROACH: return "기함 접근   %d m" % roundi(distance())
	return "남은 호위기   %d대" % guards.size() if not guards.is_empty() else "적 기함 격파"

func advance(dt: float) -> void:
	if fleet.hull <= 0: return
	if district.collides(pilot.position):
		game._begin_crash("도심 건물 충돌",true)
		return
	message_left = maxf(0,message_left-dt)
	match phase:
		Phase.APPROACH:
			if message_left <= 1.0: _deploy_flagship()
		Phase.FLAGSHIP:
			var ship := fleet.flagship
			ship.flight_speed = move_toward(ship.flight_speed, [50.0,61.0,70.0][ship.phase-1],dt*5)
			ship.position.y = move_toward(ship.position.y,[Layout.ALTITUDE,Layout.ALTITUDE+85,Layout.ALTITUDE-65][ship.phase-1],dt*6)
			if ship.shielded:
				for i in range(guards.size()-1,-1,-1):
					if not guards[i].visible: guards.remove_at(i)
				if guards.is_empty():
					ship.shielded = false
					shield.hide()
					_say("보호막 해제  ·  기함을 다시 공격하세요")

func _deploy_flagship() -> void:
	phase = Phase.FLAGSHIP
	message_left = 0.0
	# Enter on the far side of the city, tangent to the circular patrol route.
	var radial := Vector2(pilot.position.x,pilot.position.z).direction_to(Layout.CENTER)
	if radial.is_zero_approx(): radial = Vector2.UP
	var xz := Layout.CENTER+radial*Layout.ORBIT
	var ship := fleet.flagship
	ship.turn_radius = Layout.ORBIT
	ship.flight_speed = 50.0
	ship.volley_interval = 2.8
	fleet.deploy_flagship(pilot,world,Vector3(xz.x,Layout.ALTITUDE,xz.y),-radial.angle(),BOSS_HP,Layout.BOSS_TIME)

func _guard_phase(stage: int) -> void:
	# Only this pair powers the shield. Earlier kamikaze escorts don't count.
	var ship := fleet.flagship
	for side: float in [-1.0,1.0]:
		var at := ship.position+ship.basis.x*side*165-ship.basis.z*110
		var guard := fleet.deploy_raider(Kind.RAIDER if stage==2 else Kind.HEAVY,at,pilot)
		if guard:
			guard.patrol_side = side
			guards.append(guard)
	if guards.is_empty(): return
	ship.shielded = true
	shield.show()
	var shots = game.get_node("View/Shots")
	if shots.designated == ship: shots.designated = null
	_say("기함 보호막 가동  ·  호위기를 먼저 격추하세요")

func _flagship_left(destroyed: bool) -> void:
	fleet.clear_for_arena()
	guards.clear()
	if destroyed:
		game.operation.victory_pan(District.ORIGIN,_pan)
	game.operation.finish(destroyed,"적 기함이 해안 도시를 빠져나갔다. 도심 상공에서 다시 요격하라.")

func _pan(t: float) -> void:
	var camera: Camera3D = game.get_node("View/Camera")
	camera.fov = 58
	camera.position = District.ORIGIN+Vector3(58.0+58*t,117.0-21*t,342.0-80*t)
	camera.look_at(District.ORIGIN+Vector3(138.0+18*t,57,20))
