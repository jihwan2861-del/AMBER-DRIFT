extends Node

const DIRECTORY := "res://audio/amber/"
const CUES := ["lock","damage","missile_launch","warning_beep","boss","clear","over","launch","radio_boss","radio_clear","radio_failed"]
const WIND_DB := -23.0
const ENGINE_DB := -22.0
const BOOST_DB := -24.0
var sounds := {}
var cruise_wind := AudioStreamPlayer.new()
var engine := AudioStreamPlayer.new()
var booster := AudioStreamPlayer.new()
var was_looping := false
var wind_blend := 0.0
var wind_fade := 0.0
var wind_duck := 0.0
var finished := false
var last_lock: Node3D
var lock_delay := 0.0
@onready var pilot = get_node("../Aircraft")
@onready var enemies = get_node("../Drones")
@onready var shots = get_node("../Shots")
var rear_threat := false
var rear_contact_announced := false
var warning_time := 0.0
var radio := AudioStreamPlayer.new()
const WAVE_RADIO_COOLDOWN := 20.0
const WAVE_RADIO := {
	"front": preload("res://audio/amber/radio_front_contact.wav"),
	"left": preload("res://audio/amber/radio_left_contact.wav"),
	"right": preload("res://audio/amber/radio_right_contact.wav"),
}
var wave_radio_cooldown := 0.0
var beep_delay := 0.0

func _ready() -> void:
	for cue in CUES:
		sounds[cue] = load(DIRECTORY+cue+".wav")
	sounds["patrol_cannon"] = preload("res://audio/flight/fire-04.wav")
	sounds["backswing"] = preload("res://audio/flight/provided-backswing.ogg")
	_start_loop(cruise_wind,preload("res://audio/flight/provided-wind.ogg"))
	_start_loop(engine,preload("res://audio/flight/provided-engine.ogg"))
	_start_loop(booster,preload("res://audio/flight/provided-boost.ogg"))
	enemies.player_hit.connect(_duck_wind)
	add_child(radio)
	radio.volume_db = -13
	shots.secondary.launched.connect(one_shot.bind("launch",-12))
	enemies.patrol_lock_started.connect(_on_patrol_lock)
	if enemies.has_signal(&"dodge_called"):
		enemies.dodge_called.connect(func(): one_shot("warning_beep",-12,1.2))
	enemies.wave_incoming.connect(_on_wave_incoming)
	enemies.flagship_arrived.connect(_on_flagship_arrived)
	enemies.flagship_left.connect(_on_flagship_left,CONNECT_DEFERRED)
	enemies.rounds.fired.connect(_enemy_cannon)
	enemies.missiles.launched.connect(_missile_launch)
	enemies.missile_warning.connect(func(_carrier): one_shot("lock",-13))
	enemies.flagship_phase.connect(func(_phase): one_shot("boss",-13))

func _on_patrol_lock() -> void:
	one_shot("lock",-12)
	if rear_contact_announced or not is_instance_valid(enemies.attacker): return
	var bearing: Vector3 = pilot.global_position.direction_to(enemies.attacker.global_position)
	if bearing.dot(pilot.global_basis.z.normalized()) < 0.5: return
	rear_contact_announced = true
	radio.stream = preload("res://audio/amber/radio_rear_contact.wav")
	radio.play()

func _on_flagship_arrived() -> void:
	one_shot("boss",-12)
	_say("radio_boss")
	wave_radio_cooldown = WAVE_RADIO_COOLDOWN

func _on_flagship_left(sunk: bool) -> void:
	# A campaign finale plays its clear cue through the result state.
	if not sunk or enemies.cleared: return
	one_shot("clear",-16)
	_say("radio_clear")
	wave_radio_cooldown = WAVE_RADIO_COOLDOWN

# Front and flank waves get a radio call; rear waves are left to the first-lock call above.
func _on_wave_incoming(zone: String, side: int) -> void:
	if zone == "rear" or radio.playing or wave_radio_cooldown > 0.0: return
	var key := "front" if zone == "front" else ("right" if side > 0 else "left")
	radio.stream = WAVE_RADIO[key]
	radio.play()
	wave_radio_cooldown = WAVE_RADIO_COOLDOWN

func _enemy_cannon(at: Vector3) -> void:
	var report := AudioStreamPlayer3D.new()
	report.stream = sounds["patrol_cannon"]
	report.volume_db = -14
	report.max_db = -9
	report.unit_size = 55.0
	report.max_distance = 380.0
	report.pitch_scale = randf_range(0.83,0.94)
	add_child(report)
	report.global_position = at
	report.finished.connect(report.queue_free)
	report.play()

func _missile_launch(at: Vector3) -> void:
	var report := AudioStreamPlayer3D.new()
	report.stream = sounds["missile_launch"]
	report.volume_db = -7
	report.unit_size = 60.0
	report.max_distance = 450.0
	report.pitch_scale = randf_range(0.92,1.06)
	add_child(report)
	report.global_position = at
	report.finished.connect(report.queue_free)
	report.play()

# Faster beeps the closer the threat: high for a homing missile, lower for a kamikaze.
func _threat_beeps(dt: float) -> void:
	beep_delay = maxf(0.0,beep_delay-dt)
	if beep_delay > 0.0: return
	var missile_gap := INF
	for missile in enemies.missiles.missiles:
		if missile.tracking: missile_gap = minf(missile_gap,pilot.position.distance_to(missile.position))
	var kamikaze_gap := INF
	for drone in enemies.drones:
		if drone.visible and drone.kind == enemies.Kind.KAMIKAZE:
			kamikaze_gap = minf(kamikaze_gap,pilot.position.distance_to(drone.position))
	if missile_gap < 420.0:
		_beep(1.0,-16)
		beep_delay = lerpf(0.09,0.34,missile_gap/320.0)
	elif kamikaze_gap < 220.0:
		_beep(0.68,-18)
		beep_delay = lerpf(0.1,0.5,kamikaze_gap/170.0)

func _beep(pitch: float, gain: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = sounds["warning_beep"]
	player.volume_db = gain
	player.pitch_scale = pitch
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _say(cue: String) -> void:
	radio.stream = sounds[cue]
	radio.play()

func _start_loop(player: AudioStreamPlayer, source: AudioStreamOggVorbis) -> void:
	var stream := source.duplicate() as AudioStreamOggVorbis
	stream.loop = true
	player.stream = stream
	player.volume_db = -80.0
	add_child(player)
	player.play()

func _duck_wind(_at: Vector3, _from: Vector3) -> void:
	wind_duck = 0.42

# Follow airspeed so the booster fades out as the aircraft decelerates.
func _mix_wind(dt: float) -> void:
	var ratio: float = pilot.speed / maxf(pilot.cruise_speed,1.0)
	var target := smoothstep(1.0,maxf(1.1,pilot.boost_ratio),ratio)
	wind_blend = lerpf(wind_blend,target,1.0-exp(-dt*8.0))
	wind_fade = move_toward(wind_fade,1.0,dt/0.35)
	wind_duck = maxf(0.0,wind_duck-dt)
	var level := wind_fade * (1.0-0.65*smoothstep(0.0,0.32,wind_duck))
	cruise_wind.volume_db = WIND_DB + linear_to_db(maxf(0.0001,level*minf(1.0,ratio)))
	engine.volume_db = ENGINE_DB + linear_to_db(maxf(0.0001,level*(1.0-0.4*wind_blend)))
	engine.pitch_scale = clampf(0.80+0.20*ratio,0.85,1.18)
	booster.volume_db = BOOST_DB + linear_to_db(maxf(0.0001,level*wind_blend))

func one_shot(cue: String, gain: float, pitch := 1.0) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = sounds[cue]
	player.volume_db = gain
	player.pitch_scale = pitch
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _physics_process(dt: float) -> void:
	if finished: return
	if enemies.cleared or enemies.failed or enemies.hull == 0:
		finished = true
		cruise_wind.stop()
		engine.stop()
		booster.stop()
		one_shot("clear" if enemies.cleared else "over",-14)
		_say("radio_clear" if enemies.cleared else "radio_failed")
		return
	_mix_wind(dt)
	var looping: bool = pilot.loop_sign != 0.0
	if looping and not was_looping:
		one_shot("backswing",-18)
	was_looping = looping
	lock_delay = maxf(0,lock_delay-dt)
	wave_radio_cooldown = maxf(0.0,wave_radio_cooldown-dt)
	if shots.locked and shots.locked != last_lock and lock_delay <= 0:
		one_shot("lock",-22)
		lock_delay = 0.65
	last_lock = shots.locked
	_threat_beeps(dt)
	rear_threat = false
	for round in enemies.rounds.rounds:
		var bearing: Vector3 = round.position-pilot.position
		if bearing.length_squared() < 48.0*48.0 and bearing.dot(pilot.basis.z) > 0.0 and bearing.dot(round.basis.z) > 0.0:
			rear_threat = true
			break
	warning_time = maxf(0.0,warning_time-dt)
	if rear_threat and warning_time <= 0:
		one_shot("damage",-17)
		warning_time = 0.7
