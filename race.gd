extends Node3D
# Free-flight race courses: start gates sit in the world; flying through one starts a
# timed run through that course's rings in order. Ring heights follow the terrain and are
# raised wherever the straight line to the next ring would dip into a hill.

signal race_started(course: int)
signal ring_passed(index: int, total: int)
signal ring_missed
signal race_finished(course: int, seconds: float, result: Dictionary)
signal race_aborted(reason: String)

const Ring := preload("res://training_ring.gd")
const GATE_TINT := Color("#5fe3ff")
const RING_TINT := Color("#ffca70")
const NEXT_TINT := Color("#8a6a3a")
const FINISH_TINT := Color("#8dff9a")
const SEGMENT_CLEARANCE := 9.0   # minimum height of the straight path between rings over terrain
const ABORT_DISTANCE := 1400.0   # wandering this far from the next ring ends the run
const MISS_DEPTH := 55.0         # flying this far past a ring's plane without threading it

# id, name, clearance above terrain (m), ring radius, optional higher clearance for the legs, points (x, z[, minimum altitude])
const COURSES := [
	{"id":"strait","name":"해안 저공","clear":10.0,"radius":18.0,"points":[
		Vector3(-30,0,-120),Vector3(120,0,-380),Vector3(60,0,-640),Vector3(-160,0,-860),Vector3(-380,0,-1000),
		Vector3(-640,0,-1080),Vector3(-860,0,-930),Vector3(-940,0,-680),Vector3(-860,0,-430),Vector3(-680,0,-240),Vector3(-460,0,-90)]},
	{"id":"ridge","name":"능선 돌파","clear":8.0,"radius":20.0,"points":[
		Vector3(880,0,-700),Vector3(1080,0,-980),Vector3(1300,0,-1280),Vector3(1500,0,-1540),Vector3(1700,0,-1800),
		Vector3(1520,0,-2060),Vector3(1220,0,-2160),Vector3(960,0,-1960),Vector3(800,0,-1660),Vector3(700,0,-1360),Vector3(780,0,-1040)]},
	{"id":"slalom","name":"고공 슬라롬","clear":20.0,"legs":34.0,"radius":17.0,"points":[
		Vector3(-1500,140,-900),Vector3(-1650,190,-1150),Vector3(-1500,120,-1400),Vector3(-1650,200,-1650),Vector3(-1500,110,-1900),
		Vector3(-1680,180,-2150),Vector3(-1960,130,-2280),Vector3(-2200,210,-2050),Vector3(-2060,120,-1800),Vector3(-2200,190,-1550),Vector3(-2060,130,-1300)]},
]

var world: Node3D
var routes: Array = []        # per course: Array of [center: Vector3, normal: Vector3]
var gates: Array[Ring] = []
var pillars: Array[MeshInstance3D] = []
var current: Ring
var preview: Ring
var course := -1              # course being raced, -1 when roaming
var last_course := -1
var next_index := 0
var elapsed := 0.0
var missed := false

func setup(terrain: Node3D) -> void:
	world = terrain
	for c in COURSES.size():
		routes.append(_build_route(COURSES[c]))
		var gate := _ring(GATE_TINT)
		var first: Array = routes[c][0]
		gate.place(first[0],first[1],COURSES[c]["radius"]*1.35)
		gates.append(gate)
		pillars.append(_pillar(first[0]+Vector3.UP*COURSES[c]["radius"]*1.35))
	current = _ring(RING_TINT)
	preview = _ring(NEXT_TINT)
	current.hide()
	preview.hide()

func _ring(tint: Color) -> Ring:
	var ring := Ring.new()
	ring.tint = tint
	add_child(ring)
	return ring

# A tall thin beacon above each start gate so gates can be spotted from a distance.
func _pillar(base: Vector3) -> MeshInstance3D:
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.6,160,1.6)
	beam.mesh = box
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = GATE_TINT
	beam.material_override = paint
	beam.layers = 2
	beam.position = base+Vector3.UP*80.0
	add_child(beam)
	return beam

func _build_route(data: Dictionary) -> Array:
	var radius: float = data["radius"]
	var centers: Array[Vector3] = []
	for p: Vector3 in data["points"]:
		var ground := 0.0
		for offset in [Vector2.ZERO,Vector2(radius,0),Vector2(-radius,0),Vector2(0,radius),Vector2(0,-radius)]:
			ground = maxf(ground,world.height_at(p.x+offset.x,p.z+offset.y))
		centers.append(Vector3(p.x,maxf(ground+radius+data["clear"],p.y),p.z))
	# Lift rings until every straight leg clears the terrain.
	for pass_index in 3:
		for i in centers.size()-1:
			var a := centers[i]
			var b := centers[i+1]
			var lift := 0.0
			for k in range(1,16):
				var at := a.lerp(b,k/16.0)
				lift = maxf(lift,maxf(0.0,world.height_at(at.x,at.z))+float(data.get("legs",SEGMENT_CLEARANCE))-at.y)
			if lift > 0.0:
				centers[i].y += lift
				centers[i+1].y += lift
	# Each ring faces halfway between the way in and the way out, so it can be threaded from the previous ring even on sharp turns.
	var route := []
	for i in centers.size():
		var outward := (centers[i+1]-centers[i]).normalized() if i < centers.size()-1 else Vector3.ZERO
		var inward := (centers[i]-centers[i-1]).normalized() if i > 0 else Vector3.ZERO
		var facing := (outward+inward).normalized() if outward != Vector3.ZERO and inward != Vector3.ZERO else (outward+inward)
		route.append([centers[i],facing])
	return route

func racing() -> bool:
	return course >= 0

func ring_count(c: int) -> int:
	return routes[c].size()-1  # the start gate is not counted

func next_ring() -> Vector3:
	return routes[course][next_index][0]

func gate_position(c: int) -> Vector3:
	return routes[c][0][0]

func tick(from: Vector3, to: Vector3, dt: float) -> void:
	if course < 0:
		for c in gates.size():
			if gates[c].crossed(from,to):
				_start(c)
				return
		return
	elapsed += dt
	if current.crossed(from,to):
		next_index += 1
		missed = false
		if next_index >= routes[course].size():
			_finish()
			return
		ring_passed.emit(next_index-1,ring_count(course))
		_show_rings()
		return
	var ring := next_ring()
	if not missed and current.normal.dot(to-ring) > MISS_DEPTH:
		missed = true
		ring_missed.emit()
	if to.distance_to(ring) > ABORT_DISTANCE:
		abort("코스 이탈")

func _start(c: int) -> void:
	course = c
	last_course = c
	next_index = 1
	elapsed = 0.0
	missed = false
	for gate in gates: gate.hide()
	for beam in pillars: beam.hide()
	_show_rings()
	race_started.emit(c)

func _show_rings() -> void:
	var route: Array = routes[course]
	var last := next_index == route.size()-1
	current.paint.albedo_color = FINISH_TINT if last else RING_TINT
	current.place(route[next_index][0],route[next_index][1],COURSES[course]["radius"])
	if last:
		preview.hide()
	else:
		preview.place(route[next_index+1][0],route[next_index+1][1],COURSES[course]["radius"])

func _finish() -> void:
	var c := course
	var seconds := elapsed
	_reset()
	race_finished.emit(c,seconds,Campaign.finish_race(COURSES[c]["id"],seconds))

func abort(reason: String) -> void:
	if course < 0: return
	_reset()
	race_aborted.emit(reason)

func _reset() -> void:
	course = -1
	current.hide()
	preview.hide()
	for c in gates.size():
		var first: Array = routes[c][0]
		gates[c].place(first[0],first[1],COURSES[c]["radius"]*1.35)
		pillars[c].show()

static func time_text(seconds: float) -> String:
	var hundredths := roundi(seconds*100.0)
	return "%d:%02d.%02d" % [hundredths/6000,(hundredths/100)%60,hundredths%100]
