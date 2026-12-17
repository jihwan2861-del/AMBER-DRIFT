extends "res://drones.gd"

signal dodge_called # the drill's fighter has set its aim and fires in a moment

const TRAILING_DISTANCE := 45.0
const LEAD_DISTANCE := 66.0

var course_heading := 0.0
var overtaking := false
enum Dodge { WAIT, AIM, NOW, FIRED }
const AIM_SECONDS := 1.8   # lining up: a warning to get ready
const CALL_SECONDS := 0.7  # from "now" to the shot; the round itself takes about a second more
const RETRY_SECONDS := 2.2 # time to read what went wrong
var dodge_stage := Dodge.WAIT
var stage_left := 1.0
var dodge_aim := 0.0
var dodge_note := ""
var dodge_misses := 0
var dodge_origin := Vector3.ZERO
var dodge_side := Vector3.RIGHT
var dodge_input := 0.0
var training_stage := -1
var start_kills := 0
var combat_time := 0.0
const FORMATION := [Vector3(-18,0,-155),Vector3(22,0,-170),Vector3(-55,10,-205)]

# The fighter lines up (a filling bar), its aim is set and the call to roll goes out, and only
# then does it fire. Each miss gives the next try a longer call.
func practice_dodge(dt: float, pilot: Node3D, world: Node3D) -> bool:
	var target := drones[0]
	stage_left -= dt
	if dodge_stage < Dodge.NOW:
		target.show()
		target.basis = pilot.basis
		target.position = pilot.position + pilot.basis.z*125.0
		if dodge_stage == Dodge.AIM: dodge_aim = clampf(1.0-stage_left/AIM_SECONDS,0.0,1.0)
		if stage_left > 0.0: return false
		if dodge_stage == Dodge.WAIT:
			dodge_stage = Dodge.AIM
			stage_left = AIM_SECONDS
			dodge_note = ""
			patrol_lock_started.emit()
			return false
		dodge_stage = Dodge.NOW
		stage_left = minf(CALL_SECONDS+0.25*dodge_misses,1.2)
		dodge_origin = pilot.position
		dodge_side = Vector3.RIGHT.rotated(Vector3.UP,pilot.get("heading"))
		dodge_input = 0.0
		dodge_called.emit()
	target.position -= target.basis.z*float(pilot.get("speed"))*dt
	if Input.is_physical_key_pressed(KEY_Q) != Input.is_physical_key_pressed(KEY_E):
		dodge_input += dt
	if dodge_stage == Dodge.NOW:
		if stage_left > 0.0: return false
		dodge_stage = Dodge.FIRED
		rounds.muzzle_flash(target.position)
		rounds.fire_patrol(target.position,-target.basis.z)
	var hit := rounds.advance(dt,pilot,world)
	if not hit and not rounds.rounds.is_empty():
		if (rounds.rounds[0].position-pilot.position).dot(-target.basis.z) < 4.0: return false
	rounds.clear()
	dodge_stage = Dodge.WAIT
	dodge_aim = 0.0
	stage_left = RETRY_SECONDS
	var success := not hit and dodge_input >= 0.1 and absf((pilot.position-dodge_origin).dot(dodge_side)) >= 4.0
	if success:
		target.hide()
		return true
	dodge_misses += 1
	if dodge_input < 0.1: dodge_note = "Q나 E를 누르지 않았어요. 밝아지면 바로 눌러 보세요."
	else: dodge_note = "조금 늦었어요. 밝아지자마자 Q나 E를 길게 누르세요."
	return false

func begin_targets(stage: int, combat: bool, pilot: Node3D) -> void:
	training_stage = stage
	start_kills = defeated
	remaining = FORMATION.size() if combat else 1
	reserve_drones(remaining)
	break_orbits = true
	pilot_ref = pilot
	for i in remaining:
		var target := drones[i]
		target.hp = 4
		target.max_hp = 4
		target.flash = 0.0
		target.paint.albedo_color = Color("#fae4ab")
		target.patrol_side = -1.0 if i%2 == 0 else 1.0
		target.rotation = Vector3(0,pilot.get("heading"),0)
		target.position = pilot.position + target.basis*(FORMATION[i] if combat else Vector3(0,0,-150))
		target.forward = -target.basis.z
		target.pace = pilot.get("speed")
		target.show()

func advance_targets(dt: float, pilot: Node3D, world: Node3D, combat: bool) -> void:
	hit_flash = maxf(0.0,hit_flash-dt)
	if combat:
		combat_time += dt
		run_time += dt
		fire_spacing = maxf(0.0,fire_spacing-dt)
		rounds.advance(dt,pilot,world)
	for target in drones:
		if not target.visible: continue
		if target.position.distance_to(pilot.position) > 480.0:
			target.rotation = Vector3(0,pilot.get("heading"),0)
			target.position = pilot.position + target.basis*FORMATION[target.slot]
		if combat and combat_time > 2.0:
			target.fire_delay -= dt
			_fly_contact(target,pilot,world,pilot.position-target.position,dt)
		else:
			target.velocity = -target.basis.z*float(pilot.get("speed"))
			target.position += target.velocity*dt
			target.position.y = move_toward(target.position.y,pilot.position.y,dt*16.0)
	if combat: _advance_attack(dt,pilot,world)

func advance(dt: float, pilot: Node3D, world: Node3D) -> void:
	hit_flash = maxf(0.0,hit_flash-dt)
	if defeated > 0: return
	var target := drones[0]
	if not deployed or (not overtaking and target.position.distance_to(pilot.position) > 260.0):
		course_heading = pilot.get("heading")
		target.position = pilot.position-Vector3.FORWARD.rotated(Vector3.UP,course_heading)*TRAILING_DISTANCE
		target.rotation.y = course_heading
		target.max_hp = 4
		target.hp = target.max_hp
		target.show()
		remaining = 1
		deployed = true
	if pilot.get("loop_sign") > 0.0: overtaking = true
	var forward := Vector3.FORWARD.rotated(Vector3.UP,course_heading)
	var gap := (target.position-pilot.position).dot(forward)
	var desired_gap := LEAD_DISTANCE if overtaking else -TRAILING_DISTANCE
	var speed := clampf(float(pilot.get("speed"))+(desired_gap-gap)*0.9,0.0,float(pilot.get("cruise_speed"))*1.68)
	var previous := target.position
	target.position += forward*speed*dt
	target.position.y = move_toward(target.position.y,pilot.position.y,dt*16.0)
	target.position.y = maxf(target.position.y,world.height_at(target.position.x,target.position.z)+16.0)
	target.velocity = (target.position-previous)/dt
	target.flash = maxf(0.0,target.flash-dt)
	target.paint.albedo_color = Color("#ffd498") if target.flash > 0.0 else Color("#fae4ab")

func has_tail_position(pilot: Node3D) -> bool:
	var target := drones[0]
	if not target.visible: return false
	var offset := target.position-pilot.position
	var distance := offset.length()
	if distance < 40.0 or distance > 140.0 or absf(offset.y) > 28.0: return false
	var bearing := offset/distance
	return -pilot.basis.z.dot(bearing) >= 0.91 and -target.basis.z.dot(bearing) >= 0.83

func _retire(drone: Drone, _shot_down := false) -> void:
	drone.hide()
	remaining -= 1
