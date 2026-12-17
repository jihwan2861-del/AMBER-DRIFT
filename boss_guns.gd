extends Node3D
# Its guns: the same streams of tracer as the jet's, in pairs, led to where the jet is going. They
# follow a change of course late, so a hard turn or climb slips them; flying straight on, or only wiggling, does not.
const GUN_WARNING := 0.6
const GUN_EVERY := 0.09
const GUN_FOLLOW := 1.2        # how fast they pick up the jet's new course, per second
const GUN_TRACK := 2.2         # and make up for where it has slipped to; on a steady course they are dead on
const GUNS_AHEAD := [Vector3(-14.5,1.0,-5.0),Vector3(14.5,1.0,-5.0),Vector3(-6.0,0.5,-14.0),Vector3(6.0,0.5,-14.0)]
const GUNS_ASTERN := [Vector3(-12.0,1.2,15.0),Vector3(12.0,1.2,15.0),Vector3(-19.0,1.5,8.0),Vector3(19.0,1.5,8.0)]

var arena
var boss: Node3D
var pilot: Node3D
var volley := 0                # pairs still to fire
var gun_wait := 0.0            # until the next pair
var gun_mounts: Array = []
var seen_at := Vector3.ZERO    # where the gunner takes the jet to be, and how fast it is going
var seen_velocity := Vector3.ZERO
var gun_lines: Array[MeshInstance3D] = []

func setup(owner_arena) -> void:
	arena = owner_arena
	boss = arena.boss
	pilot = arena.pilot
	for i in 4:
		var mount := Node3D.new()
		mount.hide()
		add_child(mount)
		var line: MeshInstance3D = arena._rod(0.11,arena._glow_paint(Color(arena.RED,0.7),10.0,30.0))
		mount.add_child(line)
		gun_lines.append(line)

func aim_guns(barrels: int) -> void:
	var local: Vector3 = boss.to_local(pilot.position)
	gun_mounts = (GUNS_AHEAD if local.z < 0.0 else GUNS_ASTERN).slice(0,barrels)
	seen_at = pilot.position
	seen_velocity = arena.jet_velocity
	for i in gun_lines.size(): gun_lines[i].get_parent().visible = i < barrels
	arena.audio.one_shot("warning_beep",-22,1.3)

# pairs: how many times two barrels fire. warning: how long the lines show first.
func open_fire(pairs: int, barrels: int, warning := GUN_WARNING) -> void:
	aim_guns(barrels)
	volley = pairs
	gun_wait = warning

func cease_fire() -> void:
	volley = 0
	for line in gun_lines: line.get_parent().hide()

# Where the jet will be when a round fired now gets there.
func _meeting_point() -> Vector3:
	var reach: float = boss.position.distance_to(seen_at)
	for i in 2: reach = boss.position.distance_to(seen_at+seen_velocity*(reach/arena.EnemyRounds.PATROL_SPEED))
	return seen_at+seen_velocity*(reach/arena.EnemyRounds.PATROL_SPEED)

func advance(dt: float) -> void:
	if not gun_lines[0].get_parent().visible and volley <= 0: return
	seen_velocity = seen_velocity.lerp(arena.jet_velocity,1.0-exp(-dt*GUN_FOLLOW))
	seen_at = (seen_at+seen_velocity*dt).lerp(pilot.position,1.0-exp(-dt*GUN_TRACK))
	var meet := _meeting_point()
	for i in gun_mounts.size():
		var mount: Node3D = gun_lines[i].get_parent()
		mount.position = boss.transform*gun_mounts[i]
		var way := meet-mount.position
		if way.length_squared() > 1.0: mount.basis = Basis.looking_at(way.normalized(),Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.FORWARD)
	if volley <= 0: return
	gun_wait -= dt
	if gun_wait > 0.0: return
	for line in gun_lines: line.get_parent().hide()
	gun_wait += GUN_EVERY
	volley -= 1
	# With four barrels the pairs take turns.
	var first := 2*(volley%floori(gun_mounts.size()/2.0))
	for i in [first,first+1]: fire_tracer(boss.transform*gun_mounts[i],meet)

func fire_tracer(from: Vector3, to: Vector3) -> void:
	var way := from.direction_to(to+Vector3(randfn(0.0,0.8),randfn(0.0,0.6),randfn(0.0,0.8)))
	arena.fleet.rounds.muzzle_flash(from,2)
	arena.fleet.rounds.fire_patrol(from,way,1)
