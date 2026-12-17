extends Node

const SAVE := "user://amber_campaign.cfg"
const TITLE := "res://title.tscn"
const SETTINGS := "user://amber_settings.cfg"
const DEVELOPER_SLOT := 4
const DEVELOPER_SAVE := "user://amber_developer.cfg"
const DEVELOPER_SPEEDS := [1, 2, 4, 8]
var developer_mode := false
var developer_speed_index := 0
var _normal_physics_ticks := Engine.physics_ticks_per_second
var _normal_physics_steps := Engine.max_physics_steps_per_frame
var active_slot := 1
var volume := 80
var sensitivity := 1.7
var fullscreen := true # display mode: fullscreen or a window
# Flight-view pixel look: 0 strong (the original chunky look), 1 medium, 2 light, 3 off.
const PIXEL_EFFECTS := ["RETRO","LOW","MEDIUM","HIGH"]
const PIXEL_OFF := 3
var pixel_effect := PIXEL_OFF
signal pixel_effect_changed
var hangar_turned := false # the drag hint goes away once the jet has been turned
const HANGAR := "res://hangar.tscn"
const STORY := "res://story_flight.tscn"
const MISSIONS := [
	["새벽의 틈","저고도 침투","중계 기지 5곳 파괴 후 이탈","고도 120 m 이하로 협곡을 통과하라.\n기지를 파괴할 때마다 적기가 증원된다.\n5곳을 모두 파괴한 뒤 해상으로 이탈하라.","중계망 차단 성공. 서해안에 아군의 진입로가 열렸다."],
	["꺼지지 않는 빛","해상 방어","발전소 방어 · 공습 4회","탈환한 해안에 전력을 보낼 시간이다.\n적 편대가 해상 발전소로 향하고 있다.\n네 차례의 공습을 막아 전력을 지켜라.","전력 복구 완료. 점령된 해안 도시에서 구조 신호가 들어왔다."],
	["해안 도시 탈환전","고고도 제공 작전","적 기함 격파","적 기함이 항구 상공을 봉쇄했다.\n구름 위로 올라가\n기함을 격파해 대피로를 열어라.","해안 도시 탈환 성공. 아군이 항구를 열고 주민 대피를 시작했다."],
	["폭풍의 눈","신호 추적","신호 3곳 수신 후 매복 편대 격파","대피 선단을 쫓는 적 지휘기의 신호가\n폭풍 속으로 사라졌다.\n세 지점을 통과해 발신원을 찾고\n폭풍 중심의 매복 편대를 격파하라.","폭풍을 돌파했다. 선단은 무사하다. 구름 위에서 드레드노트의 위치를 확인했다."],
	["구름 너머","고고도 결전","드레드노트 격파","폭풍 속에서 잡은 신호가 선명해졌다.\n구름 위의 드레드노트를 추격하라.\n사격으로 체력을 깎고, 적의 공격이\n끝나 과열되면 피해가 2배로 들어간다.","드레드노트 격파. 통신이 복구되고 해안 전역을 되찾았다."],
]
var story_cleared := 0
var mission := 0
const FIRST_CLEAR_REWARD := 60

func complete_mission() -> int:
	if mission != story_cleared or mission >= MISSIONS.size(): return 0
	story_cleared += 1
	credits += FIRST_CLEAR_REWARD
	if _save(): return FIRST_CLEAR_REWARD
	story_cleared -= 1
	credits -= FIRST_CLEAR_REWARD
	return 0

const FREE_FLIGHT := "res://free_flight.tscn"
const INTRO_FREE_FLIGHT := "res://intro_free_flight.tscn"
const TRAINING := "res://training_flight.tscn"
const BOSS := "res://boss_flight.tscn"
const RACE_FIRST_REWARD := 40
const RACE_RECORD_REWARD := 20
# Airspeed as the instruments show it. The map is a few kilometres across and fights are close, so
# the jets really do 60 m/s or so; the dial reads what a fighter covering its own sky would.
const KMH := 1000.0/60.0

const AIRCRAFT := [
	# name, role · secondary, price, cruise speed, hull, guided secondary
	["케스트럴", "기동형 전투기 · 유도 미사일", 0, 60.0, 3, true],
	["멜린", "중량형 요격기 · 무유도 로켓", 100, 67.0, 4, false],
	["페레그린", "고속 요격기 · 유도 미사일", 150, 75.0, 2, true],
	["자이어팔콘", "중장갑 공격기 · 무유도 로켓", 200, 56.0, 6, false],
	["슈라이크", "전진익 전투기 · 유도 미사일", 0, 60.0, 3, true],
]
const GUNS := [
	["쌍열 기관포","정면 집중 사격",0],
	["확산 기관포","좌우로 퍼지는 4연장 기관포",85],
]
const STORES := [
	["기본 탄약 랙","기본 탄약 용량",0],
	["확장 탄약 랙","추가 예비탄 4발",75],
]
const Palette := preload("res://ui_palette.gd")
var ui_palette_index := 3
var tutorial_seen := false
var flight_upgrades := Vector3i.ZERO
var credits := 0
var owned: Array = ["air0","gun0","rack0"]
var aircraft := 0
var gun := 0
var rack := 0
var best_seconds := 0.0
var race_best := {} # course id -> best seconds
var best_kills := 0
var _legacy_boost_tank := 0 # Keep old duration purchases on disk for save compatibility.
var last_result := ""
var save_failed := false

func _ready() -> void:
	var preferences := ConfigFile.new()
	if preferences.load(SETTINGS)==OK:
		volume = clampi(preferences.get_value("audio","volume",80),0,100)
		sensitivity = clampf(preferences.get_value("input","sensitivity",1.7),0.25,3.0)
		fullscreen = bool(preferences.get_value("display","fullscreen",true))
		# Saved under a new name since the game dropped the pixel look: an older file's
		# "pixel_effect" is left behind, so everyone starts with it off.
		pixel_effect = clampi(int(preferences.get_value("display","pixel_look",PIXEL_OFF)),0,PIXEL_EFFECTS.size()-1)
		hangar_turned = bool(preferences.get_value("hints","hangar_turned",false))
	apply_audio()
	apply_display()
	if FileAccess.file_exists(SAVE): open_slot(1,false)

func apply_audio() -> void:
	AudioServer.set_bus_mute(0,volume==0)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(volume/100.0,0.001)))

# Fullscreen, or a centred window as large as 1920x1080 while fitting the screen.
# Launching with "-- --windowed" (test runs) keeps the window as it is.
func apply_display() -> void:
	if DisplayServer.get_name() == "headless" or "--windowed" in OS.get_cmdline_user_args(): return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var screen := DisplayServer.window_get_current_screen()
	var area := DisplayServer.screen_get_usable_rect(screen)
	var size := Vector2i(1920,1080)
	if size.x > area.size.x*0.9 or size.y > area.size.y*0.9:
		var fit := minf(area.size.x*0.9/1920.0,area.size.y*0.9/1080.0)
		size = Vector2i(roundi(1920*fit),roundi(1080*fit))
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(area.position+(area.size-size)/2)

func set_fullscreen(on: bool) -> void:
	fullscreen = on
	apply_display()
	save_settings()

func display_text() -> String:
	return "전체 화면" if fullscreen else "창 모드"

func set_pixel_effect(level: int) -> void:
	pixel_effect = posmod(level,PIXEL_EFFECTS.size())
	save_settings()
	pixel_effect_changed.emit()

func pixel_effect_text() -> String:
	return PIXEL_EFFECTS[pixel_effect]

func _input(event: InputEvent) -> void:
	if not developer_mode or SceneWipe.busy: return
	if not (event is InputEventKey and event.pressed and not event.echo): return
	match event.physical_keycode:
		KEY_BRACKETLEFT: _set_developer_speed(developer_speed_index - 1)
		KEY_BRACKETRIGHT: _set_developer_speed(developer_speed_index + 1)
		_: return
	get_viewport().set_input_as_handled()

func _set_developer_speed(index: int) -> void:
	developer_speed_index = clampi(index, 0, DEVELOPER_SPEEDS.size() - 1)
	var speed: int = DEVELOPER_SPEEDS[developer_speed_index]
	Engine.time_scale = float(speed)
	Engine.physics_ticks_per_second = _normal_physics_ticks * speed
	Engine.max_physics_steps_per_frame = _normal_physics_steps * speed

func enable_developer_mode() -> bool:
	var config := ConfigFile.new()
	config.set_value("campaign", "story_cleared", MISSIONS.size())
	config.set_value("campaign", "credits", 100000)
	config.set_value("display", "flight_guide_seen", true)
	if _write_slot(config, DEVELOPER_SLOT) != OK: return false
	developer_mode = true
	return true

func disable_developer_mode() -> void:
	developer_mode = false
	_set_developer_speed(0)

# F11 or Alt+Enter flips the display mode anywhere in the game.
func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo): return
	if event.physical_keycode == KEY_F11 or (event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER] and event.alt_pressed):
		set_fullscreen(not fullscreen)
		get_viewport().set_input_as_handled()

func save_settings() -> bool:
	apply_audio()
	var preferences := ConfigFile.new()
	preferences.set_value("audio","volume",volume)
	preferences.set_value("input","sensitivity",sensitivity)
	preferences.set_value("display","fullscreen",fullscreen)
	preferences.set_value("display","pixel_look",pixel_effect)
	preferences.set_value("hints","hangar_turned",hangar_turned)
	return preferences.save(SETTINGS)==OK

func slot_path(index: int) -> String:
	if index == DEVELOPER_SLOT: return DEVELOPER_SAVE
	return SAVE if index==1 else "user://amber_campaign_%d.cfg" % index

func delete_slot(index: int) -> Error:
	if index<1 or index>DEVELOPER_SLOT: return ERR_INVALID_PARAMETER
	var path := slot_path(index)
	var temporary := path+".tmp"
	if FileAccess.file_exists(temporary):
		var cleanup := DirAccess.remove_absolute(temporary)
		if cleanup != OK: return cleanup
	var result := DirAccess.remove_absolute(path)
	if result == OK and active_slot == index:
		active_slot = 0
	return result

func open_slot(index: int,fresh: bool) -> bool:
	if index<1 or index>DEVELOPER_SLOT or (fresh and index == DEVELOPER_SLOT): return false
	var config := ConfigFile.new()
	if not fresh and config.load(slot_path(index))!=OK: return false
	active_slot = index
	story_cleared = clampi(int(config.get_value("campaign","story_cleared",0)),0,MISSIONS.size())
	mission = mini(story_cleared,MISSIONS.size()-1)
	last_result = ""
	save_failed = false
	tutorial_seen = config.get_value("display","flight_guide_seen",false)
	ui_palette_index = clampi(int(config.get_value("display","palette",3)),0,Palette.THEMES.size()-1)
	flight_upgrades = config.get_value("free_flight","upgrades",Vector3i.ZERO)
	credits = maxi(0,int(config.get_value("campaign","credits",0)))
	best_seconds = maxf(0.0,float(config.get_value("free_flight","best_seconds",0.0)))
	best_kills = maxi(0,int(config.get_value("free_flight","best_kills",0)))
	race_best = config.get_value("races","best",{})
	_legacy_boost_tank = maxi(0,int(config.get_value("free_flight","boost_tank",config.get_value("survey","tank",0))))
	owned = config.get_value("campaign","owned",["air0","gun0","rack0"])
	aircraft = clampi(int(config.get_value("loadout","aircraft",0)),0,AIRCRAFT.size()-1)
	gun = clampi(int(config.get_value("loadout","gun",0)),0,GUNS.size()-1)
	rack = clampi(int(config.get_value("loadout","rack",0)),0,STORES.size()-1)
	return _save() if fresh else true

func _save() -> bool:
	if active_slot<1 or active_slot>DEVELOPER_SLOT: return false
	var config := ConfigFile.new()
	for field in ["credits","owned","story_cleared"]:
		config.set_value("campaign",field,get(field))
	for field in ["aircraft","gun","rack"]:
		config.set_value("loadout",field,get(field))
	config.set_value("display","palette",ui_palette_index)
	config.set_value("display","flight_guide_seen",tutorial_seen)
	config.set_value("free_flight","upgrades",flight_upgrades)
	config.set_value("free_flight","boost_tank",_legacy_boost_tank)
	config.set_value("free_flight","best_seconds",best_seconds)
	config.set_value("free_flight","best_kills",best_kills)
	config.set_value("races","best",race_best)
	save_failed = _write_slot(config, active_slot) != OK
	return not save_failed

func _write_slot(config: ConfigFile, index: int) -> Error:
	var path := slot_path(index)
	var temporary := path+".tmp"
	var error := config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary,path)
	return error

func select_palette(index: int) -> void:
	ui_palette_index = clampi(index,0,Palette.THEMES.size()-1)
	_save()

func owns_aircraft(index: int) -> bool:
	return AIRCRAFT[index][2]==0 or "air"+str(index) in owned

func equip(group: String, index: int, cost: int) -> bool:
	var key := group+str(index)
	var purchase := key not in owned
	if purchase and credits < cost: return false
	var property: String = {"air":"aircraft","gun":"gun","rack":"rack"}[group]
	var previous: int = get(property)
	if purchase:
		credits -= cost
		owned.append(key)
	set(property,index)
	if _save(): return true
	set(property,previous)
	if purchase:
		credits += cost
		owned.erase(key)
	return false

func flight_upgrade_price(slot: int) -> int:
	if slot < 0 or slot > 2: return -1
	return 20+flight_upgrades[slot]*10

func buy_flight_upgrade(slot: int) -> bool:
	var price := flight_upgrade_price(slot)
	if price < 0 or credits < price: return false
	credits -= price
	flight_upgrades[slot] += 1
	if _save(): return true
	flight_upgrades[slot] -= 1
	credits += price
	return false

func survival_text(seconds: float) -> String:
	var elapsed := floori(seconds+0.00001)
	return "생존 시간  %d분 %02d초" % [floori(elapsed/60.0),elapsed%60]

# Records a finished race and pays out: first clear of a course, or beating its record.
func finish_race(id: String, seconds: float) -> Dictionary:
	var previous: float = race_best.get(id,0.0)
	var first := previous <= 0.0
	var record := first or seconds < previous
	var reward := RACE_FIRST_REWARD if first else (RACE_RECORD_REWARD if record else 0)
	if record: race_best[id] = seconds
	credits += reward
	_save()
	return {"first":first,"record":record,"reward":reward,"best":race_best[id],"previous":previous}

# Compact record for headers: "BEST 03:25 / 12 KILLS".
static func best_short(seconds: float, kills: int) -> String:
	if seconds <= 0.0 and kills == 0: return "NO RECORD"
	var elapsed := floori(seconds+0.00001)
	return "BEST %02d:%02d / %d KILLS" % [floori(elapsed/60.0),elapsed%60,kills]

func best_text() -> String:
	if best_seconds <= 0.0 and best_kills == 0: return ""
	var elapsed := floori(best_seconds+0.00001)
	return "최고 기록  ·  생존 %d분 %02d초  ·  격추 %d대" % [floori(elapsed/60.0),elapsed%60,best_kills]

func end_flight(kills: int, seconds: float, bonus := 0) -> Dictionary:
	var before := {"credits":credits,"best_seconds":best_seconds,"best_kills":best_kills}
	var earned := kills*10+bonus
	credits += earned
	last_result = "%s   ·   격추 %d대   ·   +%d CR" % [survival_text(seconds),kills,earned]
	if bonus > 0: last_result += "  (보너스 %d)" % bonus
	var record := seconds > best_seconds or kills > best_kills
	best_seconds = maxf(best_seconds,seconds)
	best_kills = maxi(best_kills,kills)
	if record: last_result += "
최고 기록 갱신!"
	_save()
	before["earned"] = earned
	return before
