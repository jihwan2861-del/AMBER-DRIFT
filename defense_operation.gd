extends RefCounted
## M02: adaptive raid schedule. The station takes damage only from projectiles
## that actually reach it. Defeated aircraft and expended sorties are distinct.
const Layout := preload("res://maps/coast/defense_layout.gd")
const Station := preload("res://maps/coast/power_station.gd")
const Fleet := preload("res://drones.gd")
const Kind := Fleet.Kind
const CENTER := Vector3(Layout.STATION.x,Station.CORE_HEIGHT,Layout.STATION.y)
const ATTACK_RANGE := 235.0
const SPEED := [43.0,54.0,39.0]
const DIRECTION := ["북","동","서","남"]
# Time since launch, approach axis, offset in degrees, aircraft.
const WAVES := [
	[[3,0,0,Kind.SCOUT],[12,0,18,Kind.SCOUT],[21,0,-16,Kind.RAIDER]],
	[[33,1,0,Kind.SCOUT],[42,1,-24,Kind.RAIDER],[51,1,17,Kind.HEAVY]],
	[[63,2,-8,Kind.HEAVY],[71,2,25,Kind.SCOUT],[79,3,10,Kind.RAIDER],[87,2,-28,Kind.SCOUT]],
	[[99,3,-18,Kind.HEAVY],[106,3,15,Kind.SCOUT],[113,0,-10,Kind.RAIDER],
	 [120,1,12,Kind.HEAVY],[127,2,-6,Kind.RAIDER]],
]
var game
var pilot
var fleet: Fleet
var station: Station
var integrity := 100
var wave := 0
var sent := 0
var schedule_shift := 0.0
var next_raid: Array:
	get:
		var raid: Array
		if wave > 0 and sent < WAVES[wave-1].size():
			raid = WAVES[wave-1][sent].duplicate()
		elif wave < WAVES.size():
			raid = WAVES[wave][0].duplicate()
		else: return []
		raid[0] -= schedule_shift
		return raid
var urgent: Fleet.Drone
var seconds_to_fire := INF
var hit_left := 0.0
var message := ""
var message_left := 0.0

func start(flight) -> void:
	game = flight
	pilot = game.get_node("View/Aircraft")
	fleet = game.get_node("View/Drones")
	fleet.suspended = true
	pilot.position = Vector3(Layout.ENTRY.x,124,Layout.ENTRY.y)
	station = Station.new()
	station.name = "PowerStation"
	station.position = Vector3(Layout.STATION.x,0,Layout.STATION.y)
	game.get_node("View/World").add_child(station)
	_say("발전소로 향하는 적기를 요격하세요",5.0)

func _say(text: String, duration := 3.0) -> void:
	message = text
	message_left = duration

func objective() -> String:
	return "발전소   %d%%     공습   %d / %d" % [integrity,maxi(1,wave),WAVES.size()]

func _dispatch() -> void:
	var raid := next_raid
	if raid.is_empty(): return
	var wait: float = raid[0]-game.survival_seconds
	if wave > 0 and urgent == null and fleet.rounds.rounds.is_empty() and wait > 3.0:
		schedule_shift += wait-3.0
		return
	if wait > 0.0: return
	var new_wave: bool = wave == 0 or sent == WAVES[wave-1].size()
	var direction: int = raid[1]
	var xz := Layout.approach(Layout.BEARINGS[direction]+raid[2])
	var at := Vector3(xz.x,108.0 if new_wave else 108.0+(sent%3)*18.0,xz.y)
	var jet := fleet.deploy_raider(raid[3],at,pilot)
	if not jet: return
	jet.forward = Vector3(at.x,0,at.z).direction_to(station.position)
	jet.velocity = jet.forward*SPEED[jet.kind]
	jet.rotation.y = atan2(-jet.forward.x,-jet.forward.z)
	jet.fire_delay = 0.0
	jet.timer = 0.0
	if new_wave:
		wave += 1
		sent = 0
		game.get_node("View/Audio").one_shot("lock",-17)
		if wave > 1:
			_say("최종 공습  ·  사방에서 적기 접근" if wave==WAVES.size() else "%d차 공습  ·  발전소 %s쪽에서 접근" % [wave,DIRECTION[direction]])
	sent += 1

func _attack(jet: Fleet.Drone, dt: float) -> void:
	jet.flash = maxf(0.0,jet.flash-dt)
	jet.paint.albedo_color = Color(2.5,2.5,2.5) if jet.flash > 0 else Color.WHITE
	jet.position += jet.velocity*dt
	if jet.position.distance_squared_to(pilot.position) < 12.25:
		fleet.player_hit_from_arena(pilot,pilot.position.direction_to(jet.position))
		fleet.impact.emit(jet.position,false,true,false)
		fleet._retire(jet)
		return
	if jet.passing:
		jet.extension -= dt
		if jet.extension <= 0.0: fleet._retire(jet)
		return
	var gap := (station.position-jet.position).dot(jet.forward)
	var eta: float = maxf(0.0,(gap-ATTACK_RANGE)/SPEED[jet.kind])
	if gap <= ATTACK_RANGE:
		jet.fire_delay -= dt
		if jet.fire_delay <= 0.0:
			var muzzle := jet.position+jet.forward*3.0
			var shot := fleet.rounds.fire_patrol(muzzle,muzzle.direction_to(CENTER),jet.kind)
			shot.set_meta("station_damage",6 if jet.kind == Kind.HEAVY else 4)
			fleet.rounds.muzzle_flash(muzzle,jet.kind)
			jet.fire_delay = 0.55
			jet.timer += 1.0
			if jet.timer >= 3.0:
				jet.passing = true
				jet.velocity += Vector3.UP*16.0
				jet.rotation.x = atan2(16.0,SPEED[jet.kind])
				jet.extension = 9.0
				return
	if eta < seconds_to_fire:
		urgent = jet
		seconds_to_fire = eta

func _advance_rounds(dt: float) -> void:
	var rounds := fleet.rounds
	if rounds.advance(dt,pilot,game.get_node("View/World")):
		fleet.player_hit_from_arena(pilot,rounds.last_hit_from)
	for i in range(rounds.rounds.size()-1,-1,-1):
		var shot := rounds.rounds[i]
		if CENTER.distance_squared_to(shot.position)>24.0*24.0: continue
		integrity = maxi(0,integrity-int(shot.get_meta("station_damage")))
		station.set_integrity(integrity/100.0)
		fleet.impact.emit(shot.position,true,true,integrity==0)
		shot.queue_free()
		rounds.rounds.remove_at(i)
		if hit_left<=0.0: game.get_node("View/Audio").one_shot("warning_beep",-17)
		hit_left = 1.25
		if integrity == 0: return

func advance(dt: float) -> void:
	message_left = maxf(0.0,message_left-dt)
	hit_left = maxf(0.0,hit_left-dt)
	var offset: Vector3 = pilot.position-station.position
	var r := Vector2(offset.x,offset.z).length()
	if (r<37 and offset.y<Station.RING_HEIGHT) or (r<86 and offset.y<Station.DECK_HEIGHT):
		game._begin_crash("발전소 충돌",true)
		return
	_dispatch()
	urgent = null
	seconds_to_fire = INF
	for jet in fleet.drones:
		if jet.visible: _attack(jet,dt)
	_advance_rounds(dt)
	if fleet.hull <= 0: return # Flight handles the player's crash.
	if integrity == 0:
		game.operation.finish(false,"해상 발전소가 파괴됐다. 발전소에 가장 먼저 도달하는 적기부터 막아라.")
	elif wave == WAVES.size() and sent == WAVES.back().size() and urgent == null and fleet.rounds.rounds.is_empty():
		game.operation.finish(true)
