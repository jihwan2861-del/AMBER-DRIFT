extends Node3D

signal fired

const Trail := preload("res://cannon_trail.gd")
const FLASH_LIFE := 0.065
# Ground stations lock on from this far with any aircraft, and whatever is fired on that lock
# flies far enough to reach them.
const STATION_LOCK := 600.0
const STATION_MARGIN := 100.0

@export_range(2.0, 18.0) var volleys_per_second := 8.0
@export_range(120.0, 400.0) var shot_speed := 310.0
@export_range(0.4, 2.0) var lifetime := 1.25
@onready var drones := get_node("../Drones")
var shots: Array[Trail] = []
var cooldown := 0.0
var cannon_held := false
var cannon_pending := false
var last_free_kills := 0
var gun_damage := 1
@export_range(5, 45) var lock_degrees := 24.0
var locked: Node3D
var designated: Node3D
var aim_point := Vector3.ZERO
var secondary := preload("res://secondary_weapons.gd").new()
var wide_gun := false
var secondary_pending := false
var flashes: Array[MeshInstance3D] = []
var flash_left := 0.0

func _ready() -> void:
	add_child(secondary)
	var flash_mesh := Trail.flash_mesh(2.3,Color("#ffab29"))
	for i in 4:
		var flash := Trail.flash_node(flash_mesh)
		flash.hide()
		add_child(flash)
		flashes.append(flash)
	var wake := Trail.tracer(0.24,false)
	for i in 4 * (ceili((STATION_LOCK+STATION_MARGIN)/shot_speed * volleys_per_second) + 1):
		var shot := Trail.new(wake)
		shot.hide()
		add_child(shot)
		shots.append(shot)

func advance(dt: float, pilot: Node3D, camera: Camera3D, world: Node3D) -> void:
	if flash_left > 0.0:
		flash_left = maxf(0.0,flash_left-dt)
		for i in flashes.size():
			var flash := flashes[i]
			if not flash.visible: continue
			if flash_left <= 0.0:
				flash.hide()
				continue
			var mount: Vector3 = pilot.visual.cannon_mount(-1.0 if i%2 == 0 else 1.0,i >= 2)
			flash.position = pilot.to_global(mount + Vector3.FORWARD*0.45)
			flash.scale = Vector3.ONE * (flash_left / FLASH_LIFE)
	var check_structure := world.has_method(&"hits_structure")
	for shot in shots:
		if not shot.visible: continue
		var remaining: float = shot.get_meta("life") - dt
		shot.set_meta("life", remaining)
		shot.ribbon.scale.z = clampf((float(shot.get_meta("span"))-remaining)*shot_speed,0.01,11.0)
		var steps := ceili(shot_speed * dt / 0.8)
		for step in steps:
			shot.position -= shot.basis.z.normalized() * shot_speed * dt / steps
			var p := shot.position
			if remaining <= 0.0 or p.y <= maxf(0.15, world.height_at(p.x,p.z)) or (check_structure and world.hits_structure(p)):
				shot.hide()
				break
			if drones.hit(p,gun_damage):
				shot.hide()
				break
	cooldown -= dt
	var target: Vector3 = camera.forward_aim
	locked = _select_target(pilot,camera,world)
	if locked:
		var velocity: Vector3 = locked.velocity
		target = locked.position
		for step in 2:
			target = locked.position + velocity * (pilot.position.distance_to(target) / shot_speed)
	aim_point = target
	secondary.advance(dt,world,drones)
	if drones.free_flight and drones.defeated > last_free_kills:
		secondary.replenish(drones.defeated-last_free_kills)
		last_free_kills = drones.defeated
	if drones.cleared:
		secondary_pending = false
		return
	if secondary_pending:
		secondary.launch(pilot,locked.position if secondary.guided and locked else camera.forward_aim,locked,_station_reach(pilot))
		secondary_pending = false
	var firing := (cannon_held or cannon_pending) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if firing and cooldown <= 0.0:
		cannon_pending = false
		fired.emit()
		cooldown = maxf(-dt, cooldown) + 1.0 / volleys_per_second
		for side in [-1.0,1.0]:
			_launch(pilot,target,side,false,0)
		if wide_gun:
			for side in [-1.0,1.0]:
				_launch(pilot,target,side,true,side*3.5)
	elif not firing:
		cooldown = maxf(0.0, cooldown)

func _launch(pilot: Node3D, target: Vector3, side: float, extra: bool, angle: float) -> void:
	for shot in shots:
		if shot.visible: continue
		var mount: Vector3 = pilot.visual.cannon_mount(side,extra)
		shot.position = pilot.to_global(mount + Vector3.FORWARD*0.45)
		var direction := shot.position.direction_to(target).rotated(pilot.basis.y,deg_to_rad(angle))
		shot.basis = Basis(Quaternion(Vector3.FORWARD,direction))
		var span := maxf(lifetime,_station_reach(pilot)/shot_speed)
		shot.set_meta("life",span)
		shot.set_meta("span",span)
		shot.ribbon.scale.z = 0.01
		shot.show()
		var flash := flashes[(2 if extra else 0) + (1 if side > 0 else 0)]
		flash.position = shot.position
		flash.scale = Vector3.ONE
		flash.show()
		flash_left = FLASH_LIFE
		return

# How far a round must fly to reach the station it is locked to; 0 for any other target.
func _station_reach(pilot: Node3D) -> float:
	if not is_instance_valid(locked) or not locked in drones.objectives: return 0.0
	return pilot.position.distance_to(locked.position)+STATION_MARGIN

func cycle_target(pilot: Node3D) -> void:
	var contacts := active_contacts()
	contacts.sort_custom(func(a: Node3D, b: Node3D):
		return a.position.distance_squared_to(pilot.position) < b.position.distance_squared_to(pilot.position)
	)
	if contacts.is_empty(): return
	var current := designated if designated else locked
	designated = contacts[(contacts.find(current)+1) % contacts.size()]

func active_contacts() -> Array[Node3D]:
	var contacts: Array[Node3D] = []
	for core in drones.objectives:
		if core.visible: contacts.append(core)
	for drone in drones.drones:
		if drone.visible: contacts.append(drone)
	if drones.flagship.visible and not drones.flagship.shielded: contacts.append(drones.flagship)
	return contacts

func _select_target(pilot: Node3D, camera: Camera3D, world: Node3D) -> Node3D:
	var best: Node3D
	var sight_direction := pilot.position.direction_to(camera.forward_aim)
	var best_score := -1.0
	if designated and not designated.visible: designated = null
	for enemy in active_contacts():
		if designated and enemy != designated: continue
		if not enemy.visible or camera.is_position_behind(enemy.position): continue
		var offset := enemy.position - pilot.position
		var tracking_range := maxf(shot_speed*lifetime*0.85,secondary.max_range) if secondary.guided else shot_speed*lifetime*0.85
		if enemy in drones.objectives: tracking_range = STATION_LOCK
		if offset.length() > tracking_range: continue
		if world.has_method("sensor_blocked") and world.sensor_blocked(pilot.position,enemy.position): continue
		var alignment := sight_direction.dot(offset.normalized())
		var retained := enemy == locked
		if alignment < cos(deg_to_rad(lock_degrees + (8.0 if retained else 0.0))): continue
		var score := alignment + (0.06 if retained else 0.0)
		if score > best_score:
			best_score = score
			best = enemy
	return best
