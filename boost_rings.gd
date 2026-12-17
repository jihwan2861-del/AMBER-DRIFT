extends Node3D
## Boost rings: chains of glowing rings laid over a map's coasts, valleys and slopes.
## Flying through a lit ring from either side gives a short surge above boost speed.
## Threading a whole chain in one run from either end earns a completion bonus.

signal ring_passed(chain: int, count: int, total: int)
signal chain_completed(chain: int, rewarded: bool)

const RADIUS := 16.0
const SURGE_SECONDS := 3.0
const STREAK_SECONDS := 8.0    # longest gap between two rings of one run
const REST_SECONDS := 20.0     # a used ring lights up again after this
const REWARD_REST := 90.0      # a chain pays its completion bonus at most this often
const MAX_GRADE := 0.28        # no leg between rings climbs steeper than about 16 degrees
const LEG_CLEARANCE := 8.0     # the straight line between rings stays this high over the ground
const SHADER := preload("res://boost_ring.gdshader")
const WAVE_TINT := Color(1.0,0.55,0.9)
const WAVE_SECONDS := 0.45
const VIEW_RANGE := 3500.0

var chains: Array = []  # per chain: {"name", "rings"}
var rings: Array = []   # every ring: {"chain", "index", "center", "normal", "paint", "rest", "lit", "flash"}
var active := true:     # off while a race runs: rings hide and give nothing
	set(value):
		active = value
		visible = value
		if not value: run_chain = -1
var clock := 0.0
var run_chain := -1     # chain of the run in progress, -1 when none
var run_first := -1     # index of the run's first ring
var run_last := -1      # index of the run's latest ring
var run_step := 0       # +1 or -1 once the run has a direction
var run_count := 0
var run_gap := 0.0      # seconds since the run's latest ring
var reward_at := {}     # chain -> clock time its bonus can be earned again
var waves: Array[MeshInstance3D] = []
var wave_age: Array[float] = []
var world: Node3D
var last_light := Vector4.ZERO

func setup(terrain: Node3D, data: Array) -> void:
	world = terrain
	var band := TorusMesh.new()
	band.inner_radius = 0.86
	band.outer_radius = 1.0
	band.rings = 48
	band.ring_segments = 8
	for c in data.size():
		var centers := _centers(data[c])
		var chain := {"name":data[c]["name"],"rings":[]}
		for i in centers.size():
			var outward := (centers[i+1]-centers[i]).normalized() if i < centers.size()-1 else Vector3.ZERO
			var inward := (centers[i]-centers[i-1]).normalized() if i > 0 else Vector3.ZERO
			var normal := (outward+inward).normalized()
			if normal.length_squared() < 0.25: normal = Vector3.FORWARD
			var paint := ShaderMaterial.new()
			paint.shader = SHADER
			paint.set_shader_parameter("phase",i*0.13)
			var node := MeshInstance3D.new()
			node.mesh = band
			node.material_override = paint
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.layers = 2
			node.visibility_range_end = VIEW_RANGE
			node.position = centers[i]
			# The torus lies flat around y; stand it up to face along the chain.
			node.basis = Basis.looking_at(normal,Vector3.UP).scaled(Vector3.ONE*RADIUS)*Basis(Vector3.RIGHT,PI*0.5)
			add_child(node)
			var ring := {"chain":c,"index":i,"center":centers[i],"normal":normal,"paint":paint,"rest":0.0,"lit":1.0,"flash":0.0}
			chain["rings"].append(ring)
			rings.append(ring)
		chains.append(chain)
	for n in 3:
		var wave := MeshInstance3D.new()
		wave.mesh = band
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.albedo_color = WAVE_TINT
		wave.material_override = paint
		wave.hide()
		add_child(wave)
		waves.append(wave)
		wave_age.append(WAVE_SECONDS)

## Checks the flight path since the last frame against every lit ring.
func tick(from: Vector3, to: Vector3, dt: float, pilot: Node3D) -> void:
	if not active: return
	clock += dt
	if run_chain >= 0:
		run_gap += dt
		if run_gap > STREAK_SECONDS: run_chain = -1
	for ring in rings:
		if ring["rest"] > 0.0:
			ring["rest"] = maxf(0.0,ring["rest"]-dt)
			continue
		var center: Vector3 = ring["center"]
		if from.distance_squared_to(center) > 40000.0: continue
		var normal: Vector3 = ring["normal"]
		var before := normal.dot(from-center)
		var after := normal.dot(to-center)
		if (before > 0.0) == (after > 0.0) or before == after: continue
		if from.lerp(to,before/(before-after)).distance_squared_to(center) <= RADIUS*RADIUS:
			_pass(ring,pilot)

func _pass(ring: Dictionary, pilot: Node3D) -> void:
	ring["rest"] = REST_SECONDS
	ring["lit"] = 0.0
	ring["flash"] = 1.0
	_wave(ring)
	pilot.ring_surge(SURGE_SECONDS)
	var c: int = ring["chain"]
	var i: int = ring["index"]
	var total: int = chains[c]["rings"].size()
	var step := i-run_last
	if c == run_chain and absi(step) == 1 and (run_step == 0 or step == run_step):
		run_step = step
		run_count += 1
	else:
		run_chain = c
		run_first = i
		run_step = 0
		run_count = 1
	run_last = i
	run_gap = 0.0
	ring_passed.emit(c,run_count,total)
	# Only a run that began at an end ring can reach every ring of the chain.
	if run_count >= total:
		var rewarded: bool = clock >= reward_at.get(c,0.0)
		if rewarded: reward_at[c] = clock+REWARD_REST
		run_chain = -1
		chain_completed.emit(c,rewarded)

func _wave(ring: Dictionary) -> void:
	var slot := wave_age.find(wave_age.max())
	wave_age[slot] = 0.0
	var wave := waves[slot]
	wave.position = ring["center"]
	wave.set_meta("facing",Basis.looking_at(ring["normal"],Vector3.UP)*Basis(Vector3.RIGHT,PI*0.5))
	wave.show()

func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var nearest := 120.0
	var light := Vector4.ZERO
	var plane := Vector4.ZERO
	for ring in rings:
		var lit := move_toward(ring["lit"],1.0 if ring["rest"] <= 0.0 else 0.0,dt/0.6)
		var flash := maxf(0.0,ring["flash"]-dt/0.35)
		# One local light for the approach. Fade it out before the next ring takes over.
		if camera and visible and lit + flash > 0.0:
			var center: Vector3 = ring["center"]
			var gap := camera.global_position.distance_to(center)
			if gap < nearest:
				nearest = gap
				var power := (lit + flash * 1.4) * (1.0 - smoothstep(60.0,120.0,gap))
				light = Vector4(center.x,center.y,center.z,power)
				var normal: Vector3 = ring["normal"]
				plane = Vector4(normal.x,normal.y,normal.z,RADIUS)
		if lit == ring["lit"] and flash == ring["flash"]: continue
		ring["lit"] = lit
		ring["flash"] = flash
		ring["paint"].set_shader_parameter("lit",lit)
		ring["paint"].set_shader_parameter("flash",flash)
	if light != last_light:
		last_light = light
		world.set_ring_light(light,plane)
	for n in waves.size():
		if wave_age[n] >= WAVE_SECONDS: continue
		wave_age[n] += dt
		var t := minf(1.0,wave_age[n]/WAVE_SECONDS)
		var wave := waves[n]
		wave.visible = t < 1.0
		var facing: Basis = wave.get_meta("facing")
		wave.basis = Basis.from_scale(Vector3.ONE*RADIUS*(1.0+0.9*(1.0-pow(1.0-t,3.0))))*facing
		wave.material_override.albedo_color = Color(WAVE_TINT,0.8*(1.0-t))

## Where the run in progress goes next, while that ring is lit: {"center", "count" (its place
## in the run), "total", "whole" (the run began at an end, so it can thread the whole chain)}.
## forward picks the way for a run that began mid-chain and has one ring so far.
func next_ring(forward: Vector3) -> Dictionary:
	if run_chain < 0: return {}
	var list: Array = chains[run_chain]["rings"]
	var step := run_step
	if step == 0:
		if run_last == 0: step = 1
		elif run_last == list.size()-1: step = -1
		else:
			var ahead: Vector3 = list[run_last+1]["center"]-list[run_last]["center"]
			step = 1 if ahead.dot(forward) >= 0.0 else -1
	var n := run_last+step
	if n < 0 or n >= list.size() or list[n]["rest"] > 0.0: return {}
	return {"center":list[n]["center"],"count":run_count+1,"total":list.size(),"whole":run_first == 0 or run_first == list.size()-1}

func lit_near(at: Vector3, reach: float) -> PackedVector3Array:
	var found := PackedVector3Array()
	for ring in rings:
		if ring["rest"] <= 0.0 and at.distance_squared_to(ring["center"]) <= reach*reach:
			found.append(ring["center"])
	return found

# Ring centers for one chain: listed points, or points spaced along a guide path (following
# the valley floor when asked), each lifted to clear the ground under the ring, then raised
# so no leg is too steep to climb and every straight leg clears the terrain.
func _centers(data: Dictionary) -> Array[Vector3]:
	var spots: Array[Vector2] = []
	if data.has("points"):
		for q: Vector2 in data["points"]: spots.append(q)
	else:
		var trace: Array[Vector2] = []
		var traced: bool = data.get("trace",false)
		if traced: trace = _trace(data["path"],data["seek"])
		else:
			for q: Vector2 in data["path"]: trace.append(q)
		var step: float = data["step"]
		var travelled := 0.0
		var next := 0.0
		for i in trace.size()-1:
			var length := trace[i].distance_to(trace[i+1])
			while next <= travelled+length:
				var at := trace[i].lerp(trace[i+1],(next-travelled)/length)
				if not traced: at = _lowest_across(at,(trace[i+1]-trace[i]).normalized().orthogonal(),data["seek"])
				spots.append(at)
				next += step
			travelled += length
	var centers: Array[Vector3] = []
	for q in spots:
		var ground := 0.0
		for offset in [Vector2.ZERO,Vector2(RADIUS,0),Vector2(-RADIUS,0),Vector2(0,RADIUS),Vector2(0,-RADIUS)]:
			ground = maxf(ground,world.height_at(q.x+offset.x,q.y+offset.y))
		centers.append(Vector3(q.x,ground+RADIUS+float(data["clear"]),q.y))
	for i in range(centers.size()-2,-1,-1):
		centers[i].y = maxf(centers[i].y,centers[i+1].y-_run(centers[i],centers[i+1])*MAX_GRADE)
	for i in range(1,centers.size()):
		centers[i].y = maxf(centers[i].y,centers[i-1].y-_run(centers[i],centers[i-1])*MAX_GRADE)
	for pass_index in 3:
		for i in centers.size()-1:
			var lift := 0.0
			for k in range(1,16):
				var at := centers[i].lerp(centers[i+1],k/16.0)
				lift = maxf(lift,maxf(0.0,world.height_at(at.x,at.z))+LEG_CLEARANCE-at.y)
			if lift > 0.0:
				centers[i].y += lift
				centers[i+1].y += lift
	return centers

static func _run(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))

func _lowest_across(at: Vector2, across: Vector2, reach: float) -> Vector2:
	var best := at
	var low := INF
	for k in range(-8,9):
		var probe := at+across*k*reach/8.0
		var ground: float = world.height_at(probe.x,probe.y)
		if ground < low:
			low = ground
			best = probe
	return best

# Follows a valley floor from the first guide point to the last: each step looks 30 m ahead,
# finds the low ground across the way and moves halfway toward the middle of it.
func _trace(guide: Array, reach: float) -> Array[Vector2]:
	var at: Vector2 = guide[0]
	var trace: Array[Vector2] = [at]
	var target := 1
	var heading: Vector2 = (guide[1]-guide[0]).normalized()
	var steps := 0
	while target < guide.size() and steps < 2000:
		steps += 1
		var goal: Vector2 = guide[target]
		if at.distance_to(goal) < 70.0:
			target += 1
			continue
		heading = (heading*0.6+(goal-at).normalized()*0.4).normalized()
		var ahead := at+heading*30.0
		var across := heading.orthogonal()
		var low := INF
		for k in range(-12,13):
			var probe := ahead+across*k*reach/12.0
			low = minf(low,world.height_at(probe.x,probe.y))
		var sum := Vector2.ZERO
		var count := 0
		for k in range(-12,13):
			var probe := ahead+across*k*reach/12.0
			if world.height_at(probe.x,probe.y) <= low+3.0:
				sum += probe
				count += 1
		var step_to := ahead.lerp(sum/count,0.5)
		heading = (step_to-at).normalized()
		at = step_to
		trace.append(at)
	return trace
