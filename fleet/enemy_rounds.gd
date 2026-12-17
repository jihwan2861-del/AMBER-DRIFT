extends Node3D

signal dispelled(at: Vector3)
signal fired(at: Vector3)

const PATROL_SPEED := 205.0
const Trail := preload("res://cannon_trail.gd")
# Scout and raider share artwork. Heavies have a wider streak.
const ROUND_SCALE := 0.8
const SIZES := [ROUND_SCALE,ROUND_SCALE,1.45*ROUND_SCALE]
const FLASH_LIFE := 0.09
var rounds: Array[Trail] = []
var flashes: Array[MeshInstance3D] = []
var last_hit_from := Vector3.ZERO # direction the last round that hit came from
var projectile := Trail.tracer(0.64,true)
var wakes: Array[QuadMesh] = []
var flash_quads: Array[QuadMesh] = []

func _ready() -> void:
	for size: float in SIZES:
		wakes.append(Trail.tracer(0.46*size,true))
		flash_quads.append(Trail.flash_mesh(8.0*size,Color("#ff4020")))

func advance(dt: float, pilot: Node3D, world: Node3D = null) -> bool:
	var contact := false
	for i in range(flashes.size()-1,-1,-1):
		var flash := flashes[i]
		var left := float(flash.get_meta("life"))-dt
		if left <= 0.0:
			flash.queue_free()
			flashes.remove_at(i)
			continue
		flash.set_meta("life",left)
		flash.scale = Vector3.ONE*(left/FLASH_LIFE)
	var eye := get_viewport().get_camera_3d()
	for i in range(rounds.size()-1,-1,-1):
		var shot := rounds[i]
		var is_tracer: bool = shot.get_meta("tracer",false)
		# Thin rounds that pass right by the camera so they streak instead of filling the screen.
		if is_tracer and eye:
			var near := clampf(eye.global_position.distance_to(shot.global_position)/45.0,0.28,1.0)
			shot.scale = Vector3(near,near,1.0)
		var previous := shot.position
		var speed := PATROL_SPEED if is_tracer else 40.0
		shot.position -= shot.basis.z*speed*dt
		var trail := shot.ribbon
		trail.scale.z = minf(trail.scale.z+speed*dt,12.0*ROUND_SCALE if is_tracer else 4.0)
		var life := float(shot.get_meta("life"))-dt
		shot.set_meta("life",life)
		var blocked := false
		if is_tracer and world:
			var ground: float = world.height_at(shot.position.x,shot.position.z)
			blocked = shot.position.y <= maxf(0.1,ground)
			if world.has_method(&"hits_structure") and world.hits_structure(shot.position): blocked = true
		var closest := Geometry3D.get_closest_point_to_segment(pilot.position,previous,shot.position) if is_tracer else shot.position
		var touched := not blocked and closest.distance_squared_to(pilot.position)<5
		if touched: last_hit_from = shot.basis.z.normalized()
		if touched or blocked or life <= 0:
			contact = contact or touched
			shot.queue_free()
			rounds.remove_at(i)
	return contact

func fire(at: Vector3, direction: Vector3, lifetime := 5.0) -> Trail:
	return _launch(at,direction,projectile,lifetime)

func fire_patrol(at: Vector3, direction: Vector3, kind := 0) -> Trail:
	var shot := _launch(at,direction,wakes[kind],1.5)
	shot.set_meta("tracer",true)
	return shot

func muzzle_flash(at: Vector3, kind := 0) -> void:
	var flash := Trail.flash_node(flash_quads[kind])
	flash.set_meta("life",FLASH_LIFE)
	add_child(flash)
	flash.position = at
	flashes.append(flash)

func _launch(at: Vector3, direction: Vector3, mesh: QuadMesh, lifetime: float) -> Trail:
	var shot := Trail.new(mesh)
	add_child(shot)
	shot.position = at
	shot.basis = Basis(Quaternion(Vector3.FORWARD,direction))
	shot.set_meta("life",lifetime)
	shot.ribbon.scale.z = 0.01
	rounds.append(shot)
	fired.emit(shot.global_position)
	return shot

func clear() -> void:
	for shot in rounds: shot.queue_free()
	rounds.clear()
	for flash in flashes: flash.queue_free()
	flashes.clear()

func dispel(center: Vector3, radius: float) -> void:
	for i in range(rounds.size()-1,-1,-1):
		var shot := rounds[i]
		if shot.position.distance_squared_to(center) > radius*radius: continue
		dispelled.emit(shot.position)
		shot.queue_free()
		rounds.remove_at(i)
