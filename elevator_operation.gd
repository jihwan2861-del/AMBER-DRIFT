extends RefCounted
## M04. Sample the signal along the storm wall, then break the ambush in the eye.
const Layout := preload("res://maps/coast/elevator_layout.gd")
const Weather := preload("res://maps/coast/elevator_weather.gd")
const Fleet := preload("res://drones.gd")
const Kind := Fleet.Kind
var game
var pilot: Node3D
var fleet: Fleet
var stage := 0
var in_eye := false
var elapsed := 0.0
var next_flash := 4.0
var flash_left := 0.0
var bolt := MeshInstance3D.new()
var message := "폭풍벽 진입  ·  신호 지점 세 곳을 통과하세요"
var message_left := 4.0

func start(flight) -> void:
	game = flight
	pilot = game.get_node("View/Aircraft")
	pilot.position = Vector3(Layout.ENTRY.x,Layout.ALTITUDE,Layout.ENTRY.y)
	game.get_node("View/Aircraft").ceiling = Layout.ALTITUDE+750.0
	fleet = game.get_node("View/Drones")
	fleet.reserve_drones(10)
	fleet.deployed = true
	fleet.entry_delay = INF
	var world: Node3D = game.get_node("View/World")
	Weather.new().setup(world)
	game.clouds.configure_layer(Layout.ALTITUDE+55.0,true,Layout.CENTER)
	world.add_child(bolt)
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(1.6,1.9,2.5)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	bolt.material_override = paint
	bolt.hide()

func waypoint() -> Vector3:
	var xz: Vector2 = Layout.FIXES[stage] if stage<Layout.FIXES.size() else Layout.CENTER
	return Vector3(xz.x,Layout.ALTITUDE,xz.y)

func objective() -> String:
	if in_eye: return "매복 편대 격파"
	return "폭풍의 눈 진입" if stage==Layout.FIXES.size() else "신호 %02d" % (stage+1)

func has_call() -> bool:
	return message_left>0

func _lightning() -> void:
	var heading := -pilot.basis.z
	var side := pilot.basis.x
	var p := pilot.position+heading*330.0+side*randf_range(-190,190)+Vector3.UP*680
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 32:
		mesh.surface_add_vertex(p-side*1.2)
		mesh.surface_add_vertex(p+side*1.2)
		p += Vector3.DOWN*39.0+side*randf_range(-25,25)
	mesh.surface_end()
	bolt.mesh = mesh
	bolt.show()
	flash_left = 0.32
	next_flash = elapsed+randf_range(6.0,10.0)

func advance(dt: float) -> void:
	if fleet.hull<=0 or game.settled: return
	elapsed += dt
	message_left = maxf(0,message_left-dt)
	var radius := Vector2(pilot.position.x,pilot.position.z).distance_to(Layout.CENTER)
	var wind := smoothstep(370.0,820.0,radius)
	pilot.position.x += wind*(sin(elapsed*1.3)*11.0+sin(elapsed*0.44)*8.0)*dt
	if elapsed>=next_flash and wind>0.35: _lightning()
	if flash_left>0:
		flash_left = maxf(0,flash_left-dt)
		game.clouds.material_override.set_shader_parameter("flash",flash_left/0.32)
		if flash_left<=0: bolt.hide()
	if in_eye:
		if fleet.remaining==0 and fleet.wave_queue.is_empty():
			game.operation.finish(true)
		return
	if pilot.position.distance_to(waypoint())>Layout.RANGE: return
	game.get_node("View/Audio").one_shot("lock",-22)
	message_left = 3.0
	if stage<Layout.FIXES.size():
		stage += 1
		message = "신호 수신  ·  %d / 3" % stage
		if stage==1:
			fleet.send_patrol([Kind.SCOUT,Kind.RAIDER],pilot,true)
			message += "  ·  적기를 피해 계속 전진하세요"
		if stage==Layout.FIXES.size():
			message = "발신원 확인  ·  폭풍 중심으로 진입하세요"
	else:
		in_eye = true
		fleet.break_orbits = true
		message = "매복이다!  ·  남은 적기를 모두 격파하세요"
		fleet.send_patrol([Kind.RAIDER,Kind.HEAVY,Kind.SCOUT,Kind.RAIDER],pilot)
