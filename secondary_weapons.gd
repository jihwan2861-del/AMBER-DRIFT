extends Node3D

signal launched
const Trail := preload("res://cannon_trail.gd")
const Vapor := preload("res://vapor_trail.gd")
var ammunition := 0
var capacity := 0
var guided := true
var cooldown := 0.0
var rounds: Array[Trail] = []
var projectile := Trail.tracer(0.46,false)
var vapor_paint := Vapor.material()
var max_range: float:
	get: return 600.0 if guided else 340.0
var label: String:
	get: return "GUIDED" if guided else "ROCKET"

func configure(aircraft: int, rack: int) -> void:
	guided = Campaign.AIRCRAFT[aircraft][5]
	capacity = (8 if guided else 12) + 4*rack
	ammunition = capacity
	var paint := projectile.material as ShaderMaterial
	paint.set_shader_parameter("hot",Color("#84fff1") if guided else Color("#ffac4a"))
	paint.set_shader_parameter("edge",Color("#2dbacc") if guided else Color("#f55414"))
	paint.set_shader_parameter("min_angle",0.0045)
	paint.set_shader_parameter("max_angle",0.014)

func replenish(amount: int) -> void:
	ammunition = mini(capacity,ammunition+amount)

# reach: fly at least this far, for a lock on a distant ground station.
func launch(pilot: Node3D, aim: Vector3, lock: Node3D, reach := 0.0) -> void:
	if ammunition <= 0 or cooldown > 0.0: return
	if guided and (not is_instance_valid(lock) or not lock.visible or pilot.position.distance_to(lock.position) > maxf(max_range,reach)): return
	var shot := Trail.new(projectile)
	shot.ribbon.scale.z = 5.4
	add_child(shot)
	var mount: Vector3 = pilot.visual.secondary_mount(-1.0 if ammunition % 2 == 0 else 1.0)
	shot.position = pilot.to_global(mount + Vector3.FORWARD*0.72)
	shot.basis = Basis(Quaternion(Vector3.FORWARD,shot.position.direction_to(aim)))
	var vapor := Vapor.new(shot,vapor_paint,1.5,0.39,1.05)
	vapor.tint = Color("#b6fffaad") if guided else Color("#ffe4b8b8")
	add_child(vapor)
	shot.set_meta("distance",0.0)
	shot.set_meta("range",maxf(max_range,reach))
	if guided: shot.set_meta("target",lock)
	rounds.append(shot)
	ammunition -= 1
	cooldown = 0.65 if guided else 0.38
	launched.emit()

func advance(dt: float, world: Node3D, enemies: Node3D) -> void:
	cooldown = maxf(0.0,cooldown-dt)
	var check_structure := world.has_method(&"hits_structure")
	for index in range(rounds.size()-1,-1,-1):
		var shot := rounds[index]
		var target: Node3D = shot.get_meta("target",null) if shot.has_meta("target") else null
		var direction := -shot.basis.z
		if is_instance_valid(target) and target.visible:
			direction = direction.lerp(shot.position.direction_to(target.position),1.0-exp(-dt*8)).normalized()
			shot.basis = Basis(Quaternion(Vector3.FORWARD,direction))
		var movement := dt*(235.0 if guided else 340.0)
		var remaining := float(shot.get_meta("range"))-float(shot.get_meta("distance"))
		movement = minf(movement,remaining)
		var steps := maxi(1,ceili(movement/0.7))
		var spent := movement >= remaining
		for step in steps:
			shot.position += direction*movement/steps
			var point := shot.position
			var blocked: bool = check_structure and world.hits_structure(point)
			if blocked or point.y <= maxf(0.1,world.height_at(point.x,point.z)) or enemies.hit(point,18 if guided else 12):
				spent = true
				break
		if spent:
			shot.queue_free()
			rounds.remove_at(index)
		else:
			shot.set_meta("distance",float(shot.get_meta("distance"))+movement)
