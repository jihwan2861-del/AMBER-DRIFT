extends Camera3D

@export_enum("Top down","Chase","Cockpit") var view := 1
@export_range(15, 80) var top_height := 39.0
@export_range(0.05, 0.28, 0.01) var top_look_ahead := 0.17
@export_range(6, 45) var chase_distance := 9.0
@export_range(1.0, 8.0, 0.1) var chase_height := 3.6
@export_range(45, 95) var cruising_fov := 62.0
@export_range(0.15, 1.0, 0.05) var chase_pitch_follow := 0.45
@export_range(0.2, 2.0, 0.05) var transition_seconds := 0.85
@export_group("Boost")
@export_range(0.0, 9.0, 0.1) var surge_distance := 3.5 # how far the camera drops back at top speed
@export_range(0.0, 9.0, 0.1) var lunge_distance := 4.0 # extra drop-back while the jet is still gaining speed
@export_range(0.0, 12.0, 0.1) var rush_fov := 6.0 # extra view angle at top speed, in degrees
@export_range(0.2, 1.5, 0.05) var rush_seconds := 0.6 # about how long the pull-back takes to settle
@onready var feedback := get_node("../Feedback")
var forward_aim := Vector3.ZERO
var initialized := false
var elapsed := 0.0
var blend := Vector3.ZERO
var start_blend := Vector3.ZERO
var cockpit_opacity := 0.0
var hull_parts: Array[MeshInstance3D] = []
var follow_position := Vector3.ZERO
var rush := 0.0 # eased speed above cruise: 0 at cruise, 1 at the top of a ring's push
var hit_scale := 1.0
var loop_tracking := 0.0
var loop_blend := 0.0
var paced_speed := 0.0 # the jet's speed, trailing it by about LUNGE_SECONDS
var lunge := 0.0 # how far the speed runs ahead of paced_speed: 0 while it holds steady
const LUNGE_SECONDS := 0.45

func select_view(index: int) -> void:
	if index == view or index < 0 or index > 2:
		return
	start_blend = blend
	elapsed = 0.0
	view = index

func follow(pilot: Node3D, dt: float) -> void:
	var facing := Basis(Vector3.UP, pilot.heading)
	var w := 1.0 - exp(-8.0 * dt)
	var goal := Vector3.ZERO
	goal[view] = 1.0
	if not initialized:
		initialized = true
		start_blend = goal
		w = 1.0
		paced_speed = pilot.speed
		for child in pilot.visual.find_children("*","MeshInstance3D",true,false):
			hull_parts.append(child)
	# Speed shows as camera travel and a wider view, never as a shake. The camera rides
	# close at cruise; a dash shoots the jet ahead while it gains speed, then the camera
	# catches up to a steadier drop-back for as long as the speed holds. The push of the
	# dash is drawn as wind wrapping the jet (air_sheath.gd), the rush of air on the HUD
	# (air_streaks.gd).
	rush = lerpf(rush, pilot.speed_rush(), 1.0 - exp(-3.0 * dt / rush_seconds))
	paced_speed = lerpf(paced_speed, pilot.speed, 1.0 - exp(-dt / LUNGE_SECONDS))
	lunge = clampf((pilot.speed - paced_speed) / (0.45 * pilot.cruise_speed), 0.0, 1.2)
	elapsed = minf(transition_seconds, elapsed + dt)
	blend = start_blend.lerp(goal, smoothstep(0.0, transition_seconds, elapsed))

	var brake_fov := clampf((pilot.speed / pilot.cruise_speed - 1.0) * 12.0, -5.0, 0.0)
	fov = lerpf(fov, cruising_fov + brake_fov + rush * rush_fov, w)
	var extra_speed := maxf(0.0, pilot.speed - pilot.cruise_speed)
	var lead := extra_speed * dt / maxf(exp(8.0 * dt) - 1.0, 0.0001)
	var offset := facing.z * (surge_distance * rush + lunge_distance * lunge)
	# Keep the chase spring running even while a different view is active.
	var target := pilot.position + facing * Vector3(0, chase_height, chase_distance - lead)
	# During a wheel loop the jet can overtake the chase spring vertically.
	var anchor := pilot.position + facing * Vector3(0, chase_height, chase_distance + pilot.cruise_speed / 8.0)
	# At spawn the spring has no previous frames to establish its cruising lag.
	follow_position = anchor if dt == 0.0 else follow_position.lerp(target,w)
	loop_blend = lerpf(loop_blend, smoothstep(0.0, 1.0, absf(pilot.wheel_pitch)), 1.0 - exp(-12.0 * dt))
	var chase := follow_position.lerp(anchor, loop_tracking * loop_blend) + offset
	var terrain = get_node("../World")
	chase.y = maxf(chase.y, terrain.height_at(chase.x, chase.z) + 1.4)
	# Let the exterior horizon follow only part of the aircraft pitch.
	var pitch_gap := clampf(pilot.pitch * (1.0 - chase_pitch_follow), -deg_to_rad(16), deg_to_rad(16))
	var camera_pitch: float = pilot.pitch - pitch_gap
	var aim := pilot.position - (facing * Basis(Vector3.RIGHT,camera_pitch)).z * 100.0
	var chase_basis := Basis.looking_at(aim - chase, Vector3.UP)
	var top_basis := facing * Basis(Vector3.RIGHT, -PI * 0.5)
	var advance := 2.0 * top_height * tan(deg_to_rad(fov * 0.5)) * top_look_ahead
	var top := pilot.position + facing * Vector3(0, top_height, -advance) + offset * 0.5
	var seat := pilot.transform.translated_local(Vector3(0, 0.7, -1.0))

	# Blend the camera arm in camera space to orbit around the aircraft.
	var exterior := blend.x + blend.y
	var top_weight := blend.x / exterior if exterior > 0.00001 else 0.0
	var arm := chase_basis.inverse() * (chase - pilot.position)
	var top_arm := top_basis.inverse() * (top - pilot.position)
	basis = chase_basis.slerp(top_basis, top_weight).slerp(seat.basis, blend.z)
	position = pilot.position + basis * arm.lerp(top_arm, top_weight) * exterior
	position += (seat.origin - pilot.position) * blend.z
	if exterior > 0.0:
		position.y = maxf(position.y, terrain.height_at(position.x, position.z) + 1.4)

	cockpit_opacity = smoothstep(0.58, 1.0, blend.z)
	var fade := smoothstep(0.42, 0.77, blend.z)
	pilot.visible = fade < 1.0
	for part in hull_parts:
		part.transparency = fade
	rotate_object_local(Vector3.RIGHT, deg_to_rad(hit_scale*feedback.shake*sin(feedback.shake_phase)))
	rotate_object_local(Vector3.UP, deg_to_rad(0.65)*hit_scale*feedback.shake*cos(feedback.shake_phase*1.4))
	# Both the fixed HUD sight and unguided weapons use the center camera ray.
	var center := get_viewport().get_visible_rect().get_center()
	var depth := blend.dot(Vector3(maxf(2.0,position.y-pilot.position.y),position.distance_to(aim),100.0))
	forward_aim = project_position(center,depth)
