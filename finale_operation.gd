extends RefCounted
## M05. One pool of hull, worn down by any hit at any time. After each attack the
## ship overheats: hits count double until it has cooled.
const Layout := preload("res://maps/coast/finale_layout.gd")
const District := preload("res://maps/coast/city_district.gd")
const Lift := preload("res://maps/coast/elevator_layout.gd")
const Tower := preload("res://maps/coast/orbital_elevator.gd")
const ENTRY_SECONDS := 5.5
const LOST_RADIUS := 430.0
const LOST_TIME := 12.0
const EXPOSURE := 7.0
const SPARRING := [4.2,3.6,3.0] # seconds of dogfight between patterns, by phase
const ESCORTS := [[],[1,1,0,0,0,0],[1,1,1,1,0,0]] # fighters called in, by phase: 0 scout, 1 raider (drones.gd Kind)
const ESCORT_STAY := 32.0       # then whoever is left breaks off
const ESCORT_HP := 4            # they go down quickly: it is their number that counts
const SQUAD_REPAIR := 2         # hull for shooting down all six
const ESCORT_SPELL := 9.0       # seconds of dogfight with them before the next pattern
const TOTAL_HP := 1400
const PHASES := [1.0,0.66,0.33] # share of the hull each phase starts at
const LAST_STAND := 0.08        # and below this it throws everything it has left
const SUPPLY_EVERY := 0.07      # a missile for each such share shot away
const TITLES := ["요격","증원","폭주"]
const PLAN := [
	["laser","charge","strafe","swarm"],
	["summon","tail","charge","laser","strafe","swarm"],
	["summon","charge","strafe","laser","tail","swarm"],
]
const WARNINGS := {
	"strafe":"보스가 돌아서 온다  ·  기총 돌입 대비",
	"charge":"보스가 거리를 벌린다  ·  보호막 돌진 대비",
	"laser":"회전 레이저  ·  예고선에서 벗어나세요",
	"swarm":"포위 미사일  ·  Shift로 돌파하세요",
	"tail":"급제동  ·  후방을 조심하세요",
	"summon":"신호 교란  ·  적 분대 6기 출현",
	"cascade":"최후의 저항  ·  레이저 세 차례 후 연속 돌진",
}

var game
var arena
var boss
var pilot
var fleet
var entering := true
var entry_time := 0.0
var supplied := 0
var homecoming := false
var overheated: bool:
	get: return arena.heat_left>0.0
var hull_share: float:
	get: return float(boss.hp)/TOTAL_HP

func start(flight) -> void:
	game = flight
	arena = game.arena
	arena.finale = self
	arena.battle_height = Layout.ALTITUDE
	arena.pilot.ceiling = arena.battle_roof
	pilot = arena.pilot
	fleet = arena.fleet
	boss = arena.boss
	var world: Node3D = arena.world
	world.sun.basis = Basis.looking_at(Vector3(0.48,-0.17,0.89).normalized(),Vector3.UP)
	world.set_twilight(0.58)
	world.daylight.set_shader_parameter("cloud_base",Layout.ALTITUDE+1875.0)
	world.airframe_paint.set_shader_parameter("cloud_base",Layout.ALTITUDE+1875.0)
	game.clouds.configure_layer(Layout.CLOUD_LINE)
	var sheet: ShaderMaterial = game.clouds.material_override
	sheet.set_shader_parameter("cover",0.77)
	sheet.set_shader_parameter("twilight",0.46)
	sheet.set_shader_parameter("sun_direction",world.sun.global_basis.z.normalized())
	for field in ["sun_direction","sun_color","sky_fill","twilight"]:
		boss.hull.plating.set_shader_parameter(field,world.airframe_paint.get_shader_parameter(field))
	arena._put_jet(Vector3(Layout.ENTRY.x,Layout.START_HEIGHT,Layout.ENTRY.y),0.0)
	boss.hull.update_lights(Color.WHITE,0.0,0.0,1)
	boss.show()
	climb(0.0)

func climb(dt: float) -> void:
	entry_time = minf(entry_time+dt,ENTRY_SECONDS)
	var t := entry_time/ENTRY_SECONDS
	pilot.position.z = Layout.ENTRY.y-Layout.RUN*t
	pilot.position.y = lerpf(Layout.START_HEIGHT,Layout.ALTITUDE,smoothstep(0.0,1.0,t))
	pilot.pitch = atan((Layout.ALTITUDE-Layout.START_HEIGHT)*6.0*t*(1.0-t)/Layout.RUN)
	pilot.rotation.x = pilot.pitch
	boss.position = Vector3(Layout.CONTACT.x,Layout.ALTITUDE,Layout.CONTACT.y+110.0*(1.0-t))
	arena.camera.follow(pilot,dt)
	arena.trails.sample(pilot)
	if t<1.0: return
	entering = false
	game.steering = Vector2.ZERO
	arena._engage()

func pattern(step: int) -> String:
	if hull_share<=LAST_STAND: return "cascade"
	var plan: Array = PLAN[boss.phase-1]
	var kind: String = plan[step%plan.size()]
	# No second flight while the first is still up.
	if kind=="summon" and fleet.remaining>0: kind = "laser"
	return kind

func sparring() -> float:
	return SPARRING[boss.phase-1]

func mark_position() -> Vector3:
	return boss.transform*Vector3(0.0,3.0,0.0)

func hit(damage: int) -> bool:
	boss.flash = 0.1
	boss.hp = maxi(0,boss.hp-damage*(arena.HEAT_DAMAGE if overheated else 1))
	if boss.hp==0:
		arena._win()
		return true
	var due := floori((1.0-hull_share)/SUPPLY_EVERY)
	if due>supplied:
		arena.shots.secondary.replenish(due-supplied)
		supplied = due
	# Not in the middle of a loop: the next hit after it will do.
	if boss.phase<PHASES.size() and hull_share<=PHASES[boss.phase] and arena.duel.move!=arena.duel.Move.LOOP: _next_phase()
	return true

func _next_phase() -> void:
	boss.phase += 1
	fleet.impact.emit(mark_position(),true,true,true)
	arena.shots.secondary.replenish(4)
	arena.pattern_step = 0
	arena.heat_left = 0.0
	# Whatever it was in the middle of, it breaks off.
	arena.events.clear()
	arena._stop_sweep()
	arena._stop_tail()
	arena.duel.hold_fire()
	arena._clear_bullets()
	fleet.hull = mini(fleet.max_hull,fleet.hull+3)
	arena.next_pattern = arena.clock+4.0
	arena.audio.one_shot("boss",-13)
	arena._say("%d단계  ·  %s    /    긴급 정비 완료" % [boss.phase,TITLES[boss.phase-1]],3.0)
	arena.duel.vent(0.6)

func advance() -> void:
	if arena.state!=arena.State.OUTRO: return
	if arena.won:
		arena.shots.hide()
		arena.trails.hide()
		var fall: Tween = game.create_tween()
		fall.tween_method(_fall.bind(boss.rotation.z,arena.camera.fov),0.0,1.0,1.1)
		game.operation.victory_pan(Lift.ANCHOR,_home,1.35,4.6)
	game.operation.finish(arena.won,"드레드노트를 놓쳤다. 급가속할 때 부스트로 따라붙어라.")

func _fall(t: float, bank: float, fov: float) -> void:
	# Settle the camera on the wreck even when the last hit lands during a turn.
	var camera: Camera3D = arena.camera
	var offset: Vector3 = boss.position-camera.position
	camera.fov = lerpf(fov,clampf(5400.0/maxf(1.0,offset.length()),32.0,78.0),smoothstep(0.0,1.0,t))
	if offset.length_squared()>1.0:
		camera.look_at(boss.position,Vector3.FORWARD if absf(offset.normalized().y)>0.99 else Vector3.UP)
	boss.rotation.z = lerpf(bank,-0.8,t)

func _home(t: float) -> void:
	if not homecoming:
		homecoming = true
		var world: Node3D = arena.world
		game.clouds.hide()
		world.daylight.set_shader_parameter("cloud_base",2450.0)
		var district := District.new()
		world.add_child(district)
		district.setup(world)
		district.liberate()
		var tower := Tower.new()
		world.add_child(tower)
		tower.position = Lift.ANCHOR
		tower.setup()
		tower.set_progress(1.0)
		game.hud.redraw()
	var camera: Camera3D = arena.camera
	camera.fov = 58.0
	camera.position = Lift.ANCHOR+Vector3(430-104*t,225-47*t,390-96*t)
	camera.look_at(Lift.ANCHOR+Vector3(-48,114,-630))
