extends Node3D

# The boss above the clouds. It lives on the same map as everything else, only higher: every so
# often in endless flight it turns up over the cloud layer, keeping ahead of the jet, and waits.
# Climb through the clouds and the fight is on; the waves hold off until it is over. The jet is
# flown exactly as everywhere else: same controls, camera, gun, lock-on and hull. The boss runs,
# weaving and now and then dashing, and throws patterns of slow rounds back at whoever chases it.
# Stay with it: too far away for too long, back down to the coast for one, and it is gone.

const Clouds := preload("res://cloud_sea.gd")
const SkyHull := preload("res://fleet/sky_dreadnought.gd")
const Sweep := preload("res://boss_sweep.gd")
const EnemyRounds := preload("res://fleet/enemy_rounds.gd")
const FIRST_TRIGGER := 20.0     # seconds of endless flight before the first boss
const REPEAT_AFTER := 120.0     # and after each fight, this long until the next
const OUTRO_SECONDS := 2.6
const ESCAPE_SECONDS := 6.0     # a boss that got away is let out of sight first
# Only the campaign finale relocates the arena above the storm.
var battle_height := Clouds.TOP+75.0
var fight_from: float:
	get: return battle_height-100.0
var battle_floor: float:
	get: return battle_height-50.0
var battle_roof: float:
	get: return battle_height+110.0
const WAIT_AHEAD := 260.0
const BOSS_HP := [1100,1300,1500]
const BOSS_BONUS := 120
const ROUND_REACH := 5.0        # squared distance at which a round hits, as the enemy rounds' own
const ROUND_LIFE := 8.0
const ROUND_CAP := 700

# Keeping up with it.
const START_AHEAD := 140.0
const BOSS_PACE := 0.86         # of the jet's cruise speed, so a steady chase closes in
const DASH_PACE := 1.55         # a dash outruns cruise; a boost keeps up
const DASH_SECONDS := 6.0
const DASH_EVERY := 17.0
const LOST_RANGE := 340.0       # past this the boss is slipping away
const LOST_SECONDS := 8.0       # and after this long out there, it is gone
const FIRE_RANGE := 430.0

const WALL_STEP := 5.0          # between the rounds of a wall
const GAP_RADIUS := 10.0

# Mines unfold from both engine banks, leaving a passage between the two arcs.
const GUN_SECONDS := 5.6
const GUN_SPACING := 1.9       # from one burst of the cannons to the next
# Swarm: a ring of homing missiles opens around the jet, then closes. They fly faster than it
# cruises and slower than it boosts, so the way out is forward, at the boss.
const SWARM := [10,12,14]       # missiles, by phase
const SWARM_RADIUS := 58.0
const SWARM_HOLD := 2.0
const SWARM_FLIGHT := 1.35      # the boss runs on ahead meanwhile, leaving room to break out into
const SWARM_BURN := 2.0
# Laser: a long beam sweeps across at the height the jet had when it locked on. Too wide to run
# round and too quick to outfly sideways: climb over it or dive under.
const SWEEPS := [2,3,3]         # by phase; from the second on each comes with a twin above or below
const SWEEP_ANGLE := 0.95       # radians to either side
const SWEEP_WARNING := 0.9      # chevrons mark the path before each sweep
const SWEEP_SECONDS := 2.1
const SWEEP_GAP := 0.5
const BEAM_LENGTH := 420.0
const BEAM_REACH := 4.5
const TWIN_OFFSET := 22.0       # metres between the two at the jet's range
# Tail: the boss brakes, lets the jet go by and hangs on its tail, guns on a visible line. Make it
# overshoot (brake, loop) or turn inside it, and it is caught out, overheated for longer.
const TAIL_BEHIND := 45.0
const TAIL_SECONDS := 7.0
const TAIL_TURN := 0.55         # rad/s; the jet turns about twice as hard
const TAIL_AIM := 1.7           # how fast the guns' line follows the jet, per second
const TAIL_ROUND_SPEED := 118.0
const TAIL_HEAT := 4.5
enum Tail {NONE, PASS, HUNT, OVERTAKE}
# Every pattern leaves the boss overheated: slow, quiet and open.
const HEAT_SECONDS := 3.0
const HEAT_PACE := 0.62
const ELBOW_ROOM := 100.0       # closer than this it picks up speed, so a chase does not ram it
const HEAT_DAMAGE := 2

const MAGENTA := Color("#ff3d9a")
const ORANGE := Color("#ff8a1f")
const RED := Color("#ff4a36")
const VIOLET := Color("#b05cff")
const GAP_TINT := Color("#7dffb0")

enum State {IDLE, WAIT, FIGHT, OUTRO}
var state := State.IDLE
var timer := 0.0
var next_trigger := FIRST_TRIGGER
var level := 0

var game: Node
var pilot: Node3D
var fleet: Node3D
var shots: Node3D
var camera: Camera3D
var world: Node3D
var audio: Node
var trails: Node3D
var overlay: Control

var jet_velocity := Vector3.ZERO
var jet_before := Vector3.ZERO
var saved_flagship: Node3D
var banner := ""
var banner_time := 0.0
var clock := 0.0               # fight time
var events: Array = []         # [time, Callable], run as clock passes them
var next_pattern := 0.0
var pattern_step := 0
var next_dash := 0.0
var dash_left := 0.0
var running := 0.0             # seconds of running ahead of its own swarm
var firing := 0.0              # seconds of the cannon pattern still to go
var gun_turn := 0.0            # the boss's turn while it fires
var guns := preload("res://boss_guns.gd").new()
var heat_left := 0.0
var sweep_time := -1.0         # since the running sweep's warning began; below 0 there is none
var sweep_side := 1.0
var blades: Array[Sweep] = []
var sweep_audio := preload("res://boss_sweep_audio.gd").new()
var blades_used := 0
var sweep_muzzle := SkyHull.CORE
var tail := Tail.NONE
var tail_time := 0.0
var tail_shot := 0.0
var tail_aim := Vector3.ZERO   # where the guns point, as seen from the boss
var tail_ahead := 0.0          # how long the jet has had it in front again
var tail_slip := 0.0           # and how long it has been out of reach of the guns
var sight: MeshInstance3D     # the line they fire down
var heat := 0.0                # eased, for the glow
var lost_left := LOST_SECONDS
var won := false
var finale  # Set only for the last campaign sortie.
var duel    # and with it the free-flying boss that fights back (boss_duel.gd).
var escort_left := 0.0 # seconds the fighters it called in stay for
const GLITCH_SECONDS := 0.95
var glitch: ColorRect
var squad := 0         # fighters in the squad still to be wiped out for its reward, and the
var squad_kills := 0   # fleet's tally when they came
var poised := false # a pattern is due and the boss is getting into place for it

# Practice, from the hangar's training page: the fight starts at once and starts over whichever way it
# ends. Keys pick one pattern to drill and set how hard it comes (practice_key). 1-3 and Tab stay
# the camera's and the lock's, as in any flight.
const DRILLS := {KEY_5:"guns",KEY_6:"swarm",KEY_7:"laser",KEY_8:"tail",KEY_0:""}
const OLD_DRILLS := ["wall","fan","spiral"] # KEY_9 goes round them
const PHASE_HULL := [1.0,0.66,0.33]
var practice := false
var drill := ""          # the one pattern to repeat; empty for the whole fight
var tempo := 1.0         # how fast rounds fly
var unhurt := false      # hits are counted but cost nothing
var spared := 0.0        # while unhurt, the pause between counted hits
var hits := 0

var boss := Boss.new()
var rings: Array[MeshInstance3D] = []
var gaps: Array = []           # [velocity, ring] of each wall's gap on its way
var bullets := MultiMeshInstance3D.new()
var b_pos := PackedVector3Array()
var b_vel := PackedVector3Array()
var b_life := PackedFloat32Array()
var b_tint := PackedColorArray()
var b_drag := PackedFloat32Array() # how fast it slows to a stop; 0 for a round that flies on
var b_size := PackedFloat32Array()

# A flagship of its own: while it fights it stands in for the fleet's, so the lock, the missiles,
# the radar and the HUD's boss panel all treat it as they treat that one.
class Boss extends "res://fleet/flagship.gd":
	var hull := SkyHull.new()
	var arena: Node3D
	var heading := 0.0
	var pace := 0.0
	var turn := 0.0
	var tint := Color.WHITE
	var glow := 0.0

	func _init() -> void:
		model = hull

	func _build_burn() -> void:
		super._build_burn()
		# Wispy exhaust rather than opaque spheres obscuring the boss at close range.
		var plume := QuadMesh.new()
		var smoke := StandardMaterial3D.new()
		smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke.vertex_color_use_as_albedo = true
		smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		smoke.billboard_keep_scale = true
		var mask := GradientTexture2D.new()
		mask.fill = GradientTexture2D.FILL_RADIAL
		mask.fill_from = Vector2(0.5,0.5)
		mask.fill_to = Vector2(1.0,0.5)
		mask.gradient = Gradient.new()
		mask.gradient.set_color(0,Color.WHITE)
		mask.gradient.set_color(1,Color(1,1,1,0))
		mask.gradient.add_point(0.63,Color(1,1,1,0.30))
		smoke.albedo_texture = mask
		plume.material = smoke
		plume.size = Vector2.ONE*3.7
		burn.mesh = plume
		burn.lifetime = 1.18
		burn.amount = 44
		burn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func hit(point: Vector3, damage: int = 1) -> bool:
		if visible and arena.duel and arena.duel.behind_shield(point):
			arena.duel.struck = 1.0
			flash = 0.0
			return true
		if not visible or not model.contains_point(to_local(point)): return false
		return arena.boss_hit(point,damage)

func setup(flight: Node) -> void:
	game = flight
	pilot = flight.get_node("View/Aircraft")
	fleet = flight.get_node("View/Drones")
	shots = flight.get_node("View/Shots")
	camera = flight.get_node("View/Camera")
	world = flight.get_node("View/World")
	audio = flight.get_node("View/Audio")
	trails = flight.get_node("View/Trails")
	_build()
	trails.follow(boss,[Vector3(-25.5,2.9,2.6),Vector3(25.5,2.9,2.6)],1.0,0.3)
	overlay = Overlay.new()
	overlay.arena = self
	var layer := CanvasLayer.new()
	layer.layer = 6
	flight.add_child(layer)
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pilot.ceiling = battle_roof

func _build() -> void:
	boss.arena = self
	# Share the player's light and weather, but keep damage flashes local.
	boss.hull.plating = world.airframe_paint.duplicate()
	add_child(boss) # hides itself
	# The gap in a wall of rounds: a green ring that flies with the wall, to be flown through.
	var ring := TorusMesh.new()
	ring.inner_radius = GAP_RADIUS-2.2
	ring.outer_radius = GAP_RADIUS-1.4
	ring.rings = 32
	ring.ring_segments = 6
	var ring_paint := StandardMaterial3D.new()
	ring_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_paint.albedo_color = GAP_TINT
	ring.material = ring_paint
	for i in 5:
		var mark := MeshInstance3D.new()
		mark.mesh = ring
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.hide()
		add_child(mark)
		rings.append(mark)
	_build_beams()
	add_child(guns)
	guns.setup(self)
	var ball := QuadMesh.new()
	var round_paint := ShaderMaterial.new()
	round_paint.shader = preload("res://boss_round.gdshader")
	ball.material = round_paint
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = ball
	many.instance_count = ROUND_CAP
	many.visible_instance_count = 0
	bullets.multimesh = many
	bullets.layers = 2
	bullets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The fight roams for kilometres, so never cull the rounds by where they started.
	bullets.custom_aabb = AABB(Vector3.ONE*-1e5,Vector3.ONE*2e5)
	add_child(bullets)

func _glow_paint(tint: Color, near: float, far: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_color = tint
	# Thins out right by the camera, so nothing bright ever sweeps across the whole view.
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = near
	paint.distance_fade_max_distance = far
	return paint

# A rod along -Z from its parent's origin.
func _rod(radius: float, paint: Material) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = BEAM_LENGTH
	shape.radial_segments = 8
	shape.rings = 12
	shape.material = paint
	var rod := MeshInstance3D.new()
	rod.mesh = shape
	rod.rotation.x = PI*0.5
	rod.position.z = -BEAM_LENGTH*0.5
	rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return rod

func _build_beams() -> void:
	add_child(sweep_audio)
	sweep_audio.prepare(SWEEP_WARNING,SWEEP_SECONDS)
	for i in 2:
		var blade := Sweep.new()
		blade.setup(BEAM_LENGTH,SWEEP_ANGLE)
		blade.hide()
		add_child(blade)
		blades.append(blade)
	sight = _rod(0.12,_glow_paint(Color(RED,0.75),8.0,26.0))
	var mount := Node3D.new()
	mount.add_child(sight)
	add_child(mount)
	mount.hide()

func active() -> bool:
	return state >= State.FIGHT

# Normal flight: once its time has come the boss waits above the clouds for the jet to climb.
func watch(dt: float) -> void:
	_tick_banner(dt)
	if state == State.IDLE:
		if game.survival_seconds < next_trigger or _held_off(): return
		state = State.WAIT
		level = mini(level,BOSS_HP.size()-1)
		boss.heading = pilot.heading
		boss.position = _waiting_post()-Basis(Vector3.UP,pilot.heading).z*400.0
		boss.hull.update_lights(Color.WHITE,0.,0.,1)
		boss.burn.emitting = false
		boss.show()
		_say("구름 위 거대 반응 · 올라가면 보스전",3.2)
		audio.one_shot("warning_beep",-10)
	if state != State.WAIT: return
	var post := _waiting_post()
	var before := boss.position
	boss.position += ((post-boss.position)*(1.0-exp(-dt*0.8))).limit_length(pilot.cruise_speed*3.0*dt)
	boss.heading = lerp_angle(boss.heading,pilot.heading,1.0-exp(-dt*1.2))
	boss.rotation = Vector3(0.0,boss.heading,0.0)
	boss.velocity = (boss.position-before)/maxf(dt,0.0001)
	if pilot.position.y >= fight_from and boss_range() < LOST_RANGE*1.6 and not _held_off(): _engage()

# Wait until the fleet's flagship leaves.
func _held_off() -> bool:
	return fleet.boss_started

func _waiting_post() -> Vector3:
	var ahead: Vector3 = pilot.position-Basis(Vector3.UP,pilot.heading).z*WAIT_AHEAD
	return Vector3(ahead.x,battle_height+12.0,ahead.z)

func start_now() -> void:
	if state == State.IDLE: next_trigger = 0.0

# --- Practice ---------------------------------------------------------------------------------
# Straight up to the boss, heading away from the sun and a little across it, so it does not glare.
func begin_practice() -> void:
	var heading: float = pilot.heading
	if world.get("sun"):
		var toward: Vector3 = world.sun.global_basis.z
		var away := Vector2(-toward.x,-toward.z)
		if away.length() > 0.1:
			away = away.normalized().rotated(0.6)
			heading = atan2(-away.x,-away.y)
	_put_jet(Vector3(pilot.position.x,battle_height,pilot.position.z),heading)
	_ahead_of_jet()
	_engage()

# From the top, without leaving the clouds: the boss turns up ahead of the jet again.
func restart_fight(message: String, from_phase := 1) -> void:
	if pilot.position.y < fight_from: _put_jet(Vector3(pilot.position.x,battle_height,pilot.position.z),pilot.heading)
	_ahead_of_jet()
	_begin_fight(from_phase)
	state = State.FIGHT
	fleet.hull = fleet.max_hull
	fleet.grace = 1.0
	shots.secondary.replenish(shots.secondary.capacity)
	_say(message,1.6)

# Returns true when the key was one of practice's own.
func practice_key(key: Key) -> bool:
	if state < State.FIGHT: return DRILLS.has(key) or key == KEY_9
	if DRILLS.has(key):
		drill = DRILLS[key]
		restart_fight("전체 전투" if drill == "" else "반복 · "+NAMES[drill],boss.phase if drill != "" else 1)
		return true
	match key:
		KEY_9:
			drill = OLD_DRILLS[(OLD_DRILLS.find(drill)+1)%OLD_DRILLS.size()]
			restart_fight("반복 · "+NAMES[drill],boss.phase)
		KEY_T: restart_fight("%d단계부터" % (boss.phase%3+1),boss.phase%3+1)
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			level = clampi(level+(1 if key == KEY_BRACKETRIGHT else -1),0,BOSS_HP.size()-1)
			restart_fight("난이도 %d" % (level+1),boss.phase)
		KEY_MINUS, KEY_EQUAL:
			tempo = clampf(snappedf(tempo+(0.1 if key == KEY_EQUAL else -0.1),0.1),0.5,1.5)
			_say("탄 속도 %d%%" % roundi(tempo*100.0),1.0)
		KEY_G:
			unhurt = not unhurt
			_say("무적 켜짐" if unhurt else "무적 꺼짐",1.0)
		KEY_R: restart_fight("다시 시작",boss.phase if drill != "" else 1)
		_: return false
	return true

# --- Starting and ending ---------------------------------------------------------------------
func _engage() -> void:
	fleet.suspended = true
	fleet.clear_for_arena()
	_begin_fight(1)
	state = State.FIGHT
	fleet.escorting = finale != null # the boss's own guns use the fighters' rounds
	timer = 0.0
	jet_before = pilot.position
	saved_flagship = fleet.flagship
	fleet.flagship = boss
	shots.designated = null
	audio.one_shot("boss",-19)
	_say("드레드노트 격파 · 과열되면 피해가 2배로 들어갑니다" if finale else "보스를 추격하라 · 너무 멀어지면 놓침",2.8)

func _ahead_of_jet() -> void:
	boss.heading = pilot.heading
	boss.position = pilot.position-Basis(Vector3.UP,pilot.heading).z*START_AHEAD
	boss.position.y = clampf(boss.position.y,battle_height-15.0,battle_height+40.0)
	boss.rotation = Vector3(0.0,boss.heading,0.0)

func _begin_fight(from_phase: int) -> void:
	if finale and not duel:
		duel = preload("res://boss_duel.gd").new()
		add_child(duel)
		duel.setup(self)
		fleet.player_hit.connect(func(_at: Vector3, _from: Vector3): hits += 1)
	poised = false
	squad = 0
	clock = 0.0
	hits = 0
	won = false
	pattern_step = 0
	events.clear()
	_clear_bullets()
	next_pattern = 7.0 if finale else 2.0
	next_dash = DASH_EVERY*0.7
	dash_left = 0.0
	firing = 0.0
	running = 0.0
	_stop_sweep()
	_stop_tail()
	heat_left = 0.0
	heat = 0.0
	lost_left = finale.LOST_TIME if finale else LOST_SECONDS
	fleet.flagship_stay = lost_left
	boss.phase = from_phase
	boss.durability = finale.TOTAL_HP if finale else BOSS_HP[level]
	boss.hp = ceili(boss.durability*PHASE_HULL[from_phase-1])
	boss.trailing_hp = boss.hp
	boss.flash = 0.0
	boss.glow = 0.0
	boss.turn = 0.0
	boss.pace = pilot.cruise_speed*BOSS_PACE
	boss.velocity = -boss.basis.z*boss.pace
	boss.show()
	if duel: duel.begin()

func _put_jet(at: Vector3, heading: float) -> void:
	pilot.heading = heading
	for field in ["pitch","bank","roll_velocity","yaw_velocity","pitch_velocity","keyboard_bank","lateral_speed","wheel_pitch","wheel_velocity","pending_pitch","loop_sign","loop_elapsed","spin_direction"]:
		pilot.set(field,0.0)
	pilot.rotation = Vector3(0.0,heading,0.0)
	pilot.position = at
	jet_before = at
	camera.follow_position = at+Basis(Vector3.UP,heading)*Vector3(0,camera.chase_height,camera.chase_distance)
	camera.position = camera.follow_position
	trails.clear()

func _leave() -> void:
	state = State.IDLE
	_clear_bullets()
	boss.hide()
	boss.burn.emitting = false
	fleet.flagship = saved_flagship
	shots.designated = null
	shots.locked = null
	fleet.suspended = false
	next_trigger = game.survival_seconds+REPEAT_AFTER

# Each physics frame while active(), once flight.gd has flown the jet as in any other flight.
func step(dt: float) -> void:
	_tick_banner(dt)
	timer += dt
	jet_velocity = (pilot.position-jet_before)/maxf(dt,0.0001)
	jet_before = pilot.position
	clock += dt
	_advance_boss(dt)
	_advance_bullets(dt)
	guns.advance(dt)
	# With fighters about, the fleet flies the rounds (drones.gd).
	if not fleet.escorting and fleet.rounds.advance(dt,pilot,world): _strike(fleet.rounds.last_hit_from)
	# Escorts hold their fire while a pattern or a charge is on: one thing to dodge at a time.
	if fleet.escorting and duel and (not events.is_empty() or duel.move == duel.Move.CHARGE or tail != Tail.NONE): fleet.fire_spacing = maxf(fleet.fire_spacing,0.4)
	if fleet.escorting and duel:
		if squad > 0 and fleet.defeated-squad_kills >= squad:
			squad = 0
			fleet.hull = mini(fleet.max_hull,fleet.hull+finale.SQUAD_REPAIR)
			shots.secondary.replenish(2)
			_say("분대 전멸  ·  기체 정비 +%d  ·  미사일 +2" % finale.SQUAD_REPAIR,2.0)
		escort_left -= dt
		if escort_left <= 0.0: squad = 0
		if escort_left <= 0.0: fleet.recall_escorts(pilot)
	if state == State.FIGHT: _advance_fight(dt)
	elif practice:
		if timer >= OUTRO_SECONDS: restart_fight("다시 도전")
	elif timer >= (OUTRO_SECONDS if won else ESCAPE_SECONDS): _leave()

func _advance_fight(dt: float) -> void:
	_run_events()
	var away := boss_range()
	# Out of reach the clock runs; back within reach it recovers twice as fast.
	# With the boss on its tail the jet is the one being chased: that clock stands still.
	var limit: float = finale.LOST_TIME if finale else LOST_SECONDS
	var reach: float = finale.LOST_RADIUS if finale else LOST_RANGE
	if tail == Tail.NONE and not (duel and heat_left > 0.0): lost_left = clampf(lost_left+(-dt if away > reach else dt*2.0),0.0,limit)
	fleet.flagship_stay = lost_left
	if lost_left <= 0.0:
		_lose()
		return
	# The hull is solid: scraping it costs the same as a round.
	if boss.model.contains_point(boss.to_local(pilot.position)) or (duel and duel.behind_shield(pilot.position,duel.SHIELD_TOUCH)): _strike(pilot.position.direction_to(boss.position))
	heat_left = maxf(0.0,heat_left-dt)
	_advance_sweep(dt)
	if tail != Tail.NONE: _advance_tail(dt)
	if duel:
		_advance_duel(dt)
		return
	if state == State.FIGHT and tail == Tail.NONE and clock >= next_pattern and events.is_empty() and away < FIRE_RANGE: _next_pattern()

# Between patterns the two spar. When one is due the boss first flies to where it will tell.
func _advance_duel(dt: float) -> void:
	var free: bool = state == State.FIGHT and tail == Tail.NONE and events.is_empty() and heat_left <= 0.0
	poised = free and clock >= next_pattern
	if not free: return
	if not poised: duel.spar(dt)
	elif duel.pose(finale.pattern(pattern_step),dt):
		poised = false
		_next_pattern()

# --- Boss ---------------------------------------------------------------------------------------
func boss_range() -> float:
	return pilot.position.distance_to(boss.position)

# It weaves off across the clouds, a little slower than the jet, easing up for a jet that has
# fallen behind and dashing away at intervals.
func _advance_boss(dt: float) -> void:
	if duel and state == State.FIGHT:
		duel.fly(dt)
		_advance_glow(dt)
		return
	if state == State.OUTRO and won: boss.pace = move_toward(boss.pace,0.0,dt*12.0)
	else:
		var cruise: float = pilot.cruise_speed
		if state == State.FIGHT and drill == "" and tail == Tail.NONE and clock >= next_dash and events.is_empty() and heat_left <= 0.0 and boss_range() < LOST_RANGE*0.75:
			dash_left = 3.5 if finale else DASH_SECONDS
			next_dash = clock+DASH_EVERY-2.0*(boss.phase-1)
			next_pattern = maxf(next_pattern,clock+dash_left*0.6)
			_say("보스 급가속 · Shift 부스트로 추격",1.8)
			audio.one_shot("warning_beep",-14)
		dash_left = maxf(0.0,dash_left-dt)
		var goal := cruise*(DASH_PACE if dash_left > 0.0 else (BOSS_PACE if boss_range() < LOST_RANGE*0.9 else 0.72))
		running = maxf(0.0,running-dt)
		if running > 0.0: goal = cruise*SWARM_FLIGHT
		if heat_left > 0.0: goal = cruise*HEAT_PACE
		if state == State.FIGHT and tail == Tail.NONE:
			var near := clampf((ELBOW_ROOM-boss_range())/(ELBOW_ROOM-35.0),0.0,1.0)
			goal = maxf(goal,lerpf(goal,maxf(cruise,pilot.speed)*1.05,near))
		if state == State.OUTRO: goal = cruise*3.0
		if tail != Tail.NONE: goal = _tail_pace(cruise)
		boss.pace = move_toward(boss.pace,goal,dt*cruise*(0.6 if tail == Tail.NONE else 1.3))
	var swing := (0.17*sin(clock*0.33)+0.11*sin(clock*0.71+1.0))*(1.0+0.15*level)
	if finale: swing += 0.042
	firing = maxf(0.0,firing-dt)
	if firing > 0.0: swing = gun_turn
	if tail != Tail.NONE: swing = _tail_swing()
	boss.turn = lerpf(boss.turn,swing*(0.3 if dash_left > 0.0 else 1.0),1.0-exp(-dt*(1.5 if tail == Tail.NONE else 5.0)))
	boss.heading = wrapf(boss.heading+boss.turn*dt,-PI,PI)
	var before := boss.position
	boss.position += -Basis(Vector3.UP,boss.heading).z*boss.pace*dt
	var height := battle_height+12.0+16.0*sin(clock*0.21)
	if state == State.OUTRO: height = boss.position.y-60.0 if won else battle_roof+200.0
	var lift := 13.0
	if tail != Tail.NONE:
		# Over the jet as the two change places, then just above its wake.
		# Once it draws level it stays well over the jet, clear of a loop.
		var level_with := boss.position-pilot.position
		var behind := level_with.dot(Basis(Vector3.UP,pilot.heading).z)
		height = pilot.position.y+(10.0 if tail == Tail.HUNT and behind > 30.0 else 26.0)
		height = maxf(height,battle_floor)
		lift = 30.0
	boss.position.y = move_toward(boss.position.y,height,dt*lift)
	boss.velocity = (boss.position-before)/maxf(dt,0.0001)
	boss.rotation = Vector3(0.0,boss.heading,clampf(boss.turn*1.6,-0.45,0.45))
	_advance_glow(dt)

func _advance_glow(dt: float) -> void:
	boss.flash = maxf(0.0,boss.flash-dt)
	boss.glow = maxf(0.0,boss.glow-dt)
	if boss.flash <= 0.0: boss.trailing_hp = move_toward(boss.trailing_hp,boss.hp,dt*boss.durability*0.85)
	boss.burn.emitting = boss.visible and (boss.phase >= 3 or heat_left > 0.0)
	if boss.burn.emitting: boss.burn.global_position = boss.transform*boss.REAR_PODS[0]
	# Overheated, it glows like a coal: eased in and out, never blinking.
	heat = move_toward(heat,1.0 if heat_left > 0.0 and state == State.FIGHT else 0.0,dt*3.0)
	var charge := sin(PI*clampf(boss.glow/0.8,0.0,1.0))
	if sweep_time >= 0.0: charge = smoothstep(0.0,SWEEP_WARNING,sweep_time)
	var throttle := smoothstep(BOSS_PACE,DASH_PACE,boss.pace/pilot.cruise_speed)
	boss.hull.update_lights(boss.tint,charge,heat,boss.phase,throttle,boss.flash)

# The fleet draws the impact itself, as for its own flagship.
func boss_hit(_point: Vector3, damage: int) -> bool:
	if state != State.FIGHT: return false
	if finale: return finale.hit(damage)
	boss.flash = 0.1
	if drill != "": return true # a drilled pattern goes on until another key is pressed
	boss.hp = maxi(0,boss.hp-damage*(HEAT_DAMAGE if heat_left > 0.0 else 1))
	if boss.hp == 0:
		_win()
		return true
	var share := float(boss.hp)/boss.durability
	if boss.phase < 3 and share <= PHASE_HULL[boss.phase]: _break_phase(boss.phase+1)
	return true

func _break_phase(next: int) -> void:
	boss.phase = next
	events.clear()
	guns.cease_fire()
	firing = 0.0
	_stop_sweep()
	next_pattern = clock+1.6+heat_left
	shots.secondary.replenish(4)
	audio.one_shot("boss",-13)
	_say("보스 %d단계 · 미사일 +4" % next,1.8)
	for i in 3:
		fleet.impact.emit(boss.transform*Vector3(randf_range(-12,12),2.5,randf_range(-14,14)),true,true,false)

func _win() -> void:
	state = State.OUTRO
	timer = 0.0
	won = true
	events.clear()
	if duel:
		duel.hold_fire()
		fleet.clear_for_arena()
		fleet.escorting = false
	_stop_sweep()
	_stop_tail()
	_clear_bullets()
	dash_left = 0.0
	if not finale: audio.one_shot("clear",-12) # The campaign plays its result cue in flight_audio.
	# Bind the blasts to the arena so an immediate retry cannot play effects
	# on the previous scene's detached audio players.
	var blasts := create_tween()
	for i in 7:
		if i>0: blasts.tween_interval(0.14)
		blasts.tween_callback(_blast.bind(i==6))
	blasts.tween_interval(0.26)
	blasts.tween_callback(func():
		if state == State.OUTRO: boss.hide())
	if practice:
		_say("보스 격파 · %d초 · 피격 %d회" % [ceili(clock),hits],OUTRO_SECONDS)
		return
	if game.story_mode:
		_say("드레드노트 격파",1.4)
		return
	var bonus := BOSS_BONUS+40*level
	fleet.award_bonus("구름 위 보스 격파",bonus)
	_say("보스 격파 · +%d CR" % bonus,OUTRO_SECONDS)
	level += 1

func _blast(last: bool) -> void:
	if state!=State.OUTRO or not won: return
	var at := boss.transform*Vector3(randf_range(-14,14),2.5,randf_range(-14,14))
	fleet.impact.emit(at,true,true,last)

func _lose() -> void:
	state = State.OUTRO
	timer = 0.0
	won = false
	events.clear()
	guns.cease_fire()
	if duel: duel.hold_fire()
	_stop_sweep()
	if not finale: audio.one_shot("over",-14)
	_say("놓침 · 패배 · %d초 추격" % floori(clock),OUTRO_SECONDS)

# --- Patterns -----------------------------------------------------------------------------------
# Each pattern is a telegraph (the boss glows in the pattern's colour and its name shows), then a
# run of timed emissions queued as events on the fight clock. Rounds carry the boss's own speed, so
# for a jet chasing it they come on slowly whatever the two are doing; they are led to where a jet
# that flies straight on would be, so any steady change of course slips them.
# The guns and the swarm are the fight: each asks for a manoeuvre, not a sidestep. The fan, the spiral
# and the wall, from before the fight was a chase, are kept as drills to compare them with.
const PLAN := [
	["guns","swarm","laser"],
	["tail","laser","swarm","guns"],
	["laser","tail","guns","swarm"],
]
const NAMES := {"guns":"기관포 연사 · 크게 꺾어 피하세요","swarm":"포위 미사일 · Shift로 돌파","laser":"회전 레이저 · 예고선을 벗어나세요","tail":"보스 급제동 · 뒤를 노린다","wall":"탄막 벽 · 초록 고리 통과","fan":"조준 부채탄","spiral":"조여드는 나선탄"}

func _next_pattern() -> void:
	var plan: Array = PLAN[boss.phase-1]
	var kind: String = drill if drill != "" else plan[pattern_step % plan.size()]
	if finale: kind = finale.pattern(pattern_step)
	guns.cease_fire()
	pattern_step += 1
	var pace := (1.0+0.1*level+0.07*(boss.phase-1))*tempo
	boss.tint = {"guns":RED,"swarm":RED,"laser":MAGENTA,"tail":RED,"fan":ORANGE,"spiral":MAGENTA,"wall":VIOLET,"cascade":MAGENTA,"charge":RED,"summon":RED,"strafe":RED}[kind]
	boss.glow = 0.8
	_say(finale.WARNINGS[kind] if finale else NAMES[kind],2.0)
	audio.one_shot("warning_beep",-19,0.82)
	var start := clock+0.8
	var length := 0.0
	match kind:
		"guns": length = _guns(start)
		"swarm": length = _swarm(start)
		"laser": length = _laser(start)
		"cascade":
			length = _laser(start)
			_at(start+length,duel.charge.bind(2,true))
			next_pattern = INF
			return
		"charge":
			duel.charge(1 if boss.phase < 3 else 2,true)
			next_pattern = INF # the last charge ends it (_end_pattern)
			return
		"strafe":
			duel.strafe(1 if boss.phase < 3 else 2,true)
			next_pattern = INF
			return
		"summon":
			_at(start-0.3,_glitch)
			_at(start+0.1,_summon)
			next_pattern = start+finale.ESCORT_SPELL
			return
		"tail":
			if duel:
				duel.start_hunt()
				return
			tail = Tail.PASS # ends when the jet has shaken it, or it gives up
			tail_time = 0.0
			return
		"fan": length = _fan(start,3 if boss.phase < 3 else 5,pace)
		"spiral": length = _spiral(start,3.0,pace)
		"wall": length = _wall(start,2 if boss.phase < 3 else 3,pace)
	_at(start+length,_overheat)
	next_pattern = start+length+(finale.EXPOSURE+finale.sparring() if finale else HEAT_SECONDS+1.2)
	if duel: duel.keep(0.8+length)

# A pattern whose length depends on the flying has come to its end.
func _end_pattern() -> void:
	events.clear()
	_overheat()
	next_pattern = clock+finale.EXPOSURE+finale.sparring()

# The picture breaks up for a moment as the squad comes through.
func _glitch() -> void:
	if glitch == null:
		glitch = ColorRect.new()
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://screen_glitch.gdshader")
		glitch.material = paint
		glitch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var layer := CanvasLayer.new()
		layer.layer = 7 # over the HUD, under the pause menu
		game.add_child(layer)
		layer.add_child(glitch)
		glitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glitch.show()
	var run := create_tween()
	run.tween_method(_tear,0.0,1.0,GLITCH_SECONDS)
	run.tween_callback(glitch.hide)
	audio.one_shot("boss",-15,1.5)

func _tear(t: float) -> void:
	glitch.material.set_shader_parameter("amount",smoothstep(0.0,0.14,t)*(1.0-smoothstep(0.55,1.0,t)))
	glitch.material.set_shader_parameter("clock",t*GLITCH_SECONDS)

# A fighter stands as a red hologram first, then turns solid.
func _project(drone: Node3D) -> void:
	var light := ShaderMaterial.new()
	light.shader = preload("res://hologram.gdshader")
	light.set_shader_parameter("cell",0.0)
	light.set_shader_parameter("body",0.5)
	drone.model.material_override = light
	var run := drone.create_tween()
	run.tween_method(func(t: float): light.set_shader_parameter("strength",t),0.2,1.2,0.5)
	run.tween_callback(func():
		drone.model.material_override = drone.paint
		drone.model.material_overlay = light)
	run.tween_method(func(t: float): light.set_shader_parameter("strength",t),1.2,0.0,0.7)
	run.tween_callback(func(): drone.model.material_overlay = null)

# A squad takes shape in a wide V about the boss, flies on with it and breaks off in pairs.
func _summon() -> void:
	var kinds: Array = finale.ESCORTS[boss.phase-1]
	for i in kinds.size():
		var side := -1.0 if i%2 == 0 else 1.0
		var row := floori(i/2.0)
		var post := Basis(Vector3.UP,boss.heading)*Vector3(side*(36.0+15.0*row),5.0-3.0*row,-4.0+13.0*row)
		var drone: Node3D = fleet.deploy_raider(kinds[i],boss.position+post,pilot)
		if drone == null: continue
		drone.max_hp = finale.ESCORT_HP
		drone.hp = drone.max_hp
		squad_kills = fleet.defeated
		squad = i+1
		fleet.peel_off(drone,boss.heading-side*0.12*(row+1),boss.pace,1.3+0.6*(2-row))
		_project(drone)
	escort_left = finale.ESCORT_STAY
	audio.one_shot("launch",-12)

func _overheat() -> void:
	heat_left = finale.EXPOSURE if finale else HEAT_SECONDS
	if duel:
		duel.hold_fire()
		duel.vent(heat_left)
	_say("보스 과열  ·  지금 공격! 피해 %d배" % HEAT_DAMAGE if finale else "보스 과열 · 지금 공격! 피해 %d배" % HEAT_DAMAGE,HEAT_SECONDS*0.7)
	audio.one_shot("warning_beep",-19,1.15)

# Four distinct beats. The opening shifts across the flight path, then
# turns on its side. Later phases bank the formation along with the hull.
# Long streams from the cannons while it swings across the jet's path; each is led to the jet afresh.
func _guns(start: float) -> float:
	_at(start,func():
		firing = GUN_SECONDS
		gun_turn = 0.15 if randf() < 0.5 else -0.15)
	for burst in 3:
		_at(start+GUN_SPACING*burst,func(): guns.open_fire([9,11,13][boss.phase-1],2 if boss.phase == 1 else 4))
	return GUN_SECONDS

func _swarm(start: float) -> float:
	_at(start,func():
		running = SWARM_HOLD+1.5
		var count: int = SWARM[boss.phase-1]
		var facing := Basis(Vector3.UP,pilot.heading)
		var anchor := pilot.position
		var drift: Vector3 = -facing.z*pilot.cruise_speed
		for k in count:
			var angle := (k+0.5)*TAU/count
			# Abreast of the jet and a touch behind: what lies ahead is the only open side.
			var post := facing*Vector3(cos(angle)*SWARM_RADIUS,sin(angle)*SWARM_RADIUS*0.75,12.0)
			var from: Vector3 = boss.transform*Vector3(12.5*signf(cos(angle)),3.0,0.0)
			fleet.missiles.surround(from,post,anchor,drift,SWARM_HOLD,SWARM_BURN))
	return SWARM_HOLD+1.5

func _at(time: float, job: Callable) -> void:
	events.append([time,job])

func _run_events() -> void:
	var i := 0
	while i < events.size():
		if events[i][0] <= clock:
			var job: Callable = events[i][1]
			events.remove_at(i)
			job.call()
		else:
			i += 1

# --- Laser ---
func _laser(start: float) -> float:
	var each := SWEEP_WARNING+SWEEP_SECONDS+SWEEP_GAP
	var count: int = SWEEPS[boss.phase-1]
	for s in count: _at(start+s*each,_begin_sweep.bind(s))
	return count*each-SWEEP_GAP

func _begin_sweep(index: int) -> void:
	sweep_time = 0.0
	sweep_side = -sweep_side
	blades_used = 1 if boss.phase == 1 else 2
	sweep_muzzle = SkyHull.CORE
	# Facing the jet it fires from the bow, so the beam does not pass through its own hull.
	if duel and boss.to_local(pilot.position).z < 0.0: sweep_muzzle = duel.MUZZLES[0]
	var from := boss.transform * sweep_muzzle
	var room_above := battle_roof-pilot.position.y
	var twin := 1.0 if randf() < 0.5 else -1.0
	if room_above < TWIN_OFFSET*1.3: twin = 1.0
	# Lock the plane during charge. Bank the return stroke instead of
	# replaying the first pass, with mirrored banks on the final phase.
	var roll: float = [0.0,0.52,-0.52][index]
	for i in blades_used:
		var to := pilot.position-from+Vector3.UP*(TWIN_OFFSET*twin*i)
		if to.length() < 1.0: to = Vector3.BACK
		var up := Vector3.UP if absf(to.normalized().y) < 0.99 else Vector3.FORWARD
		blades[i].basis = Basis.looking_at(to.normalized(),up)*Basis(Vector3.BACK,roll)
		blades[i].show()
	sweep_audio.trigger(sweep_side)
	_advance_sweep(0.0)

func _stop_sweep() -> void:
	sweep_time = -1.0
	sweep_audio.stop()
	for blade in blades: blade.hide()

func _advance_sweep(dt: float) -> void:
	if sweep_time < 0.0: return
	sweep_time += dt
	if sweep_time >= SWEEP_WARNING+SWEEP_SECONDS:
		_stop_sweep()
		return
	var burning := sweep_time >= SWEEP_WARNING
	var charge := minf(1.0,sweep_time/SWEEP_WARNING)
	var share := clampf((sweep_time-SWEEP_WARNING)/SWEEP_SECONDS,0.0,1.0)
	var angle := lerpf(-SWEEP_ANGLE,SWEEP_ANGLE,share)*sweep_side
	var struck := false
	for i in blades_used:
		var blade := blades[i]
		blade.position = boss.transform * sweep_muzzle
		blade.display(charge,burning,angle,sweep_side,share)
		if burning:
			var along := -(blade.basis*Basis(Vector3.UP,angle)).z.normalized()
			var near := Geometry3D.get_closest_point_to_segment(pilot.position,blade.position,blade.position+along*BEAM_LENGTH)
			struck = struck or near.distance_to(pilot.position) < BEAM_REACH
	if struck: _strike(pilot.position.direction_to(boss.position))

# --- Tail ---
func _stop_tail() -> void:
	tail = Tail.NONE
	tail_ahead = 0.0
	tail_slip = 0.0
	if sight: sight.get_parent().hide()

# It never slows below the jet's cruise while it hunts: that is what makes it overshoot.
func _tail_pace(cruise: float) -> float:
	match tail:
		Tail.PASS: return cruise*0.1
		Tail.HUNT: return cruise*(1.25 if boss_range() > 85.0 else 1.1)
	return maxf(cruise*2.2,pilot.speed+cruise*0.8)

func _tail_swing() -> float:
	if tail == Tail.PASS: return 0.0
	var to := pilot.position-boss.position
	var limit := TAIL_TURN
	if tail == Tail.OVERTAKE:
		to += -Basis(Vector3.UP,pilot.heading).z*150.0
		limit = 1.3
	return clampf(angle_difference(boss.heading,atan2(-to.x,-to.z))*2.5,-limit,limit)

func _advance_tail(dt: float) -> void:
	tail_time += dt
	var facing := -Basis(Vector3.UP,pilot.heading).z
	var ahead := (boss.position-pilot.position).dot(facing)
	match tail:
		Tail.PASS:
			if ahead < -TAIL_BEHIND:
				_begin_hunt()
			elif tail_time > 7.0: _shake_tail()
		Tail.HUNT:
			tail_aim = tail_aim.lerp(pilot.position-boss.position,1.0-exp(-dt*TAIL_AIM))
			var mount: Node3D = sight.get_parent()
			mount.position = boss.position
			mount.basis = Basis.looking_at(tail_aim.normalized(),Vector3.UP)
			tail_shot -= dt
			# Bursts of rounds down the line, with a pause between.
			if tail_shot <= 0.0 and fmod(tail_time,1.5) < 0.85:
				tail_shot = 0.11
				for side: float in [-1.0,1.0]:
					if duel: guns.fire_tracer(boss.position+mount.basis.x*side*9.0,boss.position-mount.basis.z*maxf(40.0,boss_range()))
					else: _add_round(boss.position+mount.basis.x*side*1.6,boss.velocity-mount.basis.z*TAIL_ROUND_SPEED,2.6,RED,0.0,0.8)
				audio.one_shot("patrol_cannon",-20,0.86)
			# In front of the jet again and going its way: the tables are turned.
			var same_way := facing.dot(-Basis(Vector3.UP,boss.heading).z) > -0.4
			tail_ahead = tail_ahead+dt if ahead > 12.0 and same_way else 0.0
			# Or it was turned inside of: the jet has slipped far off its nose and stayed there.
			var nose := -Basis(Vector3.UP,boss.heading).z.dot(boss.position.direction_to(pilot.position))
			tail_slip = tail_slip+dt if nose < 0.35 and ahead <= 12.0 else 0.0
			if tail_ahead > 0.25 or tail_slip > 0.6: _shake_tail()
			elif duel and tail_time > TAIL_SECONDS:
				_stop_tail()
				next_pattern = maxf(next_pattern,clock+2.0)
			elif tail_time > TAIL_SECONDS:
				sight.get_parent().hide()
				tail = Tail.OVERTAKE
				tail_time = 0.0
				_say("보스가 앞질러 간다 · 다시 추격",1.8)
		Tail.OVERTAKE:
			if ahead > 100.0 or tail_time > 7.0:
				_stop_tail()
				if finale:
					_overheat()
					next_pattern = clock+heat_left+1.2
					return
				next_pattern = clock+1.8

func _begin_hunt() -> void:
	tail = Tail.HUNT
	tail_time = 0.0
	tail_shot = 1.0
	tail_ahead = 0.0
	tail_slip = 0.0
	# The guns start well off to one side and swing in.
	tail_aim = pilot.position-boss.position+Basis(Vector3.UP,pilot.heading).x*(30.0 if randf() < 0.5 else -30.0)
	sight.get_parent().show()
	_say("꼬리 물림 · 브레이크(Space) · 공중제비(휠) · 급선회",2.6)
	audio.one_shot("warning_beep",-12)

func _shake_tail() -> void:
	_stop_tail()
	_overheat()
	if finale:
		_say("추격 역전  ·  보스 과열! 피해 %d배" % HEAT_DAMAGE,2.4)
		next_pattern = clock+heat_left+finale.sparring()
		return
	heat_left = TAIL_HEAT
	_say("뒤집기 성공 · 보스 과열! 피해 %d배" % HEAT_DAMAGE,2.4)
	next_pattern = clock+TAIL_HEAT+1.2

# A firing solution from a point on the hull: [facing the jet's path, speed, time to reach it].
func _solve(from: Vector3, speed: float) -> Array:
	var gap := pilot.position-from
	# Never less than a beat and a half to see it coming, however close the jet sits.
	speed = minf(speed,maxf(gap.length(),20.0)/1.5)
	var closing := jet_velocity-boss.velocity
	var time := gap.length()/speed
	for i in 3: time = minf(5.0,(gap+closing*time).length()/speed)
	return [Basis.looking_at((gap+closing*time).normalized(),Vector3.UP),speed,time]

# Aimed fans, level or tipped in turn.
func _fan(start: float, volleys: int, pace: float) -> float:
	for v in volleys:
		_at(start+v*0.55/pace,func():
			var from: Vector3 = boss.transform*Vector3(0,3,0)
			var shot := _solve(from,52.0*pace)
			var facing: Basis = shot[0]
			var speed: float = shot[1]
			var tip := Basis(Vector3.FORWARD,0.45*(v%3-1))
			for k in range(-3,4):
				_shoot(from,facing*(tip*(Basis(Vector3.UP,k*0.1)*Vector3.FORWARD))*speed,ORANGE)
			audio.one_shot("patrol_cannon",-17,0.78))
	return volleys*0.55/pace

# Arms from both wing pods, turning against each other while the circle they draw around the jet
# opens and closes: keep moving, and cross between arms as it tightens.
func _spiral(start: float, length: float, pace: float) -> float:
	for s in int(length/0.1):
		_at(start+s*0.1,func():
			var arms := 3 if boss.phase == 1 else 4
			var wide := 3.0+25.0*absf(cos(s*0.21))
			for side: float in [-1.0,1.0]:
				var from: Vector3 = boss.transform*Vector3(12.5*side,2.5,0)
				var shot := _solve(from,44.0*pace)
				var facing: Basis = shot[0]
				var speed: float = shot[1]
				var spread: float = wide/shot[2]
				for a in arms:
					var angle: float = s*0.19*side+a*TAU/arms
					_shoot(from,facing*Vector3(cos(angle)*spread,sin(angle)*spread,-speed),MAGENTA))
	return length

# Walls of rounds with one gap, ringed in green: fly through the ring, or go wide around it all.
func _wall(start: float, count: int, pace: float) -> float:
	for w in count:
		_at(start+w*2.0/pace,func():
			var from: Vector3 = boss.transform*Vector3(0,3,0)
			var shot := _solve(from,46.0*pace)
			var facing: Basis = shot[0]
			var speed: float = shot[1]
			var velocity := facing*Vector3(0,0,-speed)
			var gap := Vector2(randf_range(9.0,16.0)*(1.0 if randf() < 0.5 else -1.0),randf_range(-7.0,7.0))
			for x in range(-7,8):
				for y in range(-4,5):
					var spot := Vector2(x,y)*WALL_STEP
					if spot.distance_to(gap) >= GAP_RADIUS: _shoot(from+facing*Vector3(spot.x,spot.y,0),velocity,VIOLET)
			for mark in rings:
				if mark.visible: continue
				mark.basis = facing*Basis(Vector3.RIGHT,PI*0.5)
				mark.position = from+facing*Vector3(gap.x,gap.y,0)
				mark.show()
				gaps.append([velocity+boss.velocity,mark])
				break
			audio.one_shot("warning_beep",-18))
	return (count-1)*2.0/pace+1.2

# velocity: as seen from the boss.
func _shoot(from: Vector3, velocity: Vector3, tint: Color) -> void:
	if b_pos.size() >= ROUND_CAP: return
	_add_round(from,velocity+boss.velocity,ROUND_LIFE,tint,0.0,1.0)

func _add_round(from: Vector3, velocity: Vector3, life: float, tint: Color, drag: float, size: float) -> void:
	b_pos.append(from)
	b_vel.append(velocity)
	b_life.append(life)
	b_tint.append(tint)
	b_drag.append(drag)
	b_size.append(size)

func _clear_bullets() -> void:
	guns.cease_fire()
	fleet.rounds.clear()
	b_pos.clear()
	b_vel.clear()
	b_life.clear()
	b_tint.clear()
	b_drag.clear()
	b_size.clear()
	fleet.missiles.clear()
	bullets.multimesh.visible_instance_count = 0
	gaps.clear()
	for mark in rings: mark.hide()

func _advance_bullets(dt: float) -> void:
	spared = maxf(0.0,spared-dt)
	var at := pilot.position
	var struck := Vector3.ZERO
	var i := 0
	while i < b_pos.size():
		var before := b_pos[i]-jet_before
		b_pos[i] += b_vel[i]*dt
		if b_drag[i] > 0.0: b_vel[i] *= exp(-b_drag[i]*dt)
		b_life[i] -= dt
		var after := b_pos[i]-at
		if Geometry3D.get_closest_point_to_segment(Vector3.ZERO,before,after).length_squared() < ROUND_REACH*b_size[i]*b_size[i]:
			struck = after.normalized() if after.length() > 0.01 else Vector3.UP
			_remove_bullet(i)
			continue
		# Gone once just past the jet, before it can fill the screen on its way by the camera.
		var gone := after.length()
		if b_life[i] <= 0.0 or (gone < 40.0 and gone > before.length() and after.dot(pilot.basis.z) > 1.0):
			_remove_bullet(i)
			continue
		i += 1
	for n in range(gaps.size()-1,-1,-1):
		var travel: Vector3 = gaps[n][0]
		var mark: MeshInstance3D = gaps[n][1]
		mark.position += travel*dt
		# The ring goes once it is past the jet, or far from the fight.
		if (at-mark.position).dot((travel-jet_velocity).normalized()) < -4.0 or mark.position.distance_to(boss.position) > 450.0:
			mark.hide()
			gaps.remove_at(n)
	var many := bullets.multimesh
	many.visible_instance_count = b_pos.size()
	var eye := camera.global_position
	for n in b_pos.size():
		var near := clampf(eye.distance_to(b_pos[n])/28.0,0.35,1.0)
		many.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3.ONE*near*b_size[n]),b_pos[n]))
		many.set_instance_color(n,b_tint[n])
		var v := b_vel[n]
		many.set_instance_custom_data(n,Color(v.x,v.y,v.z,1.0 if b_drag[n] > 0.0 else 0.0))
	if fleet.missiles.advance(dt,pilot,world): struck = fleet.missiles.last_hit_from
	if struck != Vector3.ZERO: _strike(struck) # last: it may start the fight over

func _strike(from: Vector3) -> void:
	if state != State.FIGHT or fleet.grace > 0.0 or spared > 0.0: return
	if not duel: hits += 1 # in the duel every hit is counted as the fleet reports it
	if unhurt:
		spared = 1.5
		audio.one_shot("damage",-14)
		return
	fleet.player_hit_from_arena(pilot,from)
	if practice and fleet.hull == 0:
		restart_fight("격추 · 패배 · %d초 버팀" % floori(clock),boss.phase if drill != "" else 1)

func _remove_bullet(i: int) -> void:
	var last := b_pos.size()-1
	b_pos[i] = b_pos[last]
	b_vel[i] = b_vel[last]
	b_life[i] = b_life[last]
	b_tint[i] = b_tint[last]
	b_drag[i] = b_drag[last]
	b_size[i] = b_size[last]
	b_pos.resize(last)
	b_vel.resize(last)
	b_life.resize(last)
	b_tint.resize(last)
	b_drag.resize(last)
	b_size.resize(last)

# --- Text on screen -----------------------------------------------------------------------------
func _say(text: String, seconds: float) -> void:
	banner = text
	banner_time = seconds

func _tick_banner(dt: float) -> void:
	banner_time = maxf(0.0,banner_time-dt)
	if overlay: overlay.queue_redraw()

class Overlay extends Control:
	var arena
	const KOREAN := preload("res://art/fonts/Pretendard-Bold.otf")

	func _centered(text: String, y: float, pixels: int, tint: Color) -> void:
		var width := KOREAN.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
		var at := Vector2((get_viewport_rect().size.x-width)*0.5,y)
		draw_string_outline(KOREAN,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,maxi(2,int(pixels/5.0)),Color(0.1,0.04,0.1,0.75*tint.a))
		draw_string(KOREAN,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,tint)

	func _draw() -> void:
		var size_now := get_viewport_rect().size
		var k := size_now.y/1080.0
		if arena.banner_time > 0.0: _centered(arena.banner,size_now.y*0.2,int(30*k),Color(1.0,0.93,0.82,clampf(arena.banner_time/0.4,0.0,1.0)))
		if arena.state == arena.State.WAIT and not arena._held_off(): _waiting_mark(size_now,k)
		var limit: float = arena.finale.LOST_TIME if arena.finale else arena.LOST_SECONDS
		if arena.state == arena.State.FIGHT and arena.lost_left < limit:
			# How long until the boss is lost, and how far off it is.
			var share: float = arena.lost_left/limit
			_centered("멀어짐 · %d m · %d초 뒤 놓침" % [roundi(arena.boss_range()),ceili(arena.lost_left)],size_now.y*0.26,int(28*k),Color("#ff8a6a"))
			var bar := Rect2(size_now.x*0.5-180*k,size_now.y*0.275,360*k,10*k)
			draw_rect(bar.grow(3*k),Color(0.1,0.04,0.1,0.7))
			draw_rect(Rect2(bar.position,Vector2(bar.size.x*share,bar.size.y)),Color("#ff6a4a"))
		if arena.practice and arena.active(): _practice_panel(size_now,k)

	# Where it waits, and how far up that is: over the boss when in view, else at the view's edge.
	func _waiting_mark(size_now: Vector2, k: float) -> void:
		var view := size_now/Vector2(arena.camera.get_viewport().size)
		var at := Vector2(size_now.x*0.5,0.0)
		if not arena.camera.is_position_behind(arena.boss.position): at = arena.camera.unproject_position(arena.boss.position)*view
		at = at.clamp(Vector2(size_now.x*0.3,size_now.y*0.27),Vector2(size_now.x*0.7,size_now.y*0.6))
		var tint := Color("#ffca70")
		var tip := at+Vector2(0,-24*k)
		var arrow := PackedVector2Array([tip+Vector2(0,-13*k),tip+Vector2(11*k,5*k),tip+Vector2(-11*k,5*k)])
		draw_colored_polygon(arrow,tint)
		var climb := maxi(0,roundi((arena.fight_from-arena.pilot.position.y)/10.0)*10)
		var text := "구름 위 보스 · %d m 상승" % climb if climb > 0 else "보스 접근 중"
		var pixels := int(22*k)
		var width := KOREAN.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
		var from := at+Vector2(-width*0.5,12*k)
		draw_rect(Rect2(from.x-12*k,at.y-12*k,width+24*k,34*k),Color(0.06,0.13,0.19,0.72))
		draw_string(KOREAN,from,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,tint)

	# Practice's keys and their settings, at the right edge; the ones in use are green.
	func _practice_panel(size_now: Vector2, k: float) -> void:
		var rows := []
		var names := {"guns":"5  기관포 연사","swarm":"6  포위 미사일","laser":"7  회전 레이저","tail":"8  꼬리 물기","":"0  전체 전투"}
		for kind in names: rows.append([names[kind],arena.drill == kind])
		var old: bool = arena.drill in arena.OLD_DRILLS
		rows.append(["9  예전 패턴" if not old else "9  "+{"wall":"탄막 벽","fan":"부채탄","spiral":"나선탄"}[arena.drill],old])
		rows.append(["T  단계 %d" % arena.boss.phase,false])
		rows.append(["[ ]  난이도 %d" % (arena.level+1),false])
		rows.append(["- =  탄 속도 %d%%" % roundi(arena.tempo*100.0),false])
		rows.append(["G  무적 %s" % ("켜짐" if arena.unhurt else "꺼짐"),arena.unhurt])
		rows.append(["R  다시   Enter  작전 선택",false])
		rows.append(["피격 %d회  ·  %d초" % [arena.hits,floori(arena.clock)],false])
		var line := 29.0*k
		var box := Rect2(size_now.x-290*k,size_now.y*0.3,250*k,line*rows.size()+20*k)
		draw_rect(box,Color(0.06,0.13,0.19,0.72))
		for i in rows.size():
			draw_string(KOREAN,box.position+Vector2(16*k,line*(i+1)),rows[i][0],HORIZONTAL_ALIGNMENT_LEFT,-1,int(20*k),Color("#7dffb0") if rows[i][1] else Color(1.0,0.93,0.82))
