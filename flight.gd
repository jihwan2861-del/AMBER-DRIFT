extends Control

# Resolution cap, background block size, dither, colour steps, MSAA.
const PIXEL_LOOKS := [
	[270,2,0.42,32.0,Viewport.MSAA_DISABLED],
	[540,1,0.0,255.0,Viewport.MSAA_DISABLED],
	[900,1,0.0,255.0,Viewport.MSAA_2X],
	[1080,1,0.0,255.0,Viewport.MSAA_4X],
]
@export_range(0.25, 3.0, 0.05) var mouse_sensitivity := 1.7
@export var free_flight := false
@export var story_mode := false
var operation
@export var training := false
@export var intro_free_flight := false
## Opt in per mission. Solo sorties keep the number keys for camera views.
@export var squadron_enabled := false
@export var boss_practice := false # straight to the boss, over and over; pays and records nothing
var clouds
var skyline # endless flight: the city, the orbital elevator and the power station
var arena # the boss above the clouds
const Squadron := preload("res://squadron.gd")
var squadron: Squadron
var flight_motion := Vector3.ZERO # the jet's direction of travel, for the screen's speed smear
var heat_level := 0.0 # eased engine shimmer: HEAT_IDLE at cruise, 1 on a dash
const HEAT_IDLE := 0.45
var pause_menu
var tuner
var steering_decay := 4.5
var smear_amount := 1.0
var steering := Vector2.ZERO
var settled := false
var crash_reason := ""
var crash_time := 0.0
var sortie_earnings := 0
var report := {}           # filled when the flight is settled; drives the results panel
var survival_seconds := 0.0
const Guide := preload("res://flight_tutorial.gd")
var tutorial: Guide
@onready var hud = $FlightHUD/HUDRoot
@onready var tutorial_hud = $FlightHUD/HUDRoot/TutorialPanel

func _begin_tutorial() -> void:
	const ALTITUDE := 2000.0
	$View/Camera.far = 8500.0
	$Silhouette/Camera.far = 8500.0
	$View/Aircraft.position.y = ALTITUDE
	$View/Aircraft.ceiling = ALTITUDE+900.0
	clouds = preload("res://cloud_sea.gd").new()
	$View.add_child(clouds)
	clouds.setup($View/World)
	clouds.configure_layer(ALTITUDE-75.0)
	$View/World.daylight.set_shader_parameter("cloud_base",ALTITUDE+1875.0)
	$View/World.airframe_paint.set_shader_parameter("cloud_base",ALTITUDE+1875.0)
	tutorial = Guide.new()
	$View/Shots.secondary.launched.connect(_training_launch)
	tutorial.quest_completed.connect($View/Audio.one_shot.bind("lock",-15))
	tutorial_hud.tutorial = tutorial
	tutorial_hud.show()

func _training_launch() -> void:
	if tutorial.step == Guide.Step.MISSILE: tutorial.complete_action()

func _leave_training(completed: bool) -> void:
	if settled: return
	settled = true
	tutorial_hud.hide()
	Campaign.tutorial_seen = true
	Campaign.last_result = "기본 비행 훈련 완료" if completed else ""
	Campaign._save()
	_capture_mouse(false)
	hud.redraw()
	SceneWipe.go(Campaign.HANGAR)

func _capture_mouse(capture: bool) -> void:
	steering = Vector2.ZERO
	if squadron: squadron.cancel_input()
	if not capture and tutorial: tutorial.tail_hold = 0.0
	$View/Shots.cannon_held = false
	$View/Shots.cannon_pending = false
	$View/Shots.secondary_pending = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE

func _open_pause() -> void:
	if tuner and tuner.editing(): return
	if settled or not crash_reason.is_empty():
		_capture_mouse(false)
		return
	_capture_mouse(false)
	pause_menu.open()

# Called by the pause menu's leave button.
func leave_from_pause() -> void:
	if training: _leave_training(false)
	elif story_mode:
		settled = true
		SceneWipe.go(Campaign.HANGAR)
	else: _return_from_free_flight()

func _input(event: InputEvent) -> void:
	if settled or not crash_reason.is_empty(): return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F6,KEY_F7]:
		if not SceneWipe.busy:
			get_viewport().set_input_as_handled()
			if event.physical_keycode == KEY_F6: tuner.open()
			else: tuner.compare()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_open_pause()
	elif operation and operation.finale and operation.finale.entering:
		return
	elif squadron and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and squadron.handle_input(event):
		if squadron.holding: steering = Vector2.ZERO
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_capture_mouse(true)
			return
		if training and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				if tutorial.step < Guide.Step.MISSILE or tutorial.feedback_left > 0.0: return
			elif tutorial.step != Guide.Step.COMBAT and not tutorial.can_fire(): return
		if event.button_index == MOUSE_BUTTON_LEFT:
			$View/Shots.cannon_held = event.pressed
			if event.pressed and $View/Shots.cooldown <= 0.0:
				$View/Shots.cannon_pending = true
			get_viewport().set_input_as_handled()
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			$View/Shots.secondary_pending = true
			get_viewport().set_input_as_handled()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if training and tutorial.step != Guide.Step.COMBAT and (tutorial.step != Guide.Step.TAIL or tutorial.loop_complete): return
			var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			var ticks := absf(event.factor) if event.factor != 0.0 else 1.0
			$View/Aircraft.turn_wheel(direction * ticks)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		steering = (steering + event.screen_relative * mouse_sensitivity / 140.0).limit_length()

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _ready() -> void:
	mouse_sensitivity = Campaign.sensitivity
	$View/Drones.free_flight = free_flight
	$View/Drones.introductory_patrol = intro_free_flight
	# The sortie starts easy. Missions and boss practice set their own pace.
	$View/Drones.gentle = training or (free_flight and not story_mode and not boss_practice)
	$View/Drones.break_orbits = $View/Drones.gentle
	var plane := 0 if training else Campaign.aircraft
	var spec: Array = Campaign.AIRCRAFT[plane]
	$View/Aircraft.cruise_speed = spec[3]
	$View/Aircraft.speed = spec[3]
	$View/Aircraft.visual.paint = $View/World.airframe_paint
	$View/Aircraft.visual.fit(plane,0 if training else Campaign.gun,0 if training else Campaign.rack)
	$View/Drones.max_hull = spec[4]
	$View/Drones.hull = spec[4]
	$View/Shots.wide_gun = not training and Campaign.gun == 1
	$View/Shots.secondary.configure(plane,0 if training else Campaign.rack)
	if training:
		_begin_tutorial()
	elif free_flight:
		$View/Drones.max_hull = spec[4]*5
		$View/Drones.hull = $View/Drones.max_hull
		$View/World.exploration = true
		if story_mode:
			var entry := preload("res://maps/coast/coast_layout.gd").STORY_ENTRY
			$View/Aircraft.position.x = entry.x
			$View/Aircraft.position.z = entry.y
		$View/Aircraft.position.y = maxf(105.0,$View/World.height_at($View/Aircraft.position.x,$View/Aircraft.position.z)+65.0)
		$View/Shots.gun_damage += Campaign.flight_upgrades.x
		$View/Shots.secondary.capacity += Campaign.flight_upgrades.y*2
		$View/Shots.secondary.replenish(Campaign.flight_upgrades.y*2)
		$View/Aircraft.boost_ratio = minf(3.0,$View/Aircraft.boost_ratio+Campaign.flight_upgrades.z*0.06)
		clouds = preload("res://cloud_sea.gd").new()
		$View.add_child(clouds)
		clouds.setup($View/World)
		if not story_mode and not boss_practice:
			skyline = preload("res://maps/coast/future_skyline.gd").new()
			skyline.setup($View/World)
		if not intro_free_flight and (not story_mode or Campaign.mission == 4):
			arena = preload("res://boss_arena.gd").new()
			arena.practice = boss_practice
			$View.add_child(arena)
			arena.setup(self)
		if story_mode:
			operation = preload("res://story_operation.gd").new()
			operation.start(self)
	if squadron_enabled and free_flight and not boss_practice:
		squadron = Squadron.new()
		$View.add_child(squadron)
		squadron.setup(self)
		var overlay := preload("res://squadron_hud.gd").new()
		hud.add_child(overlay)
		overlay.setup(hud,squadron)
	pause_menu = preload("res://pause_menu.gd").new()
	pause_menu.game = self
	add_child(pause_menu)
	tuner = preload("res://flight_tuner.gd").new()
	tuner.game = self
	add_child(tuner)
	get_window().focus_exited.connect(_open_pause)
	_capture_mouse(true)
	# A silhouette pass covers just the aircraft. The color pass
	# retains the actual terrain/cloud depth tests around those silhouettes.
	var mask: SubViewport = $Silhouette
	mask.world_3d = $View.find_world_3d()
	for part in $View/Aircraft.find_children("*", "GeometryInstance3D", true, false):
		part.layers = 2
	$Screen.material.set_shader_parameter("foreground_mask", mask.get_texture())
	apply_pixel_effect()
	Campaign.pixel_effect_changed.connect(apply_pixel_effect)
	get_window().size_changed.connect(apply_pixel_effect)
	# Exported builds can load these with zero size, so fill the window here.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	$Screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	$Screen.texture = $View.get_texture()
	$View/World.refresh($View/Aircraft.position)
	# SceneWipe reveals the paused viewport before the first physics tick.
	$View/Camera.follow($View/Aircraft,0.0)
	_sync_mask_camera()

# Render size and grading for the chosen pixel effect; the pause menu can change it mid-flight.
func apply_pixel_effect() -> void:
	var look: Array = PIXEL_LOOKS[Campaign.pixel_effect]
	var lines := _window_lines(look[0])
	$View.size = lines
	$View.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	$View.scaling_3d_scale = 2.0 if Campaign.pixel_effect == 0 else 1.0
	$View.msaa_3d = look[4]
	$Silhouette.msaa_3d = $View.msaa_3d
	$Silhouette.size = lines
	$Screen.material.set_shader_parameter("background_pixel_size",look[1])
	$Screen.material.set_shader_parameter("dither_strength",look[2])
	$Screen.material.set_shader_parameter("color_steps",look[3])

# The largest 16:9 view the window shows, so each rendered pixel lands on one screen pixel.
func _window_lines(cap: int) -> Vector2i:
	var window := get_window().size
	var tall := clampi(mini(window.y,window.x*9/16),270,cap)
	# Even both ways: cloud_sea.gdshader blends its pixels in pairs.
	return Vector2i(roundi(tall*8.0/9.0)*2,tall/2*2)

func _sync_mask_camera() -> void:
	var camera: Camera3D = $View/Camera
	var mask_camera: Camera3D = $Silhouette/Camera
	mask_camera.global_transform = camera.global_transform
	mask_camera.fov = camera.fov

func _process(delta: float) -> void:
	_sync_mask_camera()
	var camera: Camera3D = $View/Camera
	_grade_speed(camera)
	_grade_heat(camera, delta)

# The screen's speed cue: past cruise the edges smear the way the scenery streams by and
# the corners dim, while the middle stays sharp (pixel_grade.gdshader).
func _grade_speed(camera: Camera3D) -> void:
	var grade: ShaderMaterial = $Screen.material
	# A crash or a results screen shows the frozen view plainly.
	var rush: float = camera.get("rush") if crash_reason.is_empty() and not settled else 0.0
	grade.set_shader_parameter("speed_fx",rush * smear_amount)
	if rush <= 0.0 or flight_motion == Vector3.ZERO: return
	# Where scenery moves on screen, as flow.xy + (uv - 0.5) * flow.z, from the
	# direction of travel in camera space: outward from the heading in the chase
	# view, straight down the screen from above.
	var travel: Vector3 = camera.global_basis.inverse() * flight_motion
	var focal := 1.0 / tan(deg_to_rad(camera.fov) * 0.5)
	var view_size: Vector2 = $View.size
	var aspect := view_size.x / view_size.y
	grade.set_shader_parameter("flow",Vector3(-0.5 * focal * travel.x / aspect, 0.5 * focal * travel.y, -travel.z))

# Hot air shimmers behind the nozzles, more on a dash (pixel_grade.gdshader); the jet itself
# stays sharp. The wind wrapping the jet on a dash (air_sheath.gd) bends the air on its own,
# and calms with the rest while a crash or a results screen holds the view still.
func _grade_heat(camera: Camera3D, dt: float) -> void:
	var grade: ShaderMaterial = $Screen.material
	var pilot = $View/Aircraft
	var exits: Array = pilot.nozzle_exits
	var live: bool = crash_reason.is_empty() and not settled and pilot.visible and exits.size() >= 2
	var dash: float = maxf(camera.get("rush"), 1.0 if pilot.boosting else 0.0)
	heat_level = lerpf(heat_level, lerpf(HEAT_IDLE, 1.0, dash) if live else 0.0, 1.0 - exp(-dt / 0.25))
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var view_size: Vector2 = $View.size
	var focal := view_size.y * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
	var back: Vector3 = pilot.visual.global_basis.z
	var flare: float = pilot.flare
	var reach := lerpf(4.0, 8.0, dash) * (1.0 + 0.5 * flare)
	var near := Vector4.ZERO
	var far := Vector4.ZERO
	var width := Vector4.ZERO
	var heat := heat_level if live else 0.0
	for n in 2:
		if heat <= 0.0: break
		var exit: Vector3 = pilot.visual.global_transform * exits[n]
		var exit_depth := (exit - eye).dot(ahead)
		if exit_depth < 2.0:
			heat = 0.0 # the nozzles are at or behind the camera, as from the cockpit
			break
		var tip: Vector3 = exit + back * reach
		var tip_depth: float = (tip - eye).dot(ahead)
		var nearest := exit_depth * 0.6
		if tip_depth < nearest: # a plume running at the camera stops well short of it
			tip = exit.lerp(tip, (exit_depth - nearest) / (exit_depth - tip_depth))
			tip_depth = nearest
		var a := camera.unproject_position(exit)
		var b := camera.unproject_position(tip)
		near[n * 2] = a.x
		near[n * 2 + 1] = a.y
		far[n * 2] = b.x
		far[n * 2 + 1] = b.y
		width[n * 2] = pilot.nozzle_size * 1.6 * focal / exit_depth
		width[n * 2 + 1] = lerpf(0.8, 1.2, dash) * focal / tip_depth
	grade.set_shader_parameter("heat", heat)
	var rear_view := smoothstep(0.35,0.85,-back.dot(ahead))
	grade.set_shader_parameter("engine_glow",rear_view*heat*(1.0+0.35*flare))
	grade.set_shader_parameter("plume_near", near)
	grade.set_shader_parameter("plume_far", far)
	grade.set_shader_parameter("plume_width", width)
	pilot.sheath.enabled = live

func _physics_process(delta: float) -> void:
	var pilot = $View/Aircraft
	var enemies = $View/Drones
	if not crash_reason.is_empty():
		crash_time += delta
		if not settled and crash_time >= 0.95: _settle_crash()
		hud.redraw()
		return
	if (free_flight or training) and settled:
		hud.redraw()
		return
	if free_flight and enemies.hull == 0:
		_begin_crash("적 공격으로 격추",false)
		return
	if free_flight: survival_seconds += delta
	if operation and operation.finale and operation.finale.entering:
		operation.finale.climb(delta)
		hud.redraw()
		return
	var previous_position: Vector3 = pilot.position
	var was_climbing_loop: bool = training and pilot.loop_sign > 0.0
	if boss_practice and not arena.active(): arena.begin_practice()
	if pilot.fly(delta, steering, $View/World):
		if boss_practice:
			arena.restart_fight("추락 · 다시 시작")
			return
		var terrain_height: float = $View/World.height_at(pilot.position.x,pilot.position.z)
		_begin_crash("지형 충돌" if terrain_height > 0 else "수면 충돌",true)
		return
	var moved: Vector3 = pilot.position - previous_position
	if moved.length_squared() > 0.000001: flight_motion = moved.normalized()
	# Return to neutral when the mouse stops, regardless of frame rate.
	steering *= exp(-steering_decay * delta)
	if skyline and _hits_skyline(pilot,enemies,delta): return
	$View/World.refresh(pilot.position)
	$View/Trails.sample(pilot)
	$View/Camera.follow(pilot, delta)
	if training:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			tutorial.tick(delta)
			tutorial.practice_controls(steering,delta)
			if tutorial.step == Guide.Step.DODGE and tutorial.feedback_left <= 0.0:
				if enemies.practice_dodge(delta,pilot,$View/World):
					tutorial.complete_action()
				tutorial.dodge_stage = enemies.dodge_stage
				tutorial.dodge_aim = enemies.dodge_aim
				tutorial.dodge_note = enemies.dodge_note
			elif tutorial.step == Guide.Step.TAIL:
				enemies.advance(delta,pilot,$View/World)
				tutorial.track_tail(delta,was_climbing_loop and pilot.loop_sign == 0.0,enemies.has_tail_position(pilot))
				var shots = $View/Shots
				if tutorial.can_fire() or enemies.defeated > 0:
					shots.advance(delta,pilot,$View/Camera,$View/World)
				if enemies.defeated > 0:
					shots.cannon_held = false
					shots.cannon_pending = false
					tutorial.target_destroyed()
			elif tutorial.step >= Guide.Step.MISSILE:
				var shots = $View/Shots
				var combat := tutorial.step == Guide.Step.COMBAT
				if enemies.training_stage != tutorial.step:
					for shot in shots.shots: shot.hide()
					shots.locked = null
					shots.designated = null
					enemies.begin_targets(tutorial.step,combat,pilot)
				enemies.advance_targets(delta,pilot,$View/World,combat)
				shots.advance(delta,pilot,$View/Camera,$View/World)
				if shots.secondary.ammunition == 0:
					shots.secondary.replenish(shots.secondary.capacity)
				if combat: tutorial.record_kills(enemies.defeated-enemies.start_kills)
				if tutorial.finished:
					_leave_training(true)
					return
		hud.redraw()
		return
	if arena:
		if arena.active(): arena.step(delta)
		elif not story_mode: arena.watch(delta)
	enemies.advance(delta,pilot,$View/World)
	if squadron: squadron.advance(delta)
	if free_flight and enemies.hull == 0:
		_begin_crash("적 공격으로 격추",false)
		return
	if enemies.cleared or enemies.failed or enemies.hull == 0:
		$View/Shots.hide()
	else:
		$View/Shots.advance(delta, pilot, $View/Camera, $View/World)
	if story_mode: operation.advance(delta)
	hud.redraw()

# The city, the elevator and the power station are solid to everyone who flies into them.
func _hits_skyline(pilot: Node3D, enemies: Node3D, delta: float) -> bool:
	skyline.advance(delta)
	if skyline.collides(pilot.position):
		_begin_crash("구조물 충돌",true)
		return true
	for jet in enemies.drones:
		if jet.visible and skyline.collides(jet.position):
			enemies.impact.emit(jet.position,false,true,false)
			enemies._retire(jet)
	return false

func _begin_crash(reason: String, terrain_hit: bool) -> void:
	crash_reason = reason
	if tutorial:
		tutorial_hud.hide()
	var pilot = $View/Aircraft
	var enemies = $View/Drones
	enemies.hull = 0
	if terrain_hit:
		enemies.impact.emit(pilot.position,true,true,false)
	pilot.hide()
	$View/Shots.hide()
	$View/Trails.hide()
	_capture_mouse(false)
	hud.redraw()

func _settle_crash() -> void:
	if training: settled = true
	else: _settle_sortie()

# Pays out an endless sortie exactly once, whichever way it ends.
func _settle_sortie() -> void:
	if settled: return
	if story_mode:
		operation.finish(false,crash_reason if crash_reason else "작전 중단")
		return
	settled = true
	if boss_practice: return
	var enemies = $View/Drones
	var before := Campaign.end_flight(enemies.defeated,survival_seconds,enemies.bonus_credits)
	var bonuses: Dictionary = enemies.bonus_log.duplicate(true)
	sortie_earnings = before["earned"]
	report = {"before":before["credits"],"after":Campaign.credits,"earned":sortie_earnings,
		"kills":enemies.defeated,"by_kind":enemies.kills_by_kind.duplicate(),"bonus":bonuses,
		"seconds":survival_seconds,"prev_seconds":before["best_seconds"],"prev_kills":before["best_kills"],
		"crashed":not crash_reason.is_empty(),"reason":crash_reason,"shown_at":Time.get_ticks_msec()}

func _return_from_free_flight() -> void:
	if settled: return
	_settle_sortie()
	_capture_mouse(false)
	if boss_practice:
		SceneWipe.go(Campaign.HANGAR)
		return
	hud.redraw()

# Closing the window mid-flight still banks what was earned.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or settled: return
	if free_flight: _settle_sortie()

func restart_from_pause() -> void:
	if free_flight: _settle_sortie()
	else: settled = true
	SceneWipe.retry()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if not crash_reason.is_empty():
			if settled and event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER]:
				SceneWipe.go(Campaign.HANGAR)
			elif settled and (training or not report.is_empty()) and event.physical_keycode == KEY_R:
				SceneWipe.retry()
			return
		if boss_practice and not settled and arena.practice_key(event.physical_keycode): return
		match event.physical_keycode:
			KEY_F1:
				if training: _leave_training(false)
			KEY_B:
				if arena and not story_mode and OS.is_debug_build(): arena.start_now()
			KEY_BACKSLASH:
				if free_flight and not story_mode and OS.is_debug_build():
					_return_from_free_flight()
			KEY_ENTER, KEY_KP_ENTER:
				if settled: SceneWipe.go(Campaign.HANGAR)
				elif free_flight and not story_mode:
					_return_from_free_flight()
			KEY_TAB:
				$View/Shots.cycle_target($View/Aircraft)
			KEY_F2, KEY_F3, KEY_F4: $View/Camera.select_view(event.physical_keycode-KEY_F2)
			KEY_1, KEY_2, KEY_3:
				if not squadron: $View/Camera.select_view(event.physical_keycode-KEY_1)
			KEY_R:
				if settled: SceneWipe.retry()
			KEY_H: hud.show_instruments = not hud.show_instruments
