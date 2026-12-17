extends Node3D

signal impact(at: Vector3, heavy: bool, destroyed: bool, boss: bool)
signal patrol_lock_started
# A new endless wave's first fighter has appeared. zone: front/rear/flank, side: -1 left, 1 right, 0 centre.
signal wave_incoming(zone: String, side: int)
signal flagship_arrived
signal flagship_left(destroyed: bool)
# Credits earned on top of the 10 CR per kill (flagship, wave wipes, survival milestones).
signal bonus_awarded(reason: String, credits: int)
signal player_hit(at: Vector3, from: Vector3) # from: unit direction the hit came from
signal flagship_phase(phase: int)    # the flagship crossed into phase 2 or 3
signal escorts_launched              # the flagship sent out kamikaze escorts
signal missile_warning(carrier: Node3D) # a missile carrier started its launch wind-up

@export_range(1, 12) var count := 9
const Flagship := preload("res://fleet/flagship.gd")
const EnemyRounds := preload("res://fleet/enemy_rounds.gd")
const HomingMissiles := preload("res://fleet/homing_missiles.gd")
var flagship: Flagship
var rounds: EnemyRounds
var missiles: HomingMissiles
var pilot_ref: Node3D # the jet, for blasts that happen outside advance()
var kamikaze_turn := KAMIKAZE_TURN # tunable per run (tests sweep it)
var free_flight := false
var introductory_patrol := false
const INTRO_PATROL_DELAY := 6.0
const FIRST_WAVE_DELAY := 2.0

# --- Endless waves: tune the difficulty curve here ---
const TIER_SECONDS := 40.0         # one difficulty tier every 40 s
const WAVE_STAGGER := 0.45         # seconds between members of one wave
const KILL_BREATHER := 1.5         # minimum pause before a new wave after a kill
func _active_cap(tier: int) -> int:  # enemies allowed at once: 1, 2, 3 ... up to the pool (9)
	return mini(drones.size(),1+tier)
func _tier() -> int:
	return floori(patrol_elapsed/(GENTLE_TIER_SECONDS if gentle else TIER_SECONDS))

# --- Gentle start: endless flight and training only, the missions keep their own pace ---
const GENTLE_TIER_SECONDS := 50.0
const EASE_SECONDS := 120.0        # fighters grow from their weakest to full strength over this
var gentle := false
func _ease() -> float:               # 1 at take-off, 0 once the fighters are at full strength
	return 1.0-smoothstep(0.0,EASE_SECONDS,patrol_elapsed) if gentle else 0.0
# [at take-off, at full strength, missions]
func _eased(levels: Array) -> float:
	return lerpf(levels[1],levels[0],_ease()) if gentle else float(levels[2])
const CHASE_EXTRA := [17.0,24.0,29.0]  # m/s a chasing fighter can gain on the jet
const CHASE_LIMIT := [1.2,1.45,9.0]    # of cruise speed; a boost (1.65) outruns it
const PASS_EXTRA := [26.0,33.0,39.0]   # m/s above cruise while it flies past and ahead
const TURN_LIMIT := [1.35,1.6,1.75]   # rad/s
const LOCK_SLOWER := [1.3,1.1,1.0]    # times the usual time to lock on
const LOCK_CONE := [14.0,15.5,16.0]    # degrees off its nose to start a lock, 5 more to hold it
const REST := [1.4,1.1,1.0]           # times the usual pause between attacks
const TELL := [0.45,0.3,0.0]           # seconds from the aim being set to the first round
const TOUGHNESS := [0.7,1.0,1.0]       # share of the usual hit points
const ORBIT_LIMIT := [0.8*PI,PI,1.5*PI] # how far the jet turns with a fighter on its wing before that fighter gives up and flies out ahead
func _wave_size(tier: int) -> int:   # fighters per wave
	return 1 if tier < 2 else (2 if tier < 5 else 3)
func _wave_rest(tier: int) -> float: # pause after a wave has fully arrived
	return maxf(2.5,7.0-0.6*tier)
func _kind_weights(tier: int) -> Array: # chance of scout / raider / heavy / kamikaze / missile carrier
	var raider := clampf((tier-1)*0.1,0.0,0.3)
	var heavy := clampf((tier-2)*0.08,0.0,0.25)
	var kamikaze := 0.0 if tier < KAMIKAZE_TIER else clampf(0.12+(tier-KAMIKAZE_TIER)*0.04,0.0,0.22)
	var launcher := 0.0 if tier < LAUNCHER_TIER else clampf(0.1+(tier-LAUNCHER_TIER)*0.03,0.0,0.16)
	return [maxf(0.15,1.0-raider-heavy-kamikaze-launcher),raider,heavy,kamikaze,launcher]
func _kind_cap(kind: int, tier: int) -> int: # at most this many of a kind in the air at once
	if kind == Kind.KAMIKAZE: return 2 if tier < 6 else 3
	if kind == Kind.LAUNCHER: return 1 if tier < 7 else 2
	return 99

# Spawn ring around the player, measured from straight behind them.
# The camera sees roughly 47 degrees either side of the nose, so flanks start well outside it.
# Front waves start inside the fog (it begins near 410 m), so they fade in instead of popping.
const FRONT_CHANCE := 0.2
const FRONT_ARC := 0.35             # +-20 degrees around the nose
const FRONT_DISTANCE := Vector2(560.0,610.0)
const REAR_CHANCE := 0.48           # flanks take the rest (32%)
const LOST_DISTANCE := 760.0        # beyond this a fighter is brought back on a new bearing
const REAR_ARC := 0.9               # +-52 degrees around the tail
const FLANK_ARC := Vector2(1.2,1.9) # 69..109 degrees off the tail, either side
const REAR_DISTANCE := Vector2(230.0,290.0)
const FLANK_DISTANCE := Vector2(260.0,320.0)
const INTRO_DISTANCE := 140.0
const WAVE_SPACING := Vector2(20.0,16.0) # V formation: lateral gap, trailing gap

enum Kind { SCOUT, RAIDER, HEAVY, KAMIKAZE, LAUNCHER }
# Same order as Kind. Tripo exports use different local forward axes.
const HULLS := [
	preload("res://fleet/models/scout.glb"),
	preload("res://fleet/models/raider.glb"),
	preload("res://fleet/models/heavy.glb"),
	preload("res://fleet/models/kamikaze.glb"),
	preload("res://fleet/models/launcher.glb"),
]
const HULL_FORWARD := [
	Vector3(-0.25,1,0), Vector3(1,-0.16,0), Vector3.UP, Vector3.RIGHT, Vector3.RIGHT,
]
# Local proportions before the existing gameplay scale is applied.
const HULL_FIT := [
	Vector3(1.55,0.65,7.4), Vector3(1.25,0.65,7.4), Vector3(0.55,0.35,6.8),
	Vector3(1.25,0.65,6.8), Vector3(1.25,0.65,7.4),
]
const HEAVY_WING := preload("res://fleet/heavy_wing.gd")
var heavy_wing_mesh: ArrayMesh
# Where each kind trails vapour: the widest point of its wing, on the right.
const KIND_TIP := [
	Vector3(2.46,-0.21,2.32), Vector3(3.32,-0.35,0.4), Vector3(4.9,0.0,2.25),
	Vector3(3.44,-0.33,1.09), Vector3(3.63,-0.54,-0.23),
]
const KIND_SCALE := [1.0,1.0,1.32,0.82,1.5]
const KIND_LOCK_TIME := [1.0,0.85,1.15,1.0,1.0] # raiders lock faster, heavies slower
const KIND_SPEED := [0.0,9.0,-6.0,0.0,0.0]      # m/s added while chasing or circling
const KIND_TURN := [1.0,1.3,0.8,1.0,1.0]         # turn-rate multiplier
const KIND_NAME := ["정찰기","돌격기","중형기","자폭기","미사일기"]

# --- Kamikaze: rams the jet and blows up; shooting it sets off a chain blast ---
const KAMIKAZE_TIER := 2             # appears from 1:20
const KAMIKAZE_HP := 2
const KAMIKAZE_SPEED := 85.0         # faster than cruise (60), slower than a boost (~99)
const KAMIKAZE_TURN := 0.85          # rad/s while hunting
const KAMIKAZE_COMMIT := 55.0        # inside this it locks its line and lunges: dodge it then
const KAMIKAZE_DASH := 103.0         # lunge speed
const KAMIKAZE_TRIGGER := 6.0        # passing this close lights the fuse
const KAMIKAZE_FUSE := 0.12
const KAMIKAZE_BLAST := 8.0          # the jet inside this radius takes a hit
const KAMIKAZE_LIFE := 16.0          # it detonates on its own after this long
const CHAIN_RADIUS := 18.0           # a shot-down kamikaze damages fighters this close
const CHAIN_DAMAGE := 8
const CHAIN_BONUS := 5               # credits per fighter caught in the blast

# --- Missile carrier: holds off the jet's flank and fires homing missiles ---
const LAUNCHER_TIER := 3             # appears from 2:00
const LAUNCHER_HP := 11
const LAUNCHER_STANDOFF := 190.0
const LAUNCHER_SPEED := 0.86         # share of the jet's cruise speed, so the jet can run it down
const LAUNCHER_TURN := 0.65
const LAUNCHER_CHARGE := 1.1         # glowing wind-up before a launch
const LAUNCHER_RANGE := Vector2(80.0,380.0)
const LAUNCHER_FIRST := 3.5
const MISSILE_CAP := 3               # carrier missiles in the air at once
const ESCORT_CAP := 3                # flagship escorts alive at once
const BOSS_MISSILE_CAP := 6
const HEAVY_SPREAD := 0.085              # heavies add two side rounds to every shot of the burst

# --- Flagship event ---
const FLAGSHIP_FIRST := 180.0       # first flagship at 3:00
const FLAGSHIP_INTERVAL := 210.0    # next one 3:30 after the previous one is gone
const FLAGSHIP_STAY := 75.0         # it leaves if not sunk by then
const FLAGSHIP_DISTANCE := 560.0    # appears ahead, out of the fog
const FLAGSHIP_HP := 240
const FLAGSHIP_BONUS := 60
var flagship_timer := FLAGSHIP_FIRST
var flagship_stay := 0.0
var flagships_sunk := 0
# The boss above the clouds (boss_arena.gd) takes over the sky while it runs: waves hold, and
# the gun's hits go to it.
var suspended := false
var escorting := false # but fighters the boss called in still fly and fire
var objectives: Array[Node3D] = []

# --- Bonuses ---
const WAVE_WIPE_BONUS := 5           # per fighter, for downing a whole wave of 2+ quickly
const WAVE_WIPE_WINDOW := 12.0       # seconds from the wave's first fighter appearing
const MILESTONE_SECONDS := 120.0     # every 2 minutes survived
const MILESTONE_BONUS := 25
var bonus_credits := 0
var next_milestone := MILESTONE_SECONDS
var wave_alive := {}                 # wave number -> [members alive, size, first seen run_time]
var run_time := 0.0                  # real seconds in the sortie (wave timers pause for the flagship)
var rng := RandomNumberGenerator.new()
var wave_queue: Array[int] = []
var wave_member := 0
var wave_bearing := 0.0
var wave_distance := 0.0
var wave_height := 0.0
var wave_stagger := 0.0
var waves_launched := 0
var wave_zone := "rear"
var wave_side := 0
var kind_templates: Array[MeshInstance3D] = []

const LOCK_DISTANCE := 160.0
const BURST_INTERVAL := 0.11
const BURST_PATTERN := [0.0,-0.014,0.014]
const CLOSE_ORBIT := 200.0
var break_orbits := false
var patrol_elapsed := 0.0
var next_entry := 0
var entry_delay := 0.0
var failed := false # kept for the HUD/audio end checks; endless runs end only through hull
var deployed := false
var remaining := 0
var boss_started := false
var cleared := false
const HIT_GRACE := 1.5
const CRITICAL_GRACE := 2.0
var max_hull := 3
var hull := 3
var grace := 0.0
var fire_spacing := 0.0
@export_range(1,40) var scout_health := 7
@export_range(1,60) var heavy_health := 13
var attacker: Drone
var lock_progress := 0.0
var fire_tell := 0.0 # seconds until the burst that is already aimed
var burst_flash := 0.0
var dodge_flash := 0.0
var burst_index := 0
var burst_delay := 0.0
var burst_direction := Vector3.FORWARD
var defeated := 0
var kills_by_kind := [0,0,0,0,0]
var bonus_log := {} # report label -> [count, credits]
var hit_flash := 0.0
var contact_flash := 0.0
var drones: Array[Drone] = []
var shards: Array[MeshInstance3D] = []

class Drone extends Node3D:
	var kind := 0
	var wave := -1
	var model := MeshInstance3D.new()
	var wings := MeshInstance3D.new()
	var max_hp := 1
	var hp := 0
	var fire_delay := 0.0
	var flash := 0.0
	var patrol_center := Vector3.ZERO
	var patrol_side := 1.0
	var velocity := Vector3.ZERO
	var pace := 0.0       # speed along the nose, its yaw rate and its climb: each takes time to change
	var yaw_rate := 0.0
	var rise := 0.0
	var slot := 0
	var forward := Vector3.FORWARD
	var orbit_turn := 0.0
	var passing := false
	var pass_heading := 0.0
	var extension := 0.0
	var paint: StandardMaterial3D
	var timer := 0.0      # kamikaze: seconds into its run
	var lunging := false  # kamikaze: committed to a straight ram
	var fuse := 0.0       # kamikaze: counting down to the blast
	var charge := 0.0     # missile carrier: launch wind-up left
	var glow := MeshInstance3D.new()   # kamikaze warhead light
	var glow_paint := StandardMaterial3D.new()
	var exhaust: MeshInstance3D

# Made here, not with the variables: training swaps this script for its own on the same node, and
# nodes made by the replaced script would be left without a parent and crash the game as it closes.
func _enter_tree() -> void:
	if flagship: return
	flagship = Flagship.new()
	rounds = EnemyRounds.new()
	missiles = HomingMissiles.new()

func _ready() -> void:
	add_child(rounds)
	add_child(missiles)
	add_child(flagship)
	flagship.fired.connect(rounds.fire)
	flagship.phase_changed.connect(_on_flagship_phase)
	flagship.escorts.connect(_launch_escorts)
	flagship.salvo.connect(_boss_salvo)
	flagship.barrage.connect(_boss_barrage)
	missiles.exploded.connect(func(at: Vector3): impact.emit(at,false,true,false))
	rng.randomize()
	# Share the mesh and texture across the pool. Only the tint is per drone.
	heavy_wing_mesh = HEAVY_WING.build()
	for kind in HULLS.size():
		var scene: Node = HULLS[kind].instantiate()
		var hull := scene.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		hull.owner = null
		hull.reparent(self,false)
		scene.free()
		hull.hide()
		var up := Vector3.RIGHT if kind in [Kind.SCOUT,Kind.HEAVY] else Vector3.UP
		var facing := Basis.looking_at(HULL_FORWARD[kind],up).inverse()
		var bounds := Transform3D(facing,Vector3.ZERO)*hull.get_aabb()
		var fit: Vector3 = HULL_FIT[kind]
		var scale_by := Vector3(fit.x,fit.y,1.0)*fit.z/bounds.size.z
		hull.transform = Transform3D(facing.scaled(scale_by),-bounds.get_center()*scale_by)
		kind_templates.append(hull)
	reserve_drones(count)

func reserve_drones(limit: int) -> void:
	for i in range(drones.size(),limit):
		var drone := Drone.new()
		drone.slot = i
		add_child(drone)
		drones.append(drone)
		_build_drone(drone)
		_apply_kind(drone,Kind.SCOUT)
		drone.hide()

func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	piece.mesh = box
	piece.layers = 2
	piece.position = at
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = color
	piece.material_override = paint
	parent.add_child(piece)
	return piece

func _build_drone(drone: Drone) -> void:
	drone.model.layers = 2
	drone.add_child(drone.model)
	drone.wings.layers = 2
	drone.wings.mesh = heavy_wing_mesh
	drone.add_child(drone.wings)
	# A soft red light over the kamikaze's warhead (alpha-blended so it stays red against the sky).
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*2.5
	drone.glow_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drone.glow_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drone.glow_paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drone.glow_paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	drone.glow_paint.albedo_texture = missiles._soft_dot()
	quad.material = drone.glow_paint
	drone.glow.mesh = quad
	drone.glow.layers = 2
	drone.glow.position = Vector3(0,0.6,-0.35)
	drone.add_child(drone.glow)
	var trail := preload("res://cannon_trail.gd")
	drone.exhaust = trail.attach(drone.model,trail.build(0.55,Color("#ff6a3ad0"),Color("#ff2a1a00")))
	drone.exhaust.reparent(drone,false)
	drone.exhaust.position = Vector3(0,0.3,2.2)
	drone.exhaust.scale = Vector3(1,1,7)

func _apply_kind(drone: Drone, kind: int) -> void:
	var template := kind_templates[kind]
	drone.kind = kind
	drone.model.mesh = template.mesh
	drone.model.transform = template.transform
	if drone.paint == null:
		drone.paint = StandardMaterial3D.new()
		drone.paint.metallic = 0.12
		drone.paint.roughness = 0.49
		drone.model.material_override = drone.paint
	drone.paint.albedo_texture = template.get_active_material(0).albedo_texture
	drone.paint.albedo_color = Color.WHITE
	drone.scale = Vector3.ONE*KIND_SCALE[kind]
	var trails := get_node_or_null("../Trails")
	if trails: trails.follow(drone,[KIND_TIP[kind]*Vector3(-1,1,1),KIND_TIP[kind]],0.34,0.28)
	drone.glow.visible = kind == Kind.KAMIKAZE
	drone.wings.visible = kind == Kind.HEAVY
	drone.exhaust.visible = kind == Kind.KAMIKAZE

func _roll_kind(tier: int) -> int:
	var weights := _kind_weights(tier)
	var total := 0.0
	for weight: float in weights: total += weight
	var roll := rng.randf()*total
	var kind := 0
	while kind < weights.size()-1 and roll >= weights[kind]:
		roll -= weights[kind]
		kind += 1
	# Kamikazes and carriers are capped; past the cap the slot becomes a scout.
	if _alive(kind)+wave_queue.count(kind) >= _kind_cap(kind,tier): return Kind.SCOUT
	return kind

func _alive(kind: int) -> int:
	var total := 0
	for drone in drones:
		if drone.visible and drone.kind == kind: total += 1
	return total

static func is_gunner(kind: int) -> bool: # fighters that lock on and fire bursts
	return kind <= Kind.HEAVY

func _kind_health(kind: int) -> int:
	if kind == Kind.KAMIKAZE: return KAMIKAZE_HP
	if kind == Kind.LAUNCHER: return LAUNCHER_HP
	var base := heavy_health if kind == Kind.HEAVY else (scout_health-2 if kind == Kind.RAIDER else scout_health)
	return maxi(1,roundi(base*_eased(TOUGHNESS)))

# Places a free-flight fighter on the wave's bearing, in a V around the wave's lead.
func _place_in_wave(drone: Drone, member: int, pilot: Node3D, world: Node3D) -> void:
	var facing := Basis(Vector3.UP,pilot.heading)
	var out := facing.z.rotated(Vector3.UP,wave_bearing)
	var side := out.cross(Vector3.UP).normalized()
	var lateral: float = [0.0,-1.0,1.0][member % 3]
	var trail := ceilf(member/2.0)
	drone.position = pilot.position + out*(wave_distance+trail*WAVE_SPACING.y) + side*lateral*WAVE_SPACING.x
	var floor_y: float = world.height_at(drone.position.x,drone.position.z)+10.0
	drone.position.y = clampf(pilot.position.y+wave_height,floor_y,maxf(floor_y,pilot.ceiling-10.0))
	drone.patrol_side = (1.0 if rng.randf() < 0.5 else -1.0) if lateral == 0.0 else lateral

# ahead: the wave carries a kamikaze, so it comes from the front or a flank where it can be seen.
func _pick_wave_bearing(pilot: Node3D, ahead := false) -> void:
	wave_height = rng.randf_range(-8.0,22.0)
	if introductory_patrol and waves_launched == 0:
		wave_bearing = 0.0
		wave_distance = INTRO_DISTANCE
		wave_height = 4.0
		wave_zone = "rear"
		wave_side = 0
		return
	var roll := rng.randf()
	if ahead: roll = rng.randf_range(0.0,FRONT_CHANCE) if rng.randf() < 0.5 else 0.999 # front or flank
	if roll < FRONT_CHANCE:
		# Far ahead, inside the haze: they grow out of the fog and come at the player head-on.
		wave_bearing = PI + rng.randf_range(-FRONT_ARC,FRONT_ARC)
		wave_distance = rng.randf_range(FRONT_DISTANCE.x,FRONT_DISTANCE.y)
		wave_zone = "front"
	elif roll < FRONT_CHANCE+REAR_CHANCE:
		wave_bearing = rng.randf_range(-REAR_ARC,REAR_ARC)
		wave_distance = rng.randf_range(REAR_DISTANCE.x,REAR_DISTANCE.y)
		wave_zone = "rear"
	else:
		wave_bearing = rng.randf_range(FLANK_ARC.x,FLANK_ARC.y)*(1.0 if rng.randf() < 0.5 else -1.0)
		wave_distance = rng.randf_range(FLANK_DISTANCE.x,FLANK_DISTANCE.y)
		wave_zone = "flank"
	# Bearing is measured from the tail; rotating the tail vector by a positive angle swings it to the right.
	var lateral := sin(wave_bearing)
	wave_side = 0 if absf(lateral) < 0.26 else (1 if lateral > 0.0 else -1)

func _spawn(drone: Drone, pilot: Node3D, world: Node3D) -> void:
	_place_in_wave(drone,wave_member,pilot,world)
	_activate(drone,pilot)

func _activate(drone: Drone, pilot: Node3D) -> void:
	# Enter already pointed at the player so nobody idles off-screen.
	var to_pilot := pilot.position - drone.position
	var heading := atan2(-to_pilot.x,-to_pilot.z)
	drone.patrol_center = drone.position
	drone.fire_delay = 2.0 + drone.slot*0.35
	drone.forward = Vector3.FORWARD.rotated(Vector3.UP,heading)
	drone.passing = false
	drone.orbit_turn = 0.0
	drone.rotation = Vector3(0,heading,0)
	drone.velocity = Vector3.ZERO
	drone.pace = pilot.cruise_speed
	drone.yaw_rate = 0.0
	drone.rise = 0.0
	drone.max_hp = _kind_health(drone.kind)
	drone.hp = drone.max_hp
	drone.flash = 0.0
	drone.timer = 0.0
	drone.fuse = 0.0
	drone.lunging = false
	drone.charge = 0.0
	if drone.kind == Kind.LAUNCHER: drone.fire_delay = LAUNCHER_FIRST
	drone.show()

func advance(dt: float, pilot: Node3D, world: Node3D) -> void:
	hit_flash = maxf(0,hit_flash-dt)
	contact_flash = maxf(0,contact_flash-dt)
	grace = maxf(0,grace-dt)
	fire_spacing = maxf(0,fire_spacing-dt)
	dodge_flash = maxf(0.0,dodge_flash-dt)
	burst_flash = maxf(0.0,burst_flash-dt)
	for i in range(shards.size()-1,-1,-1):
		var shard := shards[i]
		shard.position += shard.basis.z*dt*12.0
		shard.scale *= exp(-dt*5.0)
		if shard.scale.x < 0.07:
			shard.queue_free()
			shards.remove_at(i)

	if suspended:
		if escorting: _advance_escorts(dt,pilot,world)
		return
	if cleared or failed or hull == 0: return
	pilot_ref = pilot
	run_time += dt
	_advance_flagship(dt,pilot,world)
	if not boss_started: _advance_formation(dt,pilot,world)
	if run_time >= next_milestone:
		_award("생존 %d분 돌파" % roundi(next_milestone/60.0),MILESTONE_BONUS)
		next_milestone += MILESTONE_SECONDS
	if rounds.advance(dt,pilot,world):
		_damage_player(pilot,rounds.last_hit_from)
		if hull == 0: return
	if missiles.advance(dt,pilot,world):
		_damage_player(pilot,missiles.last_hit_from)
		if hull == 0: return
	_advance_fighters(dt,pilot,world)

# Boss escorts: the arena flies the missiles and runs the fight, so only fighters and their rounds.
func _advance_escorts(dt: float, pilot: Node3D, world: Node3D) -> void:
	if cleared or failed or hull == 0: return
	pilot_ref = pilot
	run_time += dt
	if rounds.advance(dt,pilot,world):
		_damage_player(pilot,rounds.last_hit_from)
		if hull == 0: return
	_advance_fighters(dt,pilot,world)

func _advance_fighters(dt: float, pilot: Node3D, world: Node3D) -> void:
	for drone in drones:
		if not drone.visible: continue
		drone.flash = maxf(0,drone.flash-dt)
		drone.paint.albedo_color = Color(2.5,2.5,2.5) if drone.flash > 0 else Color.WHITE
		if drone == attacker and lock_progress > 0.0: drone.paint.albedo_color = Color(2,0.55,0.28)
		if drone.charge > 0.0 and drone.flash <= 0.0 and fmod(run_time*9.0,1.0) < 0.5: drone.paint.albedo_color = Color(2.2,1.6,0.7)
		var delta_pos: Vector3 = pilot.position - drone.position
		var distance := delta_pos.length()
		if distance > LOST_DISTANCE:
			# Lost the player: bring it back alone on a fresh bearing, same kind.
			if drone == attacker: _finish_attack(false)
			var saved := [wave_bearing,wave_distance,wave_height,wave_member]
			_pick_wave_bearing(pilot,drone.kind == Kind.KAMIKAZE)
			wave_member = 0
			_leave_wave(drone,false)
			_spawn(drone,pilot,world)
			wave_bearing = saved[0]; wave_distance = saved[1]; wave_height = saved[2]; wave_member = saved[3]
			continue
		drone.fire_delay -= dt
		if drone.kind == Kind.KAMIKAZE:
			_fly_kamikaze(drone,pilot,world,dt)
			if hull == 0: return
			continue
		if drone.kind == Kind.LAUNCHER: _fly_launcher(drone,pilot,world,delta_pos,dt)
		else: _fly_contact(drone,pilot,world,delta_pos,dt)
		if drone.position.distance_to(pilot.position) < 3.5:
			_damage_player(pilot,pilot.position.direction_to(drone.position))
			impact.emit(drone.position,false,true,false)
			_retire(drone)
			if hull == 0: return
	_advance_attack(dt,pilot,world)

# Highest ground along the next three seconds of a drone's track, so it climbs ahead of a
# ridge instead of being dragged up the slope.
func _ground_ahead(world: Node3D, from: Vector3, forward: Vector3, speed: float) -> float:
	var top := 0.0
	for k in range(1,4):
		var at := from+forward*speed*k
		top = maxf(top,world.height_at(at.x,at.z))
	return top

# A fighter has weight: it rolls into a turn before it comes round, and gathers or loses speed over
# a second or so. It never drops so far below the jet's pace that it seems to slide backwards.
const FIGHTER_SLOWEST := 0.62      # of the jet's cruise speed
const FIGHTER_THRUST := 0.75       # cruise speeds gained or lost per second
func _steer(drone: Drone, yaw_error: float, turn: float, speed: float, climb: float, cruise: float, dt: float) -> void:
	drone.pace = move_toward(drone.pace,maxf(speed,cruise*FIGHTER_SLOWEST),cruise*FIGHTER_THRUST*dt)
	drone.yaw_rate = lerpf(drone.yaw_rate,clampf(yaw_error*3.5,-turn,turn),1.0-exp(-5.5*dt))
	drone.rise = move_toward(drone.rise,climb,34.0*dt)
	drone.forward = Vector3.FORWARD.rotated(Vector3.UP,drone.rotation.y+drone.yaw_rate*dt)
	drone.velocity = drone.forward*drone.pace+Vector3.UP*drone.rise
	drone.position += drone.velocity*dt
	var bank := lerpf(drone.rotation.z,clampf(drone.yaw_rate*0.75,-1.05,1.05),1.0-exp(-8.0*dt))
	drone.rotation = Vector3(atan2(drone.rise,drone.pace),drone.rotation.y+drone.yaw_rate*dt,bank)

# Leaves its carrier along a given heading before it turns to fight.
func peel_off(drone: Drone, heading: float, speed: float, seconds := 1.6) -> void:
	drone.rotation.y = heading
	drone.forward = Vector3.FORWARD.rotated(Vector3.UP,heading)
	drone.pace = speed
	drone.pass_heading = heading
	drone.extension = seconds
	drone.passing = true

# Breaks off the fight and flies out; gone once it is far enough to slip away unseen.
func recall_escorts(pilot: Node3D) -> void:
	for drone in drones:
		if not drone.visible: continue
		if drone == attacker: _finish_attack(false)
		if drone.position.distance_to(pilot.position) > 420.0:
			_retire(drone)
			continue
		var away: Vector3 = drone.position-pilot.position
		drone.pass_heading = atan2(-away.x,-away.z)
		drone.extension = 4.0
		drone.passing = true

# A braking pilot and a fighter can stay on each other's wings forever.
# Count net turn, so reversing or briefly correcting never forces a flyby.
func _check_orbit(drone: Drone, pilot: Node3D, offset: Vector3, dt: float) -> void:
	var rate: float = pilot.yaw_velocity
	if (drone.passing or drone==attacker or absf(rate)<0.35
			or offset.length_squared()>CLOSE_ORBIT*CLOSE_ORBIT
			or absf(pilot.basis.z.dot(offset.normalized()))>0.65):
		drone.orbit_turn = 0.0
		return
	drone.orbit_turn += rate*dt
	if absf(drone.orbit_turn)>=_eased(ORBIT_LIMIT):
		drone.orbit_turn = 0.0
		_begin_patrol_pass(drone,pilot)

func _fly_contact(drone: Drone, pilot: Node3D, world: Node3D, delta_pos: Vector3, dt: float) -> void:
	if break_orbits: _check_orbit(drone,pilot,delta_pos,dt)
	var facing := Basis(Vector3.UP,pilot.heading)
	var forward := -facing.z
	var rear_gap := delta_pos.dot(forward)
	var side := drone.patrol_side
	var desired := delta_pos
	var target_y: float = pilot.position.y
	var speed := 0.0
	if drone.passing:
		# Commit to the exit line even if the player turns to follow.
		desired = Vector3.FORWARD.rotated(Vector3.UP,drone.pass_heading)
		target_y = drone.patrol_center.y
		speed = pilot.cruise_speed + (_eased(PASS_EXTRA) if drone.extension > 3.0 else -4.0)
		drone.extension -= dt
		drone.passing = drone.extension > 0.0
	elif rear_gap > 25.0 or drone == attacker:
		speed = clampf(pilot.speed+(rear_gap-76.0)*0.55,32.0,maxf(32.0,minf(pilot.speed+_eased(CHASE_EXTRA),pilot.cruise_speed*_eased(CHASE_LIMIT))))
	else:
		# Circle past the player's wing before coming in behind them.
		desired = delta_pos+facing.x*side*48.0-forward*88.0
		target_y += side*8.0
		speed = maxf(38.0,pilot.speed*0.81)
	if not drone.passing: speed = maxf(28.0,speed+KIND_SPEED[drone.kind])

	var yaw := drone.rotation.y
	var yaw_error := angle_difference(yaw,atan2(-desired.x,-desired.z))
	var turn_speed: float = (1.05 if drone == attacker and lock_progress < 1.0 else _eased(TURN_LIMIT))*KIND_TURN[drone.kind]
	target_y = maxf(target_y,_ground_ahead(world,drone.position,drone.forward,speed)+14.0)
	_steer(drone,yaw_error,turn_speed,speed,clampf((target_y-drone.position.y)*0.65,-20,20),pilot.cruise_speed,dt)
	drone.position.y = maxf(drone.position.y,world.height_at(drone.position.x,drone.position.z)+4)

func _pilot_velocity(pilot: Node3D) -> Vector3:
	var velocity := -pilot.basis.z*float(pilot.get("speed"))
	return velocity+Vector3.RIGHT.rotated(Vector3.UP,float(pilot.get("heading")))*float(pilot.get("lateral_speed"))

# Kamikaze: spools up and steers at where the jet is going, with a wider turn than the
# jet can pull. Its warhead pulses faster as it closes; passing close lights a short fuse.
func _fly_kamikaze(drone: Drone, pilot: Node3D, world: Node3D, dt: float) -> void:
	drone.timer += dt
	var previous := drone.position
	var distance := drone.position.distance_to(pilot.position)
	var speed := minf(KAMIKAZE_SPEED,float(pilot.get("cruise_speed"))+drone.timer*20.0)
	var old_yaw := drone.rotation.y
	var heading: Vector3 = drone.forward.normalized()
	if drone.lunging:
		# Locked on its line: past the jet and opening, it breaks off and hunts again.
		speed = KAMIKAZE_DASH
		if distance > KAMIKAZE_COMMIT*1.6 and (pilot.position-drone.position).dot(heading) < 0.0: drone.lunging = false
	else:
		var lead := pilot.position+_pilot_velocity(pilot)*clampf(distance/speed,0.0,1.6)*0.45
		heading = missiles.turn_toward(heading,drone.position.direction_to(lead),kamikaze_turn*dt)
		if distance < KAMIKAZE_COMMIT:
			# Aim the lunge at where the jet will be if it holds its course.
			var aim := pilot.position+_pilot_velocity(pilot)*(distance/(KAMIKAZE_DASH+28.0))
			heading = drone.position.direction_to(aim)
			drone.lunging = true
	drone.forward = heading
	drone.velocity = heading*speed
	drone.position += drone.velocity*dt
	var floor_y: float = world.height_at(drone.position.x,drone.position.z)+4.0
	if drone.position.y < floor_y:
		drone.position.y = floor_y
		drone.forward.y = maxf(drone.forward.y,0.0)
	var yaw := atan2(-heading.x,-heading.z)
	var bank := lerpf(drone.rotation.z,clampf(angle_difference(old_yaw,yaw)/maxf(dt,0.001)*0.55,-0.9,0.9),1.0-exp(-6.0*dt))
	drone.rotation = Vector3(asin(clampf(heading.y,-1.0,1.0)),yaw,bank)
	# Warhead light: a slow throb far away, a frantic blink up close, white on the fuse.
	var urgency := clampf(1.0-distance/220.0,0.0,1.0)
	var beat := 0.5+0.5*sin(run_time*TAU*lerpf(1.4,9.0,urgency*urgency))
	drone.glow_paint.albedo_color = Color(1.0,0.16+0.36*beat,0.08,0.55+0.45*beat)
	drone.glow.scale = Vector3.ONE*(0.8+0.5*beat)
	if drone.fuse > 0.0:
		drone.fuse -= dt
		drone.glow_paint.albedo_color = Color(1,0.95,0.8,1)
		drone.paint.albedo_color = Color(2.6,2.6,2.6)
		if drone.fuse <= 0.0 or distance < 3.5: _detonate(drone,false)
		return
	var closest := Geometry3D.get_closest_point_to_segment(pilot.position,previous,drone.position)
	if closest.distance_to(pilot.position) < KAMIKAZE_TRIGGER: drone.fuse = KAMIKAZE_FUSE
	elif drone.timer > KAMIKAZE_LIFE: _detonate(drone,false)

# Blows up a kamikaze. Shot down, it only hurts its own side: fighters near it take heavy
# damage (kills and a bonus for the player) and missiles in the blast pop.
func _detonate(drone: Drone, shot_down: bool) -> void:
	var at := drone.position
	impact.emit(at,true,true,false)
	_retire(drone,shot_down)
	if not shot_down and is_instance_valid(pilot_ref) and at.distance_to(pilot_ref.position) <= KAMIKAZE_BLAST:
		_damage_player(pilot_ref,pilot_ref.position.direction_to(at))
	missiles.blast(at,CHAIN_RADIUS)
	var chained := 0
	for other in drones:
		if not other.visible or other.position.distance_to(at) > CHAIN_RADIUS: continue
		if _damage_drone(other,other.position,CHAIN_DAMAGE,shot_down) and shot_down: chained += 1
	if chained > 0: _award("연쇄 폭발",CHAIN_BONUS*chained)

# Missile carrier: keeps station off the jet's flank, slower than the jet so it can be run
# down, and winds up (blinking amber) before each launch.
func _fly_launcher(drone: Drone, pilot: Node3D, world: Node3D, delta_pos: Vector3, dt: float) -> void:
	var facing := Basis(Vector3.UP,pilot.heading)
	var station: Vector3 = pilot.position+facing.x*drone.patrol_side*LAUNCHER_STANDOFF-facing.z*40.0
	var to_station := station-drone.position
	var cruise := float(pilot.get("cruise_speed"))*LAUNCHER_SPEED
	var speed := clampf(cruise+(to_station.length()-30.0)*0.08,34.0,cruise+11.0)
	var yaw := drone.rotation.y
	var yaw_error := angle_difference(yaw,atan2(-to_station.x,-to_station.z))
	var cruise_y := maxf(pilot.position.y+24.0,_ground_ahead(world,drone.position,drone.forward,speed)+20.0)
	_steer(drone,yaw_error,LAUNCHER_TURN,speed,clampf((cruise_y-drone.position.y)*0.5,-14,14),cruise,dt)
	drone.position.y = maxf(drone.position.y,world.height_at(drone.position.x,drone.position.z)+8)
	if drone.charge > 0.0:
		drone.charge -= dt
		if drone.charge <= 0.0: _launch_missiles(drone,pilot)
		return
	if drone.fire_delay > 0.0: return
	var distance := delta_pos.length()
	if distance < LAUNCHER_RANGE.x or distance > LAUNCHER_RANGE.y: return
	if missiles.missiles.size() >= MISSILE_CAP or not _clear_line(drone.position,pilot.position,world): return
	drone.charge = LAUNCHER_CHARGE
	missile_warning.emit(drone)

func _launch_missiles(drone: Drone, pilot: Node3D) -> void:
	var count := 1 if _tier() < 6 else 2
	var side := drone.forward.cross(Vector3.UP).normalized()
	for i in count:
		var pod := -1.0 if i == 0 else 1.0
		if count == 1: pod = -1.0 if rng.randf() < 0.5 else 1.0
		var at := drone.position+side*pod*3.1*drone.scale.x+Vector3.UP*0.6
		var aim := at.direction_to(pilot.position)
		missiles.launch(at,(drone.forward+aim*1.6+Vector3.UP*0.25).normalized(),drone.velocity.length())
	drone.fire_delay = maxf(5.0,7.5-0.25*_tier())

func _clear_line(from: Vector3, to: Vector3, world: Node3D, spacing := 14.0) -> bool:
	if world.has_method(&"sensor_blocked") and world.sensor_blocked(from,to): return false
	var samples := ceili(from.distance_to(to)/spacing)
	for i in range(1,samples):
		var ray := from.lerp(to,float(i)/samples)
		if ray.y <= maxf(0.1,world.height_at(ray.x,ray.z))+0.7: return false
	return true

# New waves pause while the flagship is out; it sails in from ahead and leaves if ignored.
func _advance_flagship(dt: float, pilot: Node3D, world: Node3D) -> void:
	if boss_started:
		flagship.advance(dt,pilot,world)
		flagship_stay -= dt
		if flagship_stay <= 0.0 and flagship.visible:
			flagship.hide()
			boss_started = false
			flagship_timer = FLAGSHIP_INTERVAL
			flagship_left.emit(false)
			missiles.clear()
		return
	if not deployed: return
	flagship_timer -= dt
	if flagship_timer > 0.0: return
	var forward := -Basis(Vector3.UP,pilot.heading).z
	var at := pilot.position+forward*FLAGSHIP_DISTANCE
	at.y = maxf(pilot.position.y+15.0,world.height_at(at.x,at.z)+12.0)
	deploy_flagship(pilot,world,at,pilot.heading+PI*0.5,FLAGSHIP_HP,FLAGSHIP_STAY)

func deploy_flagship(pilot: Node3D, world: Node3D, at: Vector3, heading: float, health: int, stay: float) -> void:
	boss_started = true
	flagship_stay = stay
	flagship.durability = health
	flagship.deploy(pilot,world)
	flagship.position = at
	flagship.rotation.y = heading
	flagship_arrived.emit()

## Credits for a feat outside combat, such as threading a whole boost ring chain.
func award_bonus(reason: String, credits: int) -> void:
	_award(reason, credits)

func _award(reason: String, credits: int) -> void:
	bonus_credits += credits
	var label := "생존 시간 돌파" if reason.begins_with("생존") else reason
	var entry: Array = bonus_log.get(label,[0,0])
	bonus_log[label] = [entry[0]+1,entry[1]+credits]
	bonus_awarded.emit(reason,credits)

# --- Flagship patterns (phases 2 and 3) ---
func _on_flagship_phase(phase: int) -> void:
	# Hull blows open in a few places as it crosses into the next phase.
	for i in 3:
		var at: Vector3 = flagship.transform*Vector3(rng.randf_range(-12,12),2.5,rng.randf_range(-14,14))
		get_tree().create_timer(0.14*i).timeout.connect(func(): impact.emit(at,true,true,false))
	flagship_phase.emit(phase)

func _launch_escorts(points: Array) -> void:
	if not is_instance_valid(pilot_ref): return
	var launched := false
	for at: Vector3 in points:
		if _alive(Kind.KAMIKAZE) >= ESCORT_CAP: break
		var drone := _free_drone()
		if drone == null: break
		_apply_kind(drone,Kind.KAMIKAZE)
		drone.position = at
		drone.wave = -1
		_activate(drone,pilot_ref)
		remaining += 1
		launched = true
	if launched: escorts_launched.emit()

func _boss_salvo(points: Array, aim: Vector3) -> void:
	for at: Vector3 in points:
		if missiles.missiles.size() >= BOSS_MISSILE_CAP: break
		missiles.launch(at,(at.direction_to(aim)+Vector3.UP*0.45).normalized(),31.0)

func _boss_barrage(at: Vector3, directions: Array) -> void:
	for direction: Vector3 in directions: rounds.fire(at,direction,9.0).scale = Vector3.ONE*1.7

# M01 replenishes losses only when the next base falls.
func start_pursuit(alert: int) -> void:
	suspended = false
	deployed = true
	entry_delay = INF
	var needed := alert - remaining - wave_queue.size()
	if needed <= 0: return
	for i in needed: wave_queue.append(Kind.SCOUT)
	wave_side = 0 if alert == 1 else (1 if alert%2 == 0 else -1)
	wave_zone = "rear" if wave_side == 0 else "flank"
	wave_bearing = wave_side*1.25
	wave_height = 24.0
	wave_distance = 340.0
	wave_member = 0
	wave_stagger = 1.0
	waves_launched += 1

func _advance_formation(dt: float, pilot: Node3D, world: Node3D) -> void:
	if not deployed:
		deployed = true
		entry_delay = INTRO_PATROL_DELAY if introductory_patrol else FIRST_WAVE_DELAY
	patrol_elapsed += dt
	var tier := _tier()
	# A wave in progress: let the rest of its members arrive one by one.
	if not wave_queue.is_empty():
		wave_stagger -= dt
		if wave_stagger > 0.0: return
		var drone := _free_drone()
		if drone == null:
			wave_queue.clear()
			return
		_apply_kind(drone,wave_queue.pop_front())
		_spawn(drone,pilot,world)
		drone.wave = waves_launched
		var tally: Array = wave_alive.get(waves_launched,[0,0,run_time])
		wave_alive[waves_launched] = [tally[0]+1,tally[1]+1,tally[2]]
		remaining += 1
		if wave_member == 0: wave_incoming.emit(wave_zone,wave_side)
		wave_member += 1
		wave_stagger = WAVE_STAGGER
		if wave_queue.is_empty(): entry_delay = maxf(entry_delay,_wave_rest(tier))
		return
	entry_delay = maxf(0.0,entry_delay-dt)
	if entry_delay > 0.0: return
	# Only launch when the whole wave fits under the cap, unless the sky is empty.
	var room := _active_cap(tier) - remaining
	var size := mini(_wave_size(tier),room)
	if size <= 0 or (size < _wave_size(tier) and remaining > 0): return
	for i in size: wave_queue.append(_roll_kind(tier))
	_pick_wave_bearing(pilot,wave_queue.has(Kind.KAMIKAZE))
	wave_member = 0
	wave_stagger = 0.0
	waves_launched += 1

# Queue a finite group using the same stagger, bearings and radio as a patrol.
func send_patrol(kinds: Array[int], pilot: Node3D, first := false) -> void:
	wave_queue.assign(kinds)
	_pick_wave_bearing(pilot,kinds.has(Kind.KAMIKAZE))
	if first:
		wave_bearing = PI
		wave_distance = FRONT_DISTANCE.x
		wave_zone = "front"
		wave_side = 0
	wave_member = 0
	wave_stagger = 0.0
	waves_launched += 1

# Scripted raids use the same aircraft, damage and kill accounting as patrols.
func deploy_raider(kind: int, at: Vector3, pilot: Node3D) -> Drone:
	var drone := _free_drone()
	if drone == null: return null
	_apply_kind(drone,kind)
	drone.position = at
	drone.wave = -1
	_activate(drone,pilot)
	remaining += 1
	return drone

func _free_drone() -> Drone:
	for offset in drones.size():
		var index := (next_entry+offset)%drones.size()
		if drones[index].visible: continue
		next_entry = (index+1)%drones.size()
		return drones[index]
	return null

func hit(point: Vector3, damage: int = 1) -> bool:
	if cleared or failed or hull == 0: return false
	for core in objectives:
		if core.hit(point,damage):
			hit_flash = 0.13
			impact.emit(point,damage>1,not core.visible,not core.visible)
			return true
	if missiles.hit(point):
		hit_flash = 0.13
		return true
	if flagship.hit(point,damage):
		# A sealed core stops the shot without signalling damage.
		if flagship.flash>0.0: _flagship_impact(point,damage)
		return true
	for drone in drones:
		if not drone.visible: continue
		var local := drone.to_local(point) / Vector3(3.6,1.55,2.45)
		if local.length_squared() > 1.0: continue
		_damage_drone(drone,point,damage)
		return true
	return false

# Clears the sky for the boss above the clouds: fighters leave without credit, rounds vanish.
func clear_for_arena() -> void:
	for drone in drones:
		if drone.visible: _retire(drone)
	rounds.clear()
	missiles.clear()
	wave_queue.clear()
	lock_progress = 0.0

func player_hit_from_arena(pilot: Node3D, from: Vector3) -> void:
	_damage_player(pilot,from)

func _retire(drone: Drone, shot_down := false) -> void:
	drone.hide()
	if drone == attacker: _finish_attack(false)
	remaining -= 1
	entry_delay = maxf(entry_delay,KILL_BREATHER)
	_leave_wave(drone,shot_down)

# A wave counts as wiped when every fighter it launched was shot down by the player.
func _leave_wave(drone: Drone, shot_down: bool) -> void:
	if drone.wave < 0 or not wave_alive.has(drone.wave): return
	var id := drone.wave
	var tally: Array = wave_alive[id]
	if not shot_down: tally[1] = 0
	tally[0] -= 1
	drone.wave = -1
	if tally[0] > 0: return
	wave_alive.erase(id)
	if tally[1] >= 2 and run_time-tally[2] <= WAVE_WIPE_WINDOW: _award("편대 신속 격파",WAVE_WIPE_BONUS*tally[1])
	for i in 16:
		var color := Color("#ffe476") if i%2 else Color("#ff5532")
		var shard := _box(self,drone.position,Vector3.ONE*0.76,color)
		shard.rotation = Vector3(sin(i*2.0),i*2.4,0)
		shards.append(shard)

func _advance_attack(dt: float, pilot: Node3D, world: Node3D) -> void:
	if not attacker:
		if fire_spacing > 0.0: return
		for drone in drones:
			if drone.visible and is_gunner(drone.kind) and not drone.passing and drone.fire_delay <= 0.0 and _can_lock(drone,pilot,world,false):
				attacker = drone
				patrol_lock_started.emit()
				break
		return
	if not attacker.visible:
		_finish_attack(false)
		return
	if lock_progress < 1.0:
		if not _can_lock(attacker,pilot,world,true):
			_begin_patrol_pass(attacker,pilot)
			_finish_attack(lock_progress >= 0.18)
			return
		var lock_time: float = 1.02 if introductory_patrol else maxf(0.66,0.94-0.025*_tier())*KIND_LOCK_TIME[attacker.kind]
		lock_time *= _eased(LOCK_SLOWER)
		lock_progress = minf(1.0,lock_progress+dt/lock_time)
		if lock_progress < 1.0: return
		var velocity := -pilot.basis.z*float(pilot.get("speed"))
		velocity += Vector3.RIGHT.rotated(Vector3.UP,pilot.get("heading"))*float(pilot.get("lateral_speed"))
		var lead := pilot.position
		# Aim for when the round will get there. The aim then stands still, so a roll made on the
		# warning carries the jet clear of it.
		fire_tell = _eased(TELL)
		var muzzle_at := attacker.position+attacker.velocity*fire_tell
		for i in 3:
			lead = pilot.position+velocity*(fire_tell+muzzle_at.distance_to(lead)/rounds.PATROL_SPEED)
		burst_direction = muzzle_at.direction_to(lead)
		if fire_tell > 0.0:
			return
		burst_flash = 0.45
	if fire_tell > 0.0:
		fire_tell -= dt
		if fire_tell > 0.0: return
		burst_flash = 0.45
	burst_delay -= dt
	if burst_delay > 0.0: return
	var muzzle := attacker.position+burst_direction*3.0
	var shot_direction := burst_direction.rotated(Vector3.UP,BURST_PATTERN[burst_index])
	rounds.muzzle_flash(muzzle,attacker.kind)
	rounds.fire_patrol(muzzle,shot_direction,attacker.kind)
	if attacker.kind == Kind.HEAVY:
		rounds.fire_patrol(muzzle,shot_direction.rotated(Vector3.UP,HEAVY_SPREAD),attacker.kind)
		rounds.fire_patrol(muzzle,shot_direction.rotated(Vector3.UP,-HEAVY_SPREAD),attacker.kind)
	burst_index += 1
	burst_delay += BURST_INTERVAL
	if burst_index >= BURST_PATTERN.size():
		_begin_patrol_pass(attacker,pilot)
		_finish_attack(false)

func _begin_patrol_pass(drone: Drone, pilot: Node3D) -> void:
	var facing := Basis(Vector3.UP,pilot.heading)
	var exit_point: Vector3 = pilot.position - facing.z*145.0 + facing.x*drone.patrol_side*18.0
	var direction := exit_point - drone.position
	drone.pass_heading = atan2(-direction.x,-direction.z)
	drone.patrol_center.y = pilot.position.y + 5.0
	var gap := maxf(0.0,(pilot.position-drone.position).dot(-facing.z))
	var gain := _eased(PASS_EXTRA)
	drone.extension = 3.0 + clampf((gap+50.0)/gain,1.3,5.2*39.0/gain)
	drone.passing = true

func _can_lock(drone: Drone, pilot: Node3D, world: Node3D, tracking: bool) -> bool:
	var offset := pilot.position-drone.position
	var distance := offset.length()
	if distance < 26.0 or distance > LOCK_DISTANCE+(16.0 if tracking else 0.0): return false
	var nose := -drone.basis.z.normalized()
	if nose.dot(offset/distance) < cos(deg_to_rad(_eased(LOCK_CONE)+(5.0 if tracking else 0.0))): return false
	return _clear_line(drone.position,pilot.position,world,11.0)

func _finish_attack(broken: bool) -> void:
	if attacker: attacker.fire_delay = (2.6 if broken else 3.8)*_eased(REST)
	attacker = null
	fire_tell = 0.0
	lock_progress = 0.0
	burst_index = 0
	burst_delay = 0.0
	fire_spacing = 0.8 if broken else (2.5 if introductory_patrol else maxf(1.2,2.2-0.08*_tier()))
	fire_spacing *= _eased(REST)
	if broken: dodge_flash = 0.85

func critical_hull() -> bool:
	return hull <= maxi(1, floori(max_hull * 0.34))

func _damage_player(pilot: Node3D, from := Vector3.ZERO) -> void:
	if grace > 0 or hull == 0: return
	hull -= 1
	grace = CRITICAL_GRACE if critical_hull() else HIT_GRACE
	contact_flash = 0.38
	pilot.speed *= 0.7
	player_hit.emit(pilot.position,from)
	if hull == 0:
		impact.emit(pilot.position,false,true,false)
		rounds.clear()
		missiles.clear()

# Returns true when the fighter went down. credited: the player caused it (kill + reticle hit).
func _damage_drone(drone: Drone, point: Vector3, damage: int, credited := true) -> bool:
	drone.hp -= damage
	drone.flash = 0.09
	if credited: hit_flash = 0.13
	if drone.hp > 0:
		impact.emit(point,damage>1,false,false)
		return false
	if credited:
		defeated += 1
		kills_by_kind[drone.kind] += 1
	if drone.kind == Kind.KAMIKAZE: _detonate(drone,credited)
	else:
		impact.emit(drone.position,damage>1,true,false)
		_retire(drone,credited)
	return true

func _flagship_impact(point: Vector3, damage: int) -> void:
	impact.emit(flagship.position if not flagship.visible else point,damage>1,not flagship.visible,true)
	hit_flash = 0.13
	if not flagship.visible:
		# Sunk: the run goes on, with a bonus and a breather before the next waves.
		boss_started = false
		flagship_timer = FLAGSHIP_INTERVAL
		flagships_sunk += 1
		rounds.clear()
		missiles.clear()
		entry_delay = maxf(entry_delay,4.0)
		_award("적 기함 격침",FLAGSHIP_BONUS)
		flagship_left.emit(true)
		for i in 32:
			var shard := _box(self,flagship.position,Vector3.ONE*2,Color("#ff9e43"))
			shard.rotation = Vector3(sin(i*2.0),i*2.4,0)
			shards.append(shard)

func beam_hit(origin: Vector3, direction: Vector3, length: float, width_scale: float) -> void:
	if cleared or failed or hull == 0: return
	missiles.beam(origin,direction,length,width_scale*2.4)
	for drone in drones:
		if not drone.visible: continue
		var along := clampf((drone.position-origin).dot(direction),0,length)
		var point := origin+direction*along
		var radius := width_scale * lerpf(2.4,0.7,along/length)
		var local := drone.to_local(point)/(Vector3(3.6,1.55,2.45)+Vector3.ONE*radius/drone.scale.x)
		if local.length_squared() <= 1: _damage_drone(drone,point,6)
	if flagship.visible:
		var along := (flagship.position-origin).dot(direction)
		var start := maxi(0,floori(along-42))
		var end := mini(floori(length),ceili(along+42))
		var right := direction.cross(Vector3.UP)
		if right.length_squared() < 0.001: right = direction.cross(Vector3.RIGHT)
		right = right.normalized()
		var up := right.cross(direction)
		for step in range(start,end+1):
			var point := origin+direction*step
			var radius := width_scale * lerpf(2.4,0.7,step/length)
			for offset: Vector3 in [Vector3.ZERO,right,-right,up,-up]:
				var contact := point+offset*radius
				if flagship.hit(contact,6):
					_flagship_impact(contact,6)
					return
