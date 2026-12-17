extends Node3D

signal charging
signal discharged
@export var pulse_radius := 35.0
@export var reach := 175.0
@export_range(1.0, 3.0, 0.1) var width_scale := 1.8
const CHARGE_TIME := 0.22
@export_range(0.7, 5.0, 0.1) var fire_time := 2.4
const TICKS := 12
var elapsed := 0.0
var ticks := 0
var ring := MeshInstance3D.new()
var beam := preload("res://arc_beam_visual.gd").new()
var lights: Array[MeshInstance3D] = []

func _ready() -> void:
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.92
	hoop.outer_radius = 1.0
	ring.mesh = hoop
	_style(ring,Color("#58f8ff"))
	add_child(ring)
	add_child(beam)
	for i in 2:
		var light := MeshInstance3D.new()
		light.mesh = BoxMesh.new()
		_style(light,Color("#92ffff"))
		add_child(light)
		lights.append(light)
	hide()

func _style(part: MeshInstance3D, tint: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	if tint.a < 1: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	part.material_override = mat
	part.layers = 2

func start(pilot: Node3D, rounds: Node3D) -> void:
	elapsed = 0
	ticks = 0
	ring.position = pilot.position
	ring.scale = Vector3.ONE
	ring.show()
	beam.hide()
	for light in lights:
		light.position = pilot.position
		light.show()
	show()
	charging.emit()
	rounds.dispel(pilot.position,pulse_radius)

func advance(dt: float, pilot: Node3D, aim: Vector3, world: Node3D, enemies: Node3D) -> void:
	if not visible: return
	elapsed += dt
	var t := minf(elapsed/CHARGE_TIME,1)
	ring.scale = Vector3.ONE * lerpf(1,pulse_radius,t)
	ring.visible = t < 1
	for i in lights.size():
		var side := 2*i-1
		lights[i].position = pilot.to_global(Vector3(side*2.7*(1-t),0,-1.2-2*t))
		lights[i].scale = Vector3.ONE * (0.4+t)
		lights[i].visible = t < 1
	if t < 1: return
	if ticks == 0: discharged.emit()
	var origin := pilot.to_global(Vector3(0,0,-3.2))
	var direction := origin.direction_to(aim)
	var length := reach
	for n in range(1,ceili(reach/2.0)+1):
		var distance := minf(reach,n*2.0)
		var point := origin + direction*distance
		if point.y <= maxf(0.15,world.height_at(point.x,point.z)):
			length = distance
			break
	beam.draw_ray(origin,direction,length,elapsed-CHARGE_TIME,width_scale,fire_time)
	var due := mini(TICKS,1+floori((elapsed-CHARGE_TIME)*TICKS/fire_time))
	while ticks < due:
		enemies.beam_hit(origin,direction,length,width_scale)
		ticks += 1
	if elapsed >= CHARGE_TIME+fire_time: hide()
