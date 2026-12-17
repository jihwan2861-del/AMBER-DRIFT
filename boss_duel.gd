extends Node3D

# How the dreadnought fights in the last campaign sortie. It is not a runner on a rail: every second
# or so it looks at where the jet is, which way it points and how far off it is, and picks a
# manoeuvre. It flies as the jet does: always along its own nose, never backwards or sideways. To get
# anywhere else it has to bank and come round, or pull up into a loop.
# The arena still owns the patterns, the rounds and the rules; this only flies the ship, fires its
# lances and says when it is in place for a pattern. It always turns slower than the jet can.

enum Move {CLOSE, CIRCLE, WEAVE, CHARGE, BREAK, LEAD, LOOP, VENT}
enum Run {EXTEND, TURN, WINDUP, DASH} # the parts of a charge
# How far off it likes to be. It only leans back toward these, so the range keeps breathing; a jet
# that closes in gets CROWD_SECONDS at it before it darts clear.
const SPAR_RANGE := 150.0
const PATTERN_RANGE := 160.0
const CROWDED := 95.0
const CROWD_SECONDS := 1.5
const UNSEEN_SECONDS := 2.5    # out of the jet's view this long, it comes past and in front again
const ELBOW := 85.0            # nearer than this it steers clear, except in a charge
const FAR := 270.0             # past this it comes after the jet
const SLOWEST := 0.6           # of the jet's cruise speed: below this nothing this size stays up
const LANCE_WARNING := 0.85
const LANCE_BURN := 0.45
const LANCE_REACH := 3.6
const STRAFE_SECONDS := 3.2
const SHIELD_TOUCH := 0.72     # the jet may graze the edge of it
const SHIELD := Vector3(30.0,12.5,25.0) # half the size of the shell it charges behind
const SHIELD_CENTRE := Vector3(0.0,3.0,-1.0)
const WINDUP := 0.8            # nose on the jet, engines rising, before a charge
const CHARGE_PACE := 2.2       # of the jet's cruise speed
const CHARGE_RUN := 370.0      # it opens the range to this before it comes round
const CHARGE_EVERY := 24.0
const HUNT_EVERY := 11.0
const VENT_PACE := 0.6
const MUZZLES := [Vector3(0,1.5,-17.0),Vector3(-19.0,1.5,4.0),Vector3(19.0,1.5,4.0),Vector3(0,0.5,16.0)]
const CYAN := Color("#4fd8e8")

var arena
var boss
var pilot
var move := Move.LEAD
var move_time := 0.0           # since the manoeuvre began
var move_length := 2.0
var last := -1                 # the last manoeuvre chosen, and how often in a row
var repeats := 0
var side := 1.0                # which way round it goes
var lift := 0.0                # metres above the jet it wants to be
var pace := 0.0                # speed along its nose
var rise := 0.0                # climb rate
var spin := 0.0                # yaw rate
var crowded := 0.0             # how long the jet has been right on top of it
var unseen := 0.0              # how long it has been out of the jet's view
var tail_pressure := 0.0       # how long the jet has sat behind it with its nose on it
var run := Run.EXTEND
var run_time := 0.0
var charge_climb := 0.0        # climb rate of the dash
var charges := 0               # charges still to come in a row
var charge_pattern := false    # these charges are the pattern: venting follows the last
var strafing := false          # this run comes in firing instead of ramming
var loop_seconds := 3.0
var bursts := 0
var shell := MeshInstance3D.new()
var shell_paint := ShaderMaterial.new()
var shield := 0.0              # how far it is up, 0 to 1
var struck := 0.0
var next_charge := 5.0
var next_hunt := 9.0
var next_lance := 3.0
var posed := 0.0               # how long it has been getting into place for a pattern
var match_speed := 0.0         # seconds left of braking along with the jet it hunts
var matched := false
var marked := false            # the lock was moved to the boss while it is overheated
var lances: Array = []         # {guide, beam, hot, muzzle, age, aim}
var log_moves := {}            # manoeuvre name -> times flown

func setup(owner_arena) -> void:
	arena = owner_arena
	boss = arena.boss
	pilot = arena.pilot
	var round_shell := SphereMesh.new()
	round_shell.radius = 1.0
	round_shell.height = 2.0
	round_shell.radial_segments = 48
	round_shell.rings = 24
	shell_paint.shader = preload("res://hologram.gdshader")
	shell_paint.set_shader_parameter("size",SHIELD)
	round_shell.material = shell_paint
	shell.mesh = round_shell
	shell.layers = 2
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.scale = SHIELD
	shell.position = SHIELD_CENTRE
	shell.hide()
	boss.add_child(shell)
	for i in 3:
		var mount := Node3D.new()
		mount.hide()
		add_child(mount)
		var guide: MeshInstance3D = arena._rod(0.16,arena._glow_paint(Color(CYAN,0.8),10.0,30.0))
		var beam: MeshInstance3D = arena._rod(1.35,arena._glow_paint(Color(arena.MAGENTA,0.62),10.0,34.0))
		var hot: MeshInstance3D = arena._rod(0.5,arena._glow_paint(Color(1.0,0.94,0.97,0.95),10.0,34.0))
		for rod in [guide,beam,hot]: mount.add_child(rod)
		lances.append({"mount":mount,"guide":guide,"beam":beam,"hot":hot,"muzzle":Vector3.ZERO,"age":-1.0,"delay":0.0})

func begin() -> void:
	pace = boss.pace
	spin = 0.0
	rise = 0.0
	crowded = 0.0
	unseen = 0.0
	tail_pressure = 0.0
	charges = 0
	charge_pattern = false
	strafing = false
	shield = 0.0
	shell.hide()
	bursts = 0
	posed = 0.0
	matched = false
	last = -1
	next_charge = 5.0
	next_hunt = 9.0
	next_lance = 3.0
	hold_fire()
	_start(Move.LEAD,2.2)

func hold_fire() -> void:
	arena.guns.cease_fire()
	for lance in lances:
		lance.age = -1.0
		lance.delay = 0.0
		lance.mount.hide()

# --- Reading the fight ---
func jet_nose() -> Vector3:
	return -Basis(Vector3.UP,pilot.heading).z

func nose() -> Vector3:
	return -Basis(Vector3.UP,boss.heading).z

func to_jet() -> Vector3:
	return pilot.position-boss.position

func _level(v: Vector3) -> Vector3:
	var flat := Vector3(v.x,0.0,v.z)
	return flat.normalized() if flat.length_squared() > 0.01 else nose()

# --- Choosing ---
func _start(next: Move, seconds: float) -> void:
	move = next
	move_time = 0.0
	move_length = seconds
	log_moves[Move.keys()[next]] = log_moves.get(Move.keys()[next],0)+1

func _decide() -> void:
	var range_now := to_jet().length()
	var ahead_of_jet := jet_nose().dot(-_level(to_jet())) # 1: dead ahead of the jet, -1: on its tail
	var phase: int = boss.phase
	var options: Array = []
	if range_now > FAR: options = [Move.CLOSE]
	elif ahead_of_jet > 0.5: options = [Move.WEAVE,Move.CIRCLE,Move.BREAK]
	else: options = [Move.CIRCLE,Move.CLOSE]
	if arena.clock >= next_charge and range_now > 90.0: options.append_array([Move.CHARGE,Move.CHARGE])
	if phase == 1: options.append(Move.WEAVE)
	var next: int = options.pick_random()
	if next == last and repeats >= 2 and next != Move.CLOSE:
		next = Move.WEAVE if last == Move.CIRCLE else Move.CIRCLE
	repeats = repeats+1 if next == last else 1
	last = next
	# Round whichever way its nose already leads, so it does not double back for no reason.
	var across := _level(to_jet()).cross(Vector3.UP).dot(nose())
	side = signf(across) if absf(across) > 0.15 else (1.0 if randf() < 0.5 else -1.0)
	lift = randf_range(-14.0,20.0)
	match next:
		Move.CLOSE: _start(next as Move,1.8)
		Move.CHARGE:
			if randf() < 0.45: strafe(1)
			else: charge(1 if phase < 3 else 2)
		Move.CIRCLE: _start(next as Move,randf_range(2.8,4.2))
		Move.BREAK: _break_away()
		_: _start(next as Move,randf_range(2.2,3.2))

func strafe(count: int, pattern := false) -> void:
	charge(count,pattern)
	strafing = true

func charge(count: int, pattern := false) -> void:
	strafing = false
	charges = count-1
	charge_pattern = pattern
	_start_run()

func _start_run() -> void:
	next_charge = arena.clock+CHARGE_EVERY-arena.boss.phase
	_start(Move.CHARGE,99.0)
	run = Run.EXTEND
	run_time = 0.0

func _break_away() -> void:
	side = 1.0 if randf() < 0.5 else -1.0
	lift = 34.0 if boss.position.y < arena.battle_height+20.0 else -30.0
	_start(Move.BREAK,2.3)

# Reactions that do not wait for the manoeuvre to end.
func _react(dt: float) -> void:
	var gap := to_jet()
	var astern := nose().dot(gap.normalized()) < -0.6 and jet_nose().dot(-_level(gap)) > 0.85 and gap.length() < 200.0
	tail_pressure = tail_pressure+dt if astern else maxf(0.0,tail_pressure-dt*2.0)
	crowded = crowded+dt if gap.length() < CROWDED else maxf(0.0,crowded-dt)
	unseen = unseen+dt if jet_nose().dot(-gap.normalized()) < 0.6 else 0.0
	if move in [Move.CHARGE,Move.BREAK,Move.LOOP]: return
	# The jet has shown it its tail.
	if arena.clock >= next_hunt and jet_nose().dot(-_level(gap)) < -0.6 and gap.length() < 190.0 and nose().dot(_level(gap)) > 0.3:
		start_hunt()
	elif tail_pressure > 2.3-0.25*boss.phase:
		tail_pressure = 0.0
		# Over the top and down behind the jet, or haul round out of its sights.
		if arena.clock >= next_hunt and gap.length() < 190.0 and (boss.phase >= 2 or randf() < 0.4): start_hunt()
		else: _break_away()
	elif crowded > CROWD_SECONDS:
		crowded = 0.0
		_break_away()
	elif unseen > UNSEEN_SECONDS and move != Move.LEAD:
		unseen = 0.0
		_start(Move.LEAD,4.0)

# From behind the jet the hunt begins at once; from ahead of it the boss first loops over the jet.
func start_hunt() -> void:
	next_hunt = arena.clock+HUNT_EVERY
	matched = false
	match_speed = 0.0
	charges = 0
	log_moves["HUNT"] = log_moves.get("HUNT",0)+1
	var ahead: float = (boss.position-pilot.position).dot(jet_nose())
	if ahead < -20.0:
		arena._begin_hunt()
		return
	# As long as it takes the jet to fly past underneath.
	loop_seconds = clampf((ahead+arena.TAIL_BEHIND)/maxf(30.0,pilot.speed),2.6,4.4)
	_start(Move.LOOP,loop_seconds)
	arena._say("보스 공중제비  ·  뒤를 노린다",1.8)
	arena.audio.one_shot("warning_beep",-14,0.9)

# Getting into place for a pattern. True once it is, or once it has tried for long enough.
func pose(kind: String, dt: float) -> bool:
	if move in [Move.CHARGE,Move.BREAK,Move.LOOP]: return false
	posed += dt
	var gap := to_jet().length()
	var seen := jet_nose().dot(-_level(to_jet()))
	var ready := gap < 280.0
	if kind in ["laser","cascade"]:
		if move != Move.LEAD: _start(Move.LEAD,99.0)
		move_length = move_time+1.0
		ready = gap > 100.0 and gap < 260.0 and seen > 0.6
	if not ready and posed < 6.0: return false
	posed = 0.0
	return true

# A pattern runs: hold the same flying until it is over.
func keep(seconds: float) -> void:
	move_length = move_time+seconds

func vent(seconds: float) -> void:
	charges = 0
	charge_pattern = false
	tail_pressure = 0.0
	_start(Move.VENT,seconds)

# While it is overheated the lock goes to it and not to an escort, unless the player picked a target.
func mark_boss() -> void:
	var venting: bool = arena.heat_left > 0.0
	if venting and not marked and arena.shots.designated == null:
		marked = true
		arena.shots.designated = boss
	elif not venting and marked:
		marked = false
		if arena.shots.designated == boss: arena.shots.designated = null

# --- Flying ---
# Every manoeuvre comes down to a way to point, a speed along the nose and a height.
func fly(dt: float) -> void:
	var cruise: float = pilot.cruise_speed
	move_time += dt
	mark_boss()
	_advance_shield(dt)
	if arena.tail == arena.Tail.NONE and move != Move.VENT and arena.events.is_empty() and not arena.poised: _react(dt)
	if arena.tail == arena.Tail.NONE and move == Move.LOOP:
		_fly_loop(dt,cruise)
		return
	var face := nose()
	var speed := cruise
	var turn := 0.95
	var thrust := cruise*1.1
	var climb := 26.0
	var gap := to_jet()
	var level := _level(gap)
	var jet_path := Vector3(arena.jet_velocity.x,0.0,arena.jet_velocity.z)
	var height: float = pilot.position.y+lift
	var dashing := false
	if arena.tail != arena.Tail.NONE:
		var flown := _fly_hunt(dt,cruise)
		face = level
		speed = flown[0]
		turn = flown[1]
		height = flown[2]
		thrust = cruise*1.5
		climb = 30.0
	else:
		if move_time >= move_length and move != Move.CHARGE:
			if move == Move.VENT and arena.heat_left > 0.0: move_length = move_time+0.2
			elif arena.events.is_empty() and not arena.poised: _decide()
			else: _start(Move.LEAD,1.5)
		match move:
			Move.CLOSE:
				# At where the jet is going, a little wide of it.
				var meet: Vector3 = gap+jet_path*clampf(gap.length()/(cruise*2.0),0.0,2.5)+level.cross(Vector3.UP)*side*60.0
				face = _level(meet)
				speed = cruise*(1.75 if gap.length() < 320.0 else 2.2)
			Move.CIRCLE:
				# Round the jet as it flies, flank to it.
				var around := level.cross(Vector3.UP)*side
				var off := clampf((gap.length()-SPAR_RANGE)/60.0,-1.0,1.0)
				var want := jet_path*0.72+around*cruise*1.25+level*cruise*0.9*off
				face = _level(want)
				speed = want.length()
				turn = 1.05
			Move.WEAVE, Move.LEAD:
				var lead := _fly_lead(cruise,SPAR_RANGE if move == Move.WEAVE else PATTERN_RANGE)
				face = lead[0]
				speed = lead[1]
				turn = 1.05
				if move == Move.LEAD: height = pilot.position.y+5.0
			Move.BREAK:
				face = nose().rotated(Vector3.UP,side)
				speed = cruise*1.75
				thrust = cruise*1.8
				climb = 34.0
			Move.CHARGE:
				run_time += dt
				height = pilot.position.y
				dashing = run == Run.DASH and not strafing
				var run_now := _fly_charge(cruise,gap,level)
				face = run_now[0]
				speed = run_now[1]
				turn = run_now[2]
				thrust = cruise*(3.0 if dashing else 1.8)
			Move.VENT:
				# No steering to speak of: it turns tail and limps off, engines glowing.
				face = -level if move_time < 3.2 else nose()
				speed = cruise*VENT_PACE
				turn = 0.9
				height = boss.position.y
	# Room to pass: it breaks to the side it is already on, over or under the jet.
	if not dashing and arena.tail == arena.Tail.NONE and move != Move.VENT and gap.length() < ELBOW and nose().dot(level) > 0.2:
		var past := signf(nose().cross(Vector3.UP).dot(-level))
		face = nose().rotated(Vector3.UP,-(past if past != 0.0 else 1.0)*1.2)
		height = pilot.position.y+30.0*(1.0 if boss.position.y >= pilot.position.y-4.0 else -1.0)
	pace = move_toward(pace,maxf(speed,cruise*SLOWEST),thrust*dt)
	# It rolls into a turn and out of it again; the turn follows the roll.
	var slew := clampf(angle_difference(boss.heading,atan2(-face.x,-face.z))*2.2,-turn,turn)
	spin = lerpf(spin,slew,1.0-exp(-dt*3.6))
	boss.heading = wrapf(boss.heading+spin*dt,-PI,PI)
	height = clampf(height,arena.battle_floor,arena.battle_roof-12.0)
	var climbing := clampf((height-boss.position.y)*1.8,-climb,climb)
	if dashing: climbing = charge_climb
	rise = move_toward(rise,climbing,dt*(150.0 if dashing else 55.0))
	# Levels out before the roof and the cloud tops instead of stopping dead at them.
	rise = clampf(rise,minf(0.0,(arena.battle_floor-12.0-boss.position.y)*3.0),maxf(0.0,(arena.battle_roof-boss.position.y)*3.0))
	if boss.position.y > arena.battle_roof: rise = minf(rise,-12.0)
	rise = clampf(rise,-pace*0.6,pace*0.6)
	var before: Vector3 = boss.position
	boss.position += nose()*pace*dt+Vector3.UP*rise*dt
	_settle(before,dt,atan2(rise,pace),clampf(spin*0.95,-1.05,1.05))

func _settle(before: Vector3, dt: float, pitch: float, bank: float) -> void:
	if dt > 0.0: boss.velocity = (boss.position-before)/dt
	boss.turn = spin
	boss.pace = pace
	var ease_in := 1.0-exp(-dt*6.0)
	boss.rotation = Vector3(lerp_angle(boss.rotation.x,pitch,ease_in),boss.heading,lerpf(boss.rotation.z,bank,ease_in))
	_advance_lances(dt)

# Out in front of the jet, swinging from one side of its path to the other. Coming from behind it
# passes wide and drops in ahead. Returns [way to point, speed].
func _fly_lead(cruise: float, ahead_by: float) -> Array:
	var forward := jet_nose()
	var across := forward.cross(Vector3.UP)
	var away: Vector3 = boss.position-pilot.position
	var ahead := away.dot(forward)
	var wide := away.dot(across)
	var lane := sin(arena.clock*0.9)*(75.0 if move == Move.WEAVE else 22.0)
	if ahead < 40.0: lane = 75.0*(signf(wide) if absf(wide) > 5.0 else side)
	# A point that runs on ahead of it, so it flies along the jet's way instead of hovering over a spot.
	var steer: Vector3 = forward*maxf(95.0,ahead_by-ahead)+across*(lane-wide)
	var speed: float = clampf(pilot.speed+(ahead_by-ahead)*0.6,cruise*0.75,cruise*(2.5 if ahead < 0.0 else 2.1))
	return [_level(steer),speed]

# Opens the range, hauls round, steadies its nose on the jet and comes through. Returns
# [way to point, speed, turn limit].
func _fly_charge(cruise: float, gap: Vector3, level: Vector3) -> Array:
	match run:
		Run.EXTEND:
			if gap.length() > CHARGE_RUN or run_time > 4.0 or (nose().dot(level) > 0.5 and gap.length() > 150.0): _next_run(Run.TURN)
			return [nose() if nose().dot(level) < 0.0 else -level,cruise*2.6,0.9]
		Run.TURN:
			# The warning starts while it still hauls round, so the pass follows straight on.
			var aim := _level(_meeting(cruise))
			if nose().dot(aim) > 0.0: _next_run(Run.WINDUP)
			elif run_time > 5.0: _end_charge()
			return [aim,cruise*0.9,1.45]
		Run.WINDUP:
			var meet := _meeting(cruise)
			if run_time > (WINDUP*0.75 if strafing else WINDUP):
				if strafing and nose().dot(level) > 0.85:
					_next_run(Run.DASH)
					arena.guns.open_fire(roundi(STRAFE_SECONDS/arena.guns.GUN_EVERY),2 if arena.boss.phase == 1 else 4,0.0)
				elif not strafing and nose().dot(_level(meet)) > 0.95:
					# From here it flies where its nose points: leave that line.
					charge_climb = clampf(meet.y/maxf(1.0,Vector2(meet.x,meet.z).length()),-0.45,0.45)*cruise*CHARGE_PACE
					_next_run(Run.DASH)
				elif run_time > WINDUP+1.6 or gap.length() < 70.0: _end_charge()
			return [_level(meet),cruise*(0.62 if strafing else 0.9),1.45]
	if strafing:
		# Nose on the jet, slow enough to keep it in the sights; it breaks off before they meet.
		if gap.length() < 80.0 or run_time > STRAFE_SECONDS or nose().dot(level) < 0.2:
			arena.guns.cease_fire()
			_end_charge()
		return [level,cruise*0.62,0.7]
	if nose().dot(gap) < -35.0 or run_time > 3.2: _end_charge()
	return [nose(),cruise*CHARGE_PACE,0.0]

# Where the jet will be, seen from here, if it flies straight on.
func _meeting(cruise: float) -> Vector3:
	var meet := to_jet()
	for i in 3: meet = to_jet()+arena.jet_velocity*(meet.length()/(cruise*CHARGE_PACE))
	return meet

func _next_run(next: Run) -> void:
	run = next
	run_time = 0.0
	if next == Run.WINDUP:
		boss.tint = arena.RED
		boss.glow = 0.8
		arena._say("기총 돌입  ·  크게 꺾어 피하세요" if strafing else "돌진  ·  위나 아래로 피하세요",1.4)
		if strafing: arena.guns.aim_guns(2 if boss.phase == 1 else 4)
		arena.audio.one_shot("warning_beep",-14,0.74)
	elif next == Run.DASH:
		log_moves["DASH"] = log_moves.get("DASH",0)+1
		boss.glow = 0.5
		if not strafing: arena.audio.one_shot("patrol_cannon",-13,0.5)

func _end_charge() -> void:
	if charges > 0:
		charges -= 1
		_start_run()
	elif charge_pattern:
		charge_pattern = false
		arena._end_pattern()
	else:
		# Out of the pass and round again; late in the fight it fires as it comes about.
		side = -side
		_start(Move.BREAK,1.3)
		if boss.phase >= 3: fire_lances(2,0.5)

# A full loop along its own nose, as the jet's. It ends where it began, with the jet flown past.
func _fly_loop(dt: float, cruise: float) -> void:
	var angle := TAU*smoothstep(0.0,1.0,clampf(move_time/loop_seconds,0.0,1.0))
	pace = move_toward(pace,cruise*1.3,cruise*1.2*dt)
	spin = lerpf(spin,0.0,1.0-exp(-dt*3.6))
	boss.heading = wrapf(boss.heading+spin*dt,-PI,PI)
	var before: Vector3 = boss.position
	# Whatever climb it came in with eases out over the first of the loop.
	rise = move_toward(rise,0.0,30.0*dt)
	boss.position += (nose()*cos(angle)+Vector3.UP*(sin(angle)+rise/maxf(pace,1.0)))*pace*dt
	boss.rotation.x = angle
	_settle(before,dt,angle,0.0)
	if move_time < loop_seconds: return
	boss.rotation.x = 0.0
	if (boss.position-pilot.position).dot(jet_nose()) < -15.0 and to_jet().length() < 230.0: arena._begin_hunt()
	else: _start(Move.CLOSE,1.8)

# [speed, turn limit, height]
func _fly_hunt(dt: float, cruise: float) -> Array:
	var behind: float = (boss.position-pilot.position).dot(-jet_nose())
	var speed := cruise*(1.35 if to_jet().length() > 85.0 else 1.1)
	# In its last phase it brakes along with the jet, once: then it takes a loop or a turn to lose it.
	if boss.phase >= 3 and not matched and behind > 12.0 and pilot.speed < cruise*0.8:
		matched = true
		match_speed = 2.4
	match_speed = maxf(0.0,match_speed-dt)
	if match_speed > 0.0: speed = minf(speed,pilot.speed*0.95)
	return [speed,[0.5,0.58,0.64][boss.phase-1],pilot.position.y+(10.0 if behind > 30.0 else 26.0)]

# --- Shield ---
# The shell goes up as it comes round for a charge and drops once it is past. Nothing gets through,
# and it is as solid to the jet as the hull.
func _advance_shield(dt: float) -> void:
	var up := move == Move.CHARGE and not strafing and run != Run.EXTEND
	if up and shield <= 0.0:
		arena.audio.one_shot("launch",-15,0.62)
	shield = move_toward(shield,1.0 if up else 0.0,dt*(1.3 if up else 2.2))
	struck = maxf(0.0,struck-dt*3.0)
	shell.visible = shield > 0.0
	if not shell.visible: return
	# It builds from the nose back, and fades out all at once.
	shell_paint.set_shader_parameter("reveal",shield if up else 1.0)
	shell_paint.set_shader_parameter("strength",1.0 if up else shield)
	shell_paint.set_shader_parameter("struck",struck)

func shielded() -> bool:
	return shield > 0.55 and move == Move.CHARGE

func behind_shield(at: Vector3, share := 1.0) -> bool:
	return shielded() and ((boss.to_local(at)-SHIELD_CENTRE)/SHIELD).length() < share

# --- Lances ---
# A thin line shows each shot first, led to where the jet is going.
func spar(dt: float) -> void:
	if arena.clock < next_lance or move in [Move.VENT,Move.CHARGE,Move.LOOP]: return
	var gap := to_jet().length()
	if gap > 300.0: return
	# Light fire between patterns, from whichever end of the hull looks at the jet: there is no side of
	# the ship that is safe to sit on. Mostly the guns; from the second phase on, lances now and then.
	bursts += 1
	if boss.phase > 1 and bursts%3 == 0: fire_lances(boss.phase,0.5)
	else: arena.guns.open_fire([8,10,12][boss.phase-1],2 if boss.phase == 1 else 4)
	# With its squad about, the ship leaves most of the shooting to them.
	next_lance = arena.clock+[4.2,4.0,3.6][boss.phase-1]*(1.0 if arena.fleet.remaining == 0 else 1.8)

func fire_lances(count: int, apart: float) -> void:
	var n := 0
	for lance in lances:
		if n >= count: return
		if lance.age >= 0.0 or lance.delay > 0.0: continue
		lance.delay = 0.01+n*apart
		n += 1

func _aim(lance: Dictionary) -> void:
	var best := -INF
	var local: Vector3 = boss.to_local(pilot.position).normalized()
	for muzzle: Vector3 in MUZZLES:
		var score := muzzle.normalized().dot(local)
		if score > best:
			best = score
			lance.muzzle = muzzle
	var from: Vector3 = boss.transform*lance.muzzle
	var wait := LANCE_WARNING+LANCE_BURN*0.4
	var to: Vector3 = (pilot.position+arena.jet_velocity*wait)-(from+boss.velocity*wait)
	if to.length() < 1.0: to = nose()
	var up := Vector3.UP if absf(to.normalized().y) < 0.99 else Vector3.FORWARD
	lance.mount.basis = Basis.looking_at(to.normalized(),up)
	lance.age = 0.0
	lance.guide.show()
	lance.beam.hide()
	lance.hot.hide()
	lance.mount.show()
	arena.audio.one_shot("warning_beep",-22,1.4)

func _advance_lances(dt: float) -> void:
	for lance in lances:
		if lance.delay > 0.0:
			lance.delay -= dt
			if lance.delay <= 0.0:
				lance.delay = 0.0
				_aim(lance)
		if lance.age < 0.0: continue
		var was: float = lance.age
		lance.age += dt
		lance.mount.position = boss.transform*lance.muzzle
		if lance.age >= LANCE_WARNING+LANCE_BURN:
			lance.age = -1.0
			lance.mount.hide()
			continue
		if lance.age < LANCE_WARNING: continue
		if was < LANCE_WARNING:
			lance.guide.hide()
			lance.beam.show()
			lance.hot.show()
			arena.audio.one_shot("patrol_cannon",-16,1.5)
		# Swells and thins out again instead of switching on and off.
		var swell := sin(PI*clampf((lance.age-LANCE_WARNING)/LANCE_BURN,0.05,0.95))
		for rod in [lance.beam,lance.hot]: rod.scale = Vector3(maxf(0.25,swell),1.0,maxf(0.25,swell))
		var from: Vector3 = lance.mount.position
		var near := Geometry3D.get_closest_point_to_segment(pilot.position,from,from-lance.mount.basis.z*arena.BEAM_LENGTH)
		if near.distance_to(pilot.position) < LANCE_REACH: arena._strike(pilot.position.direction_to(boss.position))
