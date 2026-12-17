extends Node3D

@export_range(60, 1200, 10) var durability := 360
@export var volley_interval := 3.8
@export_range(10.0, 90.0) var flight_speed := 68.0
@export_range(60.0, 300.0) var turn_radius := 298.0
var velocity := Vector3.ZERO
var hp := 0
var trailing_hp := 0.0
var flash := 0.0
var cooldown := 0.0
const FleetModel := preload("res://fleet/boss_hull.gd")
var model: FleetModel
var paint := StandardMaterial3D.new()
signal fired(at: Vector3, direction: Vector3)
signal phase_changed(phase: int)
signal escorts(points: Array)               # launch points for kamikaze escorts
signal salvo(points: Array, aim: Vector3)   # launch points for homing missiles
signal barrage(at: Vector3, directions: Array) # a ring of slow, long-lived rounds

# Phases by remaining hull: 1 spread volleys; 2 adds escorts and missile salvos;
# 3 adds ring barrages and fires faster while it burns.
const PHASE_SPLITS := [0.66,0.33]
const PHASE_PAUSE := 1.8          # it reels for this long when a phase breaks
const VOLLEY_PACE := [1.0,0.86,0.72]
const ESCORT_INTERVAL := 16.0
const SALVO_INTERVAL := [8.5,7.0] # phase 2, phase 3
const RING_INTERVAL := 6.0
const RING_ROUNDS := 22
const RING_GAP := 0.5             # the second ring follows this much later, offset half a step
# Hardpoints on the hull, in model space (the art's four engine pods).
const FRONT_PODS := [Vector3(-12.5,2.5,-3.0),Vector3(12.5,2.5,-3.0)]
const REAR_PODS := [Vector3(-12.5,2.0,8.0),Vector3(12.5,2.0,8.0)]
var phase := 1
var pause := 0.0
var shielded := false
var escort_timer := 0.0
var salvo_timer := 0.0
var ring_timer := 0.0
var ring_follow := -1.0
var burn := CPUParticles3D.new()

func _ready() -> void:
	if not model: model = FleetModel.new()
	add_child(model)
	model.build(paint)
	_build_burn()
	hide()

# Smoke and fire pouring from a pod once the ship is in its last phase.
func _build_burn() -> void:
	var puff := SphereMesh.new()
	puff.radius = 1.1
	puff.height = 2.2
	puff.radial_segments = 6
	puff.rings = 3
	var smoke_paint := StandardMaterial3D.new()
	smoke_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_paint.vertex_color_use_as_albedo = true
	smoke_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = smoke_paint
	burn.mesh = puff
	burn.amount = 70
	burn.lifetime = 1.6
	burn.local_coords = false
	burn.emitting = false
	burn.spread = 30
	burn.direction = Vector3.UP
	burn.gravity = Vector3.UP*3.0
	burn.initial_velocity_min = 1.5
	burn.initial_velocity_max = 4.0
	burn.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burn.emission_sphere_radius = 2.0
	var growth := Curve.new()
	growth.add_point(Vector2(0,0.7))
	growth.add_point(Vector2(1,3.4))
	burn.scale_amount_curve = growth
	var ramp := Gradient.new()
	ramp.set_color(0,Color("#ffcf5ae8"))
	ramp.set_color(1,Color(0.3,0.3,0.33,0.0))
	ramp.add_point(0.12,Color("#ff6a2ad8"))
	ramp.add_point(0.3,Color(0.18,0.18,0.2,0.8))
	burn.color_ramp = ramp
	burn.layers = 2
	add_child(burn)

func deploy(pilot: Node3D, world: Node3D) -> void:
	position = pilot.position - Basis(Vector3.UP,pilot.heading).z * 205.0
	position.y = maxf(position.y-10.0, world.height_at(position.x,position.z)+11)
	rotation.y = pilot.heading + 0.55
	if world.has_method("chase_point"):
		position = world.chase_point(pilot.position.z-165.0,0)
		position.y += 10.0
	hp = durability
	trailing_hp = hp
	cooldown = volley_interval
	phase = 1
	shielded = false
	pause = 0.0
	ring_follow = -1.0
	burn.emitting = false
	show()

func advance(dt: float, pilot: Node3D, world: Node3D) -> void:
	if not visible: return
	if world.has_method("chase_point"):
		var previous := position
		position = world.chase_point(position.z-31.0*dt,0)
		position.y += 10.0
		velocity = (position-previous)/dt
		rotation.y = atan2(-velocity.x,-velocity.z)
	else:
		rotation.y += dt * flight_speed / turn_radius
		velocity = -basis.z * flight_speed
		position += velocity * dt
		position.y = maxf(position.y,world.height_at(position.x,position.z)+10)
	flash = maxf(0,flash-dt)
	if flash <= 0:
		trailing_hp = move_toward(trailing_hp,hp,dt*durability*0.85)
	_check_phase()
	burn.emitting = phase >= 3
	if burn.emitting: burn.global_position = global_transform*REAR_PODS[0]
	if shielded:
		paint.albedo_color = Color.WHITE
		return
	if pause > 0.0:
		pause -= dt
		var reel := fmod(pause,0.2) < 0.1
		paint.albedo_color = Color(2.4,1.2,0.8) if reel else Color.WHITE
		return
	cooldown -= dt
	var warning := cooldown < 0.8 and fmod(cooldown,0.36)<0.18
	paint.albedo_color = Color(2,1.45,1.0) if flash>0 or warning else Color.WHITE
	if cooldown <= 0:
		cooldown = volley_interval * VOLLEY_PACE[phase-1]
		var aim := position.direction_to(pilot.position)
		for angle in [-18,-9,9,18]:
			fired.emit(position + Vector3.UP*3,aim.rotated(Vector3.UP,deg_to_rad(angle)))
	if phase >= 2: _advance_carrier(dt,pilot)
	if phase >= 3: _advance_rings(dt,pilot)

func _check_phase() -> void:
	var ratio := float(hp)/maxi(1,durability)
	var target := 1
	for split: float in PHASE_SPLITS:
		if ratio <= split: target += 1
	if target <= phase: return
	phase = target
	pause = PHASE_PAUSE
	cooldown = maxf(cooldown,PHASE_PAUSE+1.0)
	escort_timer = PHASE_PAUSE+1.0
	salvo_timer = PHASE_PAUSE+3.0
	ring_timer = PHASE_PAUSE+1.5
	ring_follow = -1.0
	phase_changed.emit(phase)

func _advance_carrier(dt: float, pilot: Node3D) -> void:
	escort_timer -= dt
	if escort_timer <= 0.0:
		escort_timer = ESCORT_INTERVAL
		escorts.emit(REAR_PODS.map(func(pod: Vector3): return transform*pod))
	salvo_timer -= dt
	if salvo_timer <= 0.0:
		salvo_timer = SALVO_INTERVAL[phase-2]
		var pods: Array = FRONT_PODS.map(func(pod: Vector3): return transform*pod)
		if phase >= 3: pods.append(transform*Vector3(0,4.0,-10.0))
		salvo.emit(pods,pilot.position)

# Two rings of rounds, the second offset half a step, tilted so the sheet passes through
# the jet's altitude at the jet's range: climb, dive or thread a gap.
func _advance_rings(dt: float, pilot: Node3D) -> void:
	if ring_follow >= 0.0:
		ring_follow -= dt
		if ring_follow < 0.0: _ring(pilot,PI/RING_ROUNDS,3.0)
	ring_timer -= dt
	if ring_timer > 0.0: return
	ring_timer = RING_INTERVAL
	ring_follow = RING_GAP
	_ring(pilot,0.0,-1.0)

func _ring(pilot: Node3D, offset: float, lift: float) -> void:
	var center := position+Vector3.UP*(3.0+lift)
	var flat := Vector2(pilot.position.x-center.x,pilot.position.z-center.z).length()
	var rise := clampf((pilot.position.y-center.y)/maxf(flat,40.0),-0.6,0.6)
	var directions: Array = []
	for i in RING_ROUNDS:
		var angle := offset+TAU*i/RING_ROUNDS
		directions.append(Vector3(sin(angle),rise,cos(angle)).normalized())
	barrage.emit(center,directions)

func hit(point: Vector3, damage: int = 1) -> bool:
	if not visible or shielded or not model.contains_point(to_local(point)): return false
	hp = maxi(0,hp-damage)
	flash = 0.1
	if hp <= 0:
		burn.emitting = false
		hide()
	return true
