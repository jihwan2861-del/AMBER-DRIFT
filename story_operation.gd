extends RefCounted

const TRACKS := [
	preload("res://audio/operations/op01.mp3"),
	preload("res://audio/operations/op02.mp3"),
	preload("res://audio/operations/op03.mp3"),
	preload("res://audio/operations/op04.mp3"),
	preload("res://audio/operations/op05.mp3"),
]
const Defense := preload("res://defense_operation.gd")
const City := preload("res://city_operation.gd")
const Elevator := preload("res://elevator_operation.gd")
const Finale := preload("res://finale_operation.gd")
const Relay := preload("res://relay_operation.gd")
var game
var fleet
var world
var defense: Defense
var city: City
var elevator: Elevator
var finale: Finale
var index := 0
var spec: Array
var relay: Relay
var flyover := false

func start(flight) -> void:
	game = flight
	index = Campaign.mission
	spec = Campaign.MISSIONS[index]
	fleet = game.get_node("View/Drones")
	world = game.get_node("View/World")
	fleet.flagship_timer = INF
	if world.has_method("set_twilight"):
		world.set_twilight([0.42,0.02,0.77,0.30,0.18][index])
	var music := AudioStreamPlayer.new()
	music.name = "OperationMusic"
	var track: AudioStreamMP3 = TRACKS[index].duplicate()
	track.loop = true
	music.stream = track
	music.volume_db = -36.0
	game.add_child(music)
	music.play()
	game.create_tween().tween_property(music,"volume_db",-13.0,1.2)
	match index:
		0:
			relay = Relay.new()
			relay.start(game)
		1:
			defense = Defense.new()
			defense.start(game)
		2:
			city = City.new()
			city.start(game)
		3:
			elevator = Elevator.new()
			elevator.start(game)
		4:
			finale = Finale.new()
			finale.start(game)

func objective() -> String:
	match index:
		0: return relay.objective()
		1: return defense.objective()
		2: return city.objective()
		3: return elevator.objective()
	return spec[2]

func advance(delta: float) -> void:
	if game.settled: return
	match index:
		0: relay.advance(delta)
		1: defense.advance(delta)
		2: city.advance(delta)
		3: elevator.advance(delta)
		4: finale.advance()

# Commit the result immediately. Enter and R can skip the camera move.
func victory_pan(focus: Vector3, pan: Callable, delay := 0.65, duration := 2.8) -> void:
	flyover = true
	var outro: Tween = game.create_tween()
	outro.tween_interval(delay)
	outro.tween_callback(_show_landmark.bind(focus))
	outro.tween_method(pan,0.0,1.0,duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	outro.tween_callback(_end_flyover)

func _show_landmark(focus: Vector3) -> void:
	for path in ["View/Aircraft","View/Trails","View/Shots"]:
		game.get_node(path).hide()
	world.refresh(focus)
	if city: city.district.liberate()

func _end_flyover() -> void:
	flyover = false
	game.hud.redraw()

func finish(success: bool,reason := "") -> void:
	if game.settled: return
	game.settled = true
	fleet.cleared = success
	fleet.failed = not success
	if game.arena: game.arena.overlay.hide()
	game._capture_mouse(false)
	var reward := Campaign.complete_mission() if success else 0
	game.report = {"won":success,"reason":spec[4] if success else reason,"earned":reward}
	game.hud.redraw()
