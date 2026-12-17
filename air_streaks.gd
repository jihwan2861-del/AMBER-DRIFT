extends RefCounted
## Specks of air the jet streams past. Each is a fixed point in the world, drawn on the HUD
## as a short streak along the way it slides across the screen, so speed reads from real
## parallax (near specks race by, far ones drift) instead of from a moving camera. They stay
## crisp over the blurred screen edges, where the eye judges speed.

const NEAR := 3.0       # metres ahead of the camera at which a speck has gone by
const FAR := 90.0       # farthest ahead a speck is placed
const CLEAR := 5.0      # no specks this close to the camera's line of travel
const REACH := 30.0     # farthest a speck sits from that line
const EXPOSURE := 0.11  # seconds of travel each streak shows
const LONGEST := 150.0  # longest streak, in HUD pixels
const SHORTEST := 4.0   # streaks shorter than this read as dust and are left out
const FADE_MS := 250.0  # fade-in after a speck is placed
const JET_CLEAR := 5.0  # metres around the jet kept free of streaks drawn behind it
var at := PackedVector3Array()
var born := PackedFloat64Array()
var pick := PackedFloat32Array()  # a speck shows once the speed's share of specks passes it

## Recycles the specks the jet has passed, then draws the share the speed calls for:
## most of them at cruise, all of them at the top of a ring's push, none when braking hard.
func draw(surface: Control, camera: Camera3D, pilot: Node3D, world: Node3D, travel: Vector3, rush: float, to_hud: Vector2, count: int, opacity: float) -> void:
	if travel == Vector3.ZERO or count <= 0: return
	var eye := camera.global_position
	var side := travel.cross(Vector3.UP)
	if side.length_squared() < 0.01: side = camera.global_basis.x
	side = side.normalized()
	var up := side.cross(travel).normalized()
	var now := float(Time.get_ticks_msec())
	if at.size() != count:
		at.resize(count)
		born.resize(count)
		pick.resize(count)
		for i in count: _place(i,eye,travel,side,up,15.0,world,now)
	var speed: float = pilot.speed
	var presence := smoothstep(0.7,1.0,speed/float(pilot.cruise_speed))
	var share := presence*(0.6+0.4*rush)
	var strength := opacity*(0.75+0.25*rush)
	# Streaks that would fall behind the jet are left out, so none cut across it.
	var jet := Vector2(-1,-1)
	var jet_depth := INF
	var jet_radius := 0.0
	var ahead := -camera.global_basis.z
	if pilot.visible and not camera.is_position_behind(pilot.position):
		jet_depth = (pilot.position-eye).dot(ahead)
		if jet_depth > 3.0:
			jet = camera.unproject_position(pilot.position)*to_hud
			var focal := camera.get_viewport().get_visible_rect().size.y*0.5/tan(deg_to_rad(camera.fov)*0.5)
			jet_radius = JET_CLEAR/jet_depth*focal*to_hud.y
	for i in count:
		var rel := at[i]-eye
		var along := rel.dot(travel)
		if along < NEAR or along > FAR+30.0 or (rel-travel*along).length_squared() > (REACH+12.0)*(REACH+12.0):
			# Passed specks return far ahead; ones lost in a turn may land anywhere ahead.
			_place(i,eye,travel,side,up,FAR*0.75 if along < NEAR else 15.0,world,now)
			continue
		if pick[i] > share: continue
		var trail := at[i]+travel*speed*EXPOSURE
		if camera.is_position_behind(at[i]) or camera.is_position_behind(trail): continue
		var head := camera.unproject_position(at[i])*to_hud
		if jet_radius > 0.0 and rel.dot(ahead) > jet_depth-2.0 and head.distance_to(jet) < jet_radius: continue
		var alpha := strength*smoothstep(FAR,FAR*0.7,along)*clampf((now-born[i])/FADE_MS,0.0,1.0)
		if alpha < 0.02: continue
		var tail := head+(camera.unproject_position(trail)*to_hud-head).limit_length(LONGEST)
		if tail.distance_squared_to(head) < SHORTEST*SHORTEST: continue
		var width := clampf(24.0/along,1.2,2.6)
		var middle := tail.lerp(head,0.45)
		surface.draw_line(tail,middle,Color(0.74,0.91,1.0,alpha*0.42),width*0.75)
		surface.draw_line(middle,head,Color(0.91,0.98,1.0,alpha),width)

# A spot ahead within the ring around the line of travel, above the ground or water.
func _place(i: int, eye: Vector3, travel: Vector3, side: Vector3, up: Vector3, nearest: float, world: Node3D, now: float) -> void:
	born[i] = now
	for attempt in 4:
		var angle := randf()*TAU
		var radius := sqrt(randf_range(CLEAR*CLEAR,REACH*REACH))
		var spot := eye+travel*randf_range(nearest,FAR)+(side*cos(angle)+up*sin(angle))*radius
		if spot.y > maxf(0.0,world.height_at(spot.x,spot.z))+2.0:
			at[i] = spot
			pick[i] = randf()
			return
	# Every try was underground: keep it out of sight until it is passed.
	at[i] = eye+travel*FAR
	pick[i] = 2.0
