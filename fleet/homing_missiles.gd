extends Node3D

# Homing missiles fired by missile carriers and the flagship. They chase the jet with a
# limited turn rate and a seeker cone: a hard turn makes them overshoot, a boost outruns
# them, and a burst of gunfire knocks them down.

signal launched(at: Vector3)
signal exploded(at: Vector3)   # hit something or was shot down: a small blast
signal fizzled(at: Vector3)    # burned out or lost the jet: a puff

const Trail := preload("res://cannon_trail.gd")
const Vapor := preload("res://vapor_trail.gd")

const TOP_SPEED := 89.0        # the jet cruises at 60 and boosts to about 99
const SPOOL_TIME := 0.7        # seconds from launch speed to top speed
const TURN_RATE := 1.0         # rad/s: an early turn away drags it out, a late break beats it
const SEEKER_CONE := 72.0      # degrees off the nose before it loses the jet
const LIFE := 6.0
const ARM_TIME := 0.35         # no fuse right after launch
const FUSE := 3.0              # proximity fuse radius
const HIT_RADIUS := 2.0        # gun rounds this close knock it down
const SMOKE_LIFE := 1.4
const RING_SIZE := 1.8         # a ring's missiles are bigger, with coloured smoke, to read as one
const RING_SMOKE := Color("#ff8f6b")

class Missile extends Node3D:
	var speed := 0.0
	var age := 0.0
	var tracking := true
	var velocity := Vector3.ZERO
	var smoke: Vapor
	var flame: MeshInstance3D
	var life := LIFE
	# A missile of a closing ring first swings out to a place around the jet (surround).
	var hold := 0.0
	var hold_time := 1.0
	var start := Vector3.ZERO
	var post := Vector3.ZERO
	var anchor := Vector3.ZERO
	var drift := Vector3.ZERO

var missiles: Array[Missile] = []
var turn_rate := TURN_RATE # tunable per run (tests sweep it)
var seeker_cone := SEEKER_CONE
var last_hit_from := Vector3.ZERO
var body := BoxMesh.new()
var nose := BoxMesh.new()
var fin_flat := BoxMesh.new()
var fin_tall := BoxMesh.new()
var flame_quad := Trail.tracer(0.32,true)
var vapor_paint := Vapor.material()

func _ready() -> void:
	body.size = Vector3(0.34,0.34,2.2)
	body.material = _paint(Color("#f2efe6"))
	nose.size = Vector3(0.28,0.28,0.5)
	nose.material = _paint(Color("#e0402c"))
	fin_flat.size = Vector3(1.0,0.07,0.45)
	fin_flat.material = _paint(Color("#5d616b"))
	fin_tall.size = Vector3(0.07,1.0,0.45)
	fin_tall.material = fin_flat.material
	var glow := flame_quad.material as ShaderMaterial
	glow.set_shader_parameter("hot",Color("#ff9c32"))
	glow.set_shader_parameter("edge",Color("#e73717"))
	flame_quad.custom_aabb = AABB(Vector3(-1,-1,-0.1),Vector3(2,2,1.2))

func _paint(tint: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = tint
	return paint

func _soft_dot() -> ImageTexture:
	var image := Image.create(12,12,false,Image.FORMAT_RGBA8)
	for y in 12:
		for x in 12:
			var d := Vector2(x-5.5,y-5.5).length()/6.0
			image.set_pixel(x,y,Color(1,1,1,clampf(1.0-d*d*1.4,0.0,1.0)))
	return ImageTexture.create_from_image(image)

func _part(missile: Missile, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.layers = 2
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = at
	missile.add_child(part)
	return part

func launch(at: Vector3, direction: Vector3, speed := 42.0) -> Missile:
	var missile := Missile.new()
	add_child(missile)
	missile.position = at
	missile.basis = face(direction.normalized())
	missile.speed = speed
	missile.velocity = direction.normalized()*speed
	_part(missile,body,Vector3.ZERO)
	_part(missile,nose,Vector3(0,0,-1.3))
	_part(missile,fin_flat,Vector3(0,0,0.9))
	_part(missile,fin_tall,Vector3(0,0,0.9))
	missile.flame = _part(missile,flame_quad,Vector3(0,0,1.45))
	missile.flame.scale.z = 3.8
	missile.smoke = Vapor.new(missile,vapor_paint,1.4,SMOKE_LIFE,1.85)
	missile.smoke.tint = Color("#ffe1bf")
	add_child(missile.smoke)
	missiles.append(missile)
	launched.emit(at)
	return missile

# One missile of a ring that opens around the jet, hangs abreast of it, then closes in from all
# sides at once. post is its place around anchor, a point that flies on at drift: the course the
# jet was on at launch. From there it homes like any other, for burn seconds.
func surround(at: Vector3, post: Vector3, anchor: Vector3, drift: Vector3, hold: float, burn: float) -> void:
	var missile := launch(at,at.direction_to(anchor+post*1.6),42.0)
	missile.start = at-anchor
	missile.post = post
	missile.anchor = anchor
	missile.drift = drift
	missile.hold = hold
	missile.hold_time = hold
	missile.life = hold+burn
	missile.scale = Vector3.ONE*RING_SIZE
	missile.smoke.tint = RING_SMOKE

# Opens out ahead of the jet, in plain sight, then sweeps back to its place beside it.
func _take_post(missile: Missile, dt: float) -> void:
	var before := missile.position
	missile.hold = maxf(0.0,missile.hold-dt)
	missile.anchor += missile.drift*dt
	var t := 1.0-missile.hold/missile.hold_time
	var bend := missile.post*1.05+missile.start*0.75
	missile.position = missile.anchor+missile.start*(1.0-t)*(1.0-t)+bend*2.0*t*(1.0-t)+missile.post*t*t
	missile.velocity = (missile.position-before)/maxf(dt,0.0001)

func tracking_count() -> int:
	var total := 0
	for missile in missiles:
		if missile.tracking: total += 1
	return total

# Moves every missile; true when one reached the jet this frame.
func advance(dt: float, pilot: Node3D, world: Node3D) -> bool:
	var contact := false
	var pilot_velocity := -pilot.basis.z*float(pilot.get("speed"))
	pilot_velocity += Vector3.RIGHT.rotated(Vector3.UP,float(pilot.get("heading")))*float(pilot.get("lateral_speed"))
	for i in range(missiles.size()-1,-1,-1):
		var missile := missiles[i]
		missile.age += dt
		if missile.hold > 0.0:
			_take_post(missile,dt)
			# Turning its nose on the jet as it goes: all of them point inward before they close.
			missile.basis = face(missile.position.direction_to(pilot.position+pilot_velocity*0.5)).scaled(Vector3.ONE*RING_SIZE)
			missile.speed = 42.0
			continue
		missile.speed = move_toward(missile.speed,TOP_SPEED,TOP_SPEED/SPOOL_TIME*dt)
		var heading := -missile.basis.z.normalized()
		var size := missile.scale.x
		if missile.tracking:
			var offset := pilot.position-missile.position
			var lead := pilot.position+pilot_velocity*clampf(offset.length()/maxf(1.0,missile.speed),0.0,1.5)*0.6
			var wanted := missile.position.direction_to(lead)
			if missile.age > ARM_TIME and rad_to_deg(heading.angle_to(offset.normalized())) > seeker_cone:
				missile.tracking = false
			else:
				heading = turn_toward(heading,wanted,turn_rate*dt)
		var previous := missile.position
		missile.velocity = heading*missile.speed
		missile.position += missile.velocity*dt
		missile.basis = face(heading).scaled(Vector3.ONE*size)
		missile.flame.scale.z = 3.8 + 0.32 * sin(missile.age * 26.0)
		var closest := Geometry3D.get_closest_point_to_segment(pilot.position,previous,missile.position)
		var reached := missile.age > ARM_TIME and closest.distance_to(pilot.position) < FUSE
		var grounded := missile.position.y <= maxf(0.1,world.height_at(missile.position.x,missile.position.z))
		if world.has_method(&"hits_structure") and world.hits_structure(missile.position):
			_remove(i,true)
			continue
		if reached:
			last_hit_from = missile.basis.z.normalized()
			contact = true
		if reached or grounded: _remove(i,true)
		elif missile.age >= missile.life: _remove(i,false)
	return contact

# Gun rounds and blasts: true when a missile was knocked down at this point.
func hit(point: Vector3) -> bool:
	for i in missiles.size():
		if missiles[i].position.distance_squared_to(point) <= HIT_RADIUS*HIT_RADIUS:
			_remove(i,true)
			return true
	return false

func blast(center: Vector3, radius: float) -> void:
	for i in range(missiles.size()-1,-1,-1):
		if missiles[i].position.distance_squared_to(center) <= radius*radius: _remove(i,true)

func beam(origin: Vector3, direction: Vector3, length: float, radius: float) -> void:
	for i in range(missiles.size()-1,-1,-1):
		var along := clampf((missiles[i].position-origin).dot(direction),0.0,length)
		if missiles[i].position.distance_to(origin+direction*along) <= radius+HIT_RADIUS: _remove(i,true)

func clear() -> void:
	for i in range(missiles.size()-1,-1,-1): _remove(i,false)

func _remove(index: int, burst: bool) -> void:
	var missile := missiles[index]
	missiles.remove_at(index)
	if burst: exploded.emit(missile.position)
	else: fizzled.emit(missile.position)
	missile.queue_free()

static func face(heading: Vector3) -> Basis:
	return Basis.looking_at(heading,Vector3.UP if absf(heading.y) < 0.98 else Vector3.FORWARD)

# Rotates a unit vector toward another by at most max_angle radians.
static func turn_toward(from: Vector3, to: Vector3, max_angle: float) -> Vector3:
	var angle := from.angle_to(to)
	if angle <= max_angle or angle < 0.0001: return to
	var axis := from.cross(to)
	if axis.length_squared() < 0.000001: axis = Vector3.UP if absf(from.y) < 0.9 else Vector3.RIGHT
	return from.rotated(axis.normalized(),max_angle).normalized()
