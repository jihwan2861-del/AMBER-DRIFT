extends Node3D

@export_range(10, 120) var cruise_speed := 60.0
@export_range(1, 3) var boost_ratio := 1.65
@export_range(0.1, 3) var turn_rate := 1.05
@export_range(1.0, 35.0) var strafe_speed := 20.0
@export_range(0.0, 45.0) var strafe_bank_degrees := 20.0
@export_range(0.05, 0.5, 0.01) var strafe_response_seconds := 0.12
@export_range(0.2, 0.9, 0.05) var brake_ratio := 0.5
@export_range(5.0, 45.0, 1.0) var keyboard_pitch_degrees := 25.0
@export_range(10.0, 45.0, 1.0) var mouse_pitch_degrees := 24.0
@export_range(0.5, 5) var roll_rate := 2.6
@export_range(1.0, 90.0, 1.0) var max_bank_degrees := 60.0
@export_range(0.0, 90.0, 1.0) var bank_turn_degrees := 32.0
@export_range(0.2, 1.2, 0.05) var roll_hold_seconds := 0.45
@export_range(0.3, 1.5, 0.05) var spin_seconds := 0.65
@export_range(0.0, 2.0, 0.05) var bank_hold_seconds := 1.0
@export_range(0.05, 0.6, 0.01) var rotation_response_seconds := 0.18
@export_range(40, 300) var ceiling := 290.0
@export_range(1.0, 7.0) var flame_length := 3.8
@export_range(8, 96) var plume_particles := 48
@export_range(4, 64) var spark_particles := 26
@export_range(2.0, 45.0, 1.0) var wheel_degrees_per_tick := 15.0
@export_range(90.0, 720.0, 15.0) var wheel_degrees_per_second := 360.0
@export_range(0.05, 0.4, 0.01) var wheel_smooth_time := 0.14
@export_range(90.0, 180.0, 1.0) var auto_loop_threshold := 120.0
@export_range(0.3, 2.0, 0.05) var auto_loop_duration := 0.8
var loop_sign := 0.0
var loop_elapsed := 0.0
var wheel_velocity := 0.0
var wheel_pitch := 0.0
var pending_pitch := 0.0
var emitters: Array[CPUParticles3D] = []
var exhaust := Node3D.new()
var speed: float
const EVADE_SPEED := 32.0
var lateral_speed := 0.0
var heading := 0.0
var yaw_velocity := 0.0
var roll_velocity := 0.0
var pitch_velocity := 0.0
var pitch := 0.0
var bank := 0.0
var keyboard_bank := 0.0
var bank_remaining := 0.0
var held_direction := 0.0
var held_seconds := 0.0
var spin_direction := 0.0
var spin_elapsed := 0.0
var boosting := false
var boost_kick := 0.0 # Existing tuning key, now controls sustained airframe vibration.
var vibration_time := 0.0
var vibration_level := 0.0
var airframe_mount := Node3D.new()
var surge_left := 0.0 # seconds left of a boost ring's push
var sheath := preload("res://air_sheath.gd").new()
var flare := 0.0 # 1 as a boost kicks in, easing back to 0: stretches the flames
var nozzle_exits: Array = []
var nozzle_size := 0.3
var visual := preload("res://aircraft_visual.gd").new()
var flames: Array[MeshInstance3D] = []

func _ready() -> void:
	speed = cruise_speed
	visual.refitted.connect(_place_exhaust)
	add_child(airframe_mount)
	airframe_mount.add_child(visual)
	airframe_mount.add_child(exhaust)
	exhaust.hide()
	add_child(sheath)
	for side in [-1.0, 1.0]:
		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = 0.49
		cone.top_radius = 0.025
		cone.height = 1.0
		cone.radial_segments = 8
		cone.rings = 7
		var heat := ShaderMaterial.new()
		heat.shader = preload("res://exhaust.gdshader")
		heat.set_shader_parameter("phase", side * 1.8)
		flame.mesh = cone
		flame.material_override = heat
		flame.rotation.x = PI * 0.5
		flame.scale.y = flame_length
		exhaust.add_child(flame)
		flames.append(flame)
		for sparks in [false, true]:
			var emitter := preload("res://boost_particles.gd").new()
			emitter.configure(flame_length, sparks, spark_particles if sparks else plume_particles)
			airframe_mount.add_child(emitter)
			emitters.append(emitter)
	if visual.fitted.x >= 0: _place_exhaust()

# Seats the boost flames and their sparks in the nozzles of whichever airframe is fitted.
func _place_exhaust() -> void:
	nozzle_exits = visual.nozzles()
	nozzle_size = visual.nozzle_radius()
	_size_flames(1.0)
	for n in flames.size():
		for e in 2:
			emitters[n * 2 + e].position = nozzle_exits[n]
			emitters[n * 2 + e].emission_sphere_radius = nozzle_size * 0.72
	sheath.fit(visual)

# Flames grow from the nozzles; a stretch above 1 also fattens them a little.
func _size_flames(stretch: float) -> void:
	if nozzle_exits.size() < flames.size(): return
	var length := flame_length * stretch
	var width := nozzle_size / 0.49 * (1.0 + 0.3 * (stretch - 1.0))
	for n in flames.size():
		flames[n].position = nozzle_exits[n] + Vector3.BACK * length * 0.5
		flames[n].scale = Vector3(width, length, width)

func turn_wheel(ticks: float) -> void:
	if loop_sign != 0.0:
		return
	pending_pitch += deg_to_rad(wheel_degrees_per_tick) * ticks
	var target := wheel_pitch + pending_pitch
	if absf(target) >= deg_to_rad(auto_loop_threshold) - 0.000001:
		loop_sign = signf(target)
		# Carry momentum through the threshold instead of braking at it.
		pending_pitch = loop_sign * TAU - wheel_pitch

func _advance_wheel(dt: float) -> void:
	var threshold := deg_to_rad(auto_loop_threshold)
	if loop_sign != 0.0 and wheel_pitch * loop_sign >= threshold:
		loop_elapsed = minf(loop_elapsed + dt, auto_loop_duration)
		var t := loop_elapsed / auto_loop_duration
		var arc := TAU - threshold
		# Hermite curve matches incoming speed and finishes at rest.
		var tangent := clampf(wheel_velocity * loop_sign * auto_loop_duration, 0.0, 3.0 * arc)
		wheel_pitch = loop_sign * (threshold + arc * smoothstep(0.0, 1.0, t) + tangent * t * (1.0 - t) ** 2)
		if t >= 1.0 - 0.000001:
			wheel_pitch = 0.0
			wheel_velocity = 0.0
			loop_elapsed = 0.0
			loop_sign = 0.0
		return
	# Critically damp the unwrapped angle so repeated ticks retain momentum.
	var frequency := 2.0 / wheel_smooth_time
	var max_error := deg_to_rad(wheel_degrees_per_second) * wheel_smooth_time
	var error := clampf(pending_pitch, -max_error, max_error)
	var decay := exp(-frequency * dt)
	var impulse := (wheel_velocity - frequency * error) * dt
	var step_angle := error + (impulse - error) * decay
	wheel_velocity = (wheel_velocity - frequency * impulse) * decay
	if absf(pending_pitch) < 0.00001 and absf(wheel_velocity) < 0.0002:
		step_angle = pending_pitch
		wheel_velocity = 0.0
	pending_pitch -= step_angle
	wheel_pitch += step_angle
	if loop_sign != 0.0 and wheel_pitch * loop_sign >= threshold:
		wheel_pitch = loop_sign * threshold
		pending_pitch = 0.0
	if is_zero_approx(wheel_pitch):
		wheel_pitch = 0.0

func _advance_spin(direction: float, dt: float) -> float:
	if direction != held_direction:
		held_direction = direction
		held_seconds = 0.0
	if direction != 0.0 and held_seconds < roll_hold_seconds:
		held_seconds += dt
		if held_seconds >= roll_hold_seconds and spin_direction == 0.0:
			spin_direction = direction
			spin_elapsed = 0.0
	if spin_direction == 0.0:
		return 0.0
	spin_elapsed += dt
	if spin_elapsed >= spin_seconds:
		spin_direction = 0.0
		return 0.0
	return spin_direction * TAU * smoothstep(0.0, spin_seconds, spin_elapsed)

const SURGE_CAP := 5.0 # most seconds of ring push that can stack up
const SURGE_EXTRA := 0.35 # ring push speed above boost speed, in cruise speeds
const FLARE_SECONDS := 0.45 # how long the flames take to settle after a boost kicks in
const FLARE_STRETCH := 0.75 # extra flame length at the moment it kicks in

## A ring briefly pushes the jet above its sustained Shift speed.
func ring_surge(seconds: float) -> void:
	surge_left = minf(SURGE_CAP, surge_left + seconds)
	_kick()

## How far above cruise the jet is flying: 0 at cruise, 1 at the top of a ring's push.
func speed_rush() -> float:
	return clampf((speed / cruise_speed - 1.0) / (boost_ratio + SURGE_EXTRA - 1.0), 0.0, 1.0)

# The jolt of a boost kicking in or a ring's push, drawn on the jet instead of shaking the camera.
func _kick() -> void:
	if sheath.burst(): flare = 1.0

func _update_boost(dt: float, requested: bool, braking: bool) -> void:
	surge_left = maxf(0.0, surge_left - dt)
	var active := not braking and (requested or surge_left > 0.0)
	if active != boosting:
		boosting = active
		exhaust.visible = active
		for emitter in emitters:
			emitter.emitting = active
		if active: _kick()
	_update_vibration(dt)

# Move only the visible jet and attached effects. Flight, camera and aim stay stable.
func _update_vibration(dt: float) -> void:
	var target := boost_kick if boosting else 0.0
	vibration_level = move_toward(vibration_level, target, dt * (14.0 if boosting else 8.0))
	if vibration_level == 0.0:
		airframe_mount.transform = Transform3D.IDENTITY
		sheath.transform = Transform3D.IDENTITY
		vibration_time = 0.0
		return
	vibration_time += dt
	var t := vibration_time * TAU
	var heave := 0.72 * sin(8.3*t) + 0.28 * sin(13.1*t)
	var sway := 0.68 * sin(6.7*t) + 0.32 * sin(11.3*t)
	var roll := 0.65 * sin(5.2*t) + 0.35 * sin(9.7*t)
	airframe_mount.position = Vector3(0.066*sway, 0.115*heave, 0.0) * vibration_level
	airframe_mount.rotation = Vector3(0.012*sin(7.6*t), 0.006*sway, 0.036*roll) * vibration_level
	sheath.transform = airframe_mount.transform

func fly(dt: float, pointer: Vector2, world: Node3D) -> bool:
	var steering := Vector2(signf(pointer.x)*pow(absf(pointer.x),1.4), signf(pointer.y)*pow(absf(pointer.y),1.4))
	var strafe := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var roll_input := float(Input.is_physical_key_pressed(KEY_Q)) - float(Input.is_physical_key_pressed(KEY_E))
	var climb_input := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var braking := Input.is_physical_key_pressed(KEY_SPACE)
	_update_boost(dt, Input.is_physical_key_pressed(KEY_SHIFT), braking)
	if flare > 0.0:
		flare = maxf(0.0, flare - dt / FLARE_SECONDS)
		_size_flames(1.0 + FLARE_STRETCH * flare * flare)
	var surging := surge_left > 0.0 and not braking
	var target := cruise_speed
	if braking:
		target *= brake_ratio
	elif surging:
		target *= boost_ratio + SURGE_EXTRA
	elif boosting:
		target *= boost_ratio
	speed = move_toward(speed, target, dt * cruise_speed * (1.6 if braking else (2.2 if surging else 0.9)))
	var lateral_target := -roll_input * EVADE_SPEED if roll_input != 0.0 else strafe * strafe_speed
	lateral_speed = lerpf(lateral_speed, lateral_target, 1.0 - exp(-dt / strafe_response_seconds))
	_advance_wheel(dt)
	var response := 1.0 - exp(-dt / rotation_response_seconds)
	var yaw_rate := -steering.x * turn_rate
	var target_pitch := clampf(deg_to_rad(climb_input * keyboard_pitch_degrees - steering.y * mouse_pitch_degrees), -0.82, 0.82)
	# A damped spring slows each axis before reversing direction.
	var frequency := 1.0 / rotation_response_seconds
	var decay := 1.0 - response
	var pitch_error := pitch - target_pitch
	var pitch_step := (pitch_velocity + frequency * pitch_error) * dt
	pitch = target_pitch + (pitch_error + pitch_step) * decay
	pitch_velocity = (pitch_velocity - frequency * pitch_step) * decay
	var limit := deg_to_rad(max_bank_degrees)
	var spin := _advance_spin(roll_input, dt)
	var target_bank := clampf(-steering.x * 0.94 - strafe * deg_to_rad(strafe_bank_degrees), -limit, limit)
	if roll_input != 0.0:
		bank_remaining = bank_hold_seconds
		target_bank = roll_input * limit
	elif strafe != 0.0 or absf(steering.x) > 0.02:
		bank_remaining = 0.0
	elif bank_remaining > 0.0:
		bank_remaining = maxf(0.0, bank_remaining - dt)
		target_bank = bank
		roll_velocity = 0.0
	var bank_error := clampf(bank - target_bank, -roll_rate / frequency, roll_rate / frequency)
	var bank_step := (roll_velocity + frequency * bank_error) * dt
	bank += (bank_error + bank_step) * decay - bank_error
	roll_velocity = (roll_velocity - frequency * bank_step) * decay
	if roll_input != 0.0 or bank_remaining > 0.0:
		keyboard_bank = bank
	else:
		keyboard_bank = lerpf(keyboard_bank, 0.0, response)
	yaw_rate += deg_to_rad(bank_turn_degrees) * keyboard_bank / limit
	yaw_velocity = lerpf(yaw_velocity, yaw_rate, response)
	heading = wrapf(heading + yaw_velocity * dt, -PI, PI)
	rotation = Vector3(pitch + wheel_pitch, heading, bank + spin)
	position -= transform.basis.z * speed * dt
	# Keep lateral movement horizontal even during a roll or loop.
	position += Vector3.RIGHT.rotated(Vector3.UP, heading) * lateral_speed * dt
	position.y = minf(position.y,ceiling)
	var surface := maxf(0.0,world.height_at(position.x,position.z))
	return position.y <= surface + 1.0
