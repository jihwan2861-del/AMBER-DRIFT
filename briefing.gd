extends "res://menu_glass.gd"
## One clock drives both the map camera and the subtitles. After the last
## cue the map settles on the entire route until the pilot leaves or replays.
signal playback_changed(playing: bool)

const MapView := preload("res://operation_map.gd")
const REGIONS := ["서해안 협곡","남부 해상 발전소","해안 도시 상공","남부 해상 폭풍대","해안 상공  /  구름층 돌파"]
const INTRO := 0.82
const STEP := 3.25
const OUTRO := 0.9
const END := INTRO + 3 * STEP + OUTRO
var metrics := [
	["제한 고도","%d m" % MapView.Route.LIMIT,"이하"],
	["공습 횟수","04","회"],
	["제한 시간","%d" % MapView.City.BOSS_TIME,"초"],
	["신호 지점","03","곳"],
	["과열 시 피해","2","배"],
]
var cues := [
	[
		["협곡 진입","첫 표식부터 고도 %d m 이하를 유지하라." % MapView.Route.LIMIT],
		["중계 기지 %d곳 파괴" % MapView.Route.SITES.size(),"기지를 하나씩 파괴할 때마다 적기가 증원된다."],
		["해상 이탈","모든 기지를 파괴한 뒤 바다의 이탈 표식으로 향하라."],
	],
	[
		["발전소 방어","해안에 전력을 공급할 해상 발전소로 이동하라."],
		["첫 공습","북쪽에서 발전소로 접근하는 적기를 막아라."],
		["최종 공습","네 번째 공습은 사방에서 온다. 끝까지 발전소를 지켜라."],
	],
	[
		["구름 위로","고도 2,000 m에서 도심 상공의 적 기함에 접근하라."],
		["보호막 해제","기함이 보호막을 켜면 호위기 2대를 먼저 격추하라."],
		["도심 탈환","%d초 안에 기함을 격파해 항구를 열어라." % MapView.City.BOSS_TIME],
	],
	[
		["폭풍벽 진입","고도 2,000 m에서 돌풍에 대비하라. 번개가 구름을 밝힌다."],
		["신호 추적","신호 지점 세 곳을 순서대로 220 m 이내로 통과하라."],
		["폭풍의 눈","폭풍 중심으로 진입해 매복한 적 편대를 모두 격파하라."],
	],
	[
		["구름층 돌파","구름층을 뚫고 고도 %d m까지 상승하라." % MapView.Finale.ALTITUDE],
		["드레드노트 추격","드레드노트를 놓치지 말고 사격으로 체력을 깎아라."],
		["과열 공략","공격이 끝나면 드레드노트가 과열된다. 피해가 2배일 때 몰아쳐라."],
	],
]

var map: MapView
var board: Control
var mission := 0
var clock := END
var replay := false
var stage := 0
var progress := 0.0
var left: Control
var right: Control

func _ready() -> void:
	super()
	left = _pane(Vector2(137,73),_title)
	right = _pane(Vector2(823,73),_metric)

func begin(view: MapView, menu: Control, index: int, returning: bool) -> void:
	map = view
	board = menu
	mission = index
	board.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	left.queue_redraw()
	right.queue_redraw()
	show()
	# The board can resize while this layer is hidden. Re-evaluate glyph
	# rasterization on entry, after the menu has its final viewport scale.
	oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	replay = false
	clock = END if returning else 0.0
	_update()
	playback_changed.emit(clock < END)

func toggle() -> void:
	if clock < END:
		clock = END
	else:
		replay = true
		clock = 0.0
	_update()
	playback_changed.emit(clock < END)

func _process(delta: float) -> void:
	if clock >= END or not is_visible_in_tree(): return
	clock = minf(clock+delta,END)
	_update()
	if clock >= END: playback_changed.emit(false)

func _update() -> void:
	var t := maxf(0.0,clock-INTRO)/STEP
	stage = mini(3,floori(t))
	progress = minf(1.0,t-stage) if stage<3 else clampf((clock-INTRO-3*STEP)/OUTRO,0.0,1.0)
	var expand := smoothstep(0.0,INTRO,clock)
	if not replay:
		var slide := smoothstep(0.0,0.44,clock)
		board.position.x = -96.0*slide
		board.modulate.a = 1.0-slide
		board.visible = slide < 1.0
		modulate.a = smoothstep(0.42,INTRO,clock)
	map.follow(stage,progress,expand,replay)
	queue_redraw()

func _title() -> void:
	var spec: Array = Campaign.MISSIONS[mission]
	_text(left,Vector2(40,36),"MISSION  %02d" % (mission+1),18,GOLD,NUM)
	_text(left,Vector2(151,35),spec[1],14,INK)
	_text(left,Vector2(38,73),spec[0],29,INK)
	_text(left,Vector2(40,110),REGIONS[mission],15,DIM)

func _metric() -> void:
	var data: Array = metrics[mission]
	_text(right,Vector2(920,36),data[0],15,DIM,FACE,1.0)
	var suffix: String = data[2]
	var offset := FACE.get_string_size(suffix,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
	if not suffix.is_empty():
		_text(right,Vector2(920,72),suffix,18,INK,FACE,1.0)
		offset += 8.0
	_text(right,Vector2(920-offset,74),data[1],40,INK,NUM,1.0)
	if mission < Campaign.story_cleared:
		_text(right,Vector2(920,110),"최초 보상 수령 완료",14,DIM,FACE,1.0)
	else:
		_text(right,Vector2(844,110),"최초 완료 보상",14,DIM,FACE,1.0)
		_text(right,Vector2(920,111),"+%d CR" % Campaign.FIRST_CLEAR_REWARD,19,INK,NUM,1.0)

func _draw() -> void:
	if not map: return
	var alpha := smoothstep(0.0,0.055,progress) * (1.0-smoothstep(0.955,1.0,progress))
	var heading := "작전 목표"
	var subtitle: String = Campaign.MISSIONS[mission][2]
	if stage < 3:
		heading = cues[mission][stage][0]
		subtitle = cues[mission][stage][1]
		var count := "%02d  /  03" % (stage+1)
		var number_width := NUM.get_string_size(count,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		var title_width := FACE.get_string_size(heading,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		var x := 480-(number_width+title_width+16)*0.5
		_text(self,Vector2(x,405),count,16,Color(GOLD,alpha),NUM)
		_text(self,Vector2(x+number_width+16,405),heading,15,Color(GOLD,alpha))
	else:
		alpha = smoothstep(0.0,0.4,progress)
		_text(self,Vector2(480,405),heading,15,Color(GOLD,alpha),FACE,0.5)
	_text(self,Vector2(480,438+4*(1.0-alpha)),subtitle,20,Color(INK,alpha),FACE,0.5)
