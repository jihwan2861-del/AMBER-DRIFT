extends RefCounted

signal quest_completed

enum Step { MOUSE, STRAFE, BOOST, BRAKE, DODGE, TAIL, MISSILE, COMBAT }

const CONTROL_SECONDS := 3.0
const FEEDBACK_TIME := 1.5
const RECOVERY_TIME := 4.0 - FEEDBACK_TIME
const TAIL_HOLD_TIME := 0.5
# Key, action, instruction, condition, progress goal, confirmation.
const QUESTS := [
	["마우스","마우스로 조향","마우스를 총 3초간 움직여 기수를 돌리세요.","조향",CONTROL_SECONDS,"조향 확인. 이번에는 기수를 유지하고 옆으로 움직여 봐."],
	["A / D","좌우 이동","A 또는 D를 총 1.5초간 누르세요.","좌우 이동",1.5,"좌우 이동 확인. 다음은 속도 조절이야."],
	["Shift","부스트","Shift를 총 3초간 눌러 가속하세요.","부스트",CONTROL_SECONDS,"부스트 확인. 이제 속도를 줄여 봐."],
	["Space","감속","Space를 총 1.5초간 눌러 감속하세요.","감속",1.5,"감속 확인. 다음은 적의 공격을 피하는 훈련이야."],
	["Q / E","기관포 회피","뒤에 적기가 붙었습니다. Q와 E가 밝아지면 둘 중 하나를 길게 누르세요.","좌우로 공격 회피",1.0,"회피 성공. 이번에는 추격기 뒤로 돌아가세요."],
	["휠 ↑","꼬리잡기와 격추","뒤에 적기가 붙었어. 휠을 위로 빠르게 여러 칸 굴려 루프해.","꼬리를 잡고 적기 1대 격추",2.0,"격추 확인. 다음은 유도 미사일 훈련이야."],
	["우클릭","유도 미사일","적기를 정면에 두고 록온되면 우클릭으로 미사일을 발사하세요.","미사일 한 발 발사",1.0,"발사 확인. 자유전투에서는 두 무기를 모두 사용할 수 있습니다."],
	["좌클릭 / 우클릭","자유전투","기관포와 유도 미사일을 자유롭게 사용해 적기 3대를 격추하세요.","적기 격추",3.0,"훈련 완료."],
]

var step := Step.MOUSE
var held := 0.0
var feedback_left := 0.0
var age := 0.0
var finished := false
var loop_complete := false
var tail_hold := 0.0

func tick(delta: float) -> void:
	age += delta
	if feedback_left <= 0.0: return
	feedback_left = maxf(0.0,feedback_left-delta)
	if feedback_left > 0.0: return
	step = (step+1) as Step
	held = 0.0
	age = 0.0

func practice_controls(steer: Vector2, delta: float) -> void:
	if step >= Step.DODGE or feedback_left > 0.0: return
	var active := false
	match step:
		Step.MOUSE: active = steer.length() > 0.08
		Step.STRAFE: active = Input.is_physical_key_pressed(KEY_A) != Input.is_physical_key_pressed(KEY_D)
		Step.BOOST: active = Input.is_physical_key_pressed(KEY_SHIFT)
		Step.BRAKE: active = Input.is_physical_key_pressed(KEY_SPACE)
	if active: held += delta # letting go keeps what was done
	if held >= QUESTS[step][4]: complete_action()

func preparing_next() -> bool:
	return step != Step.COMBAT and feedback_left > 0.0 and feedback_left <= RECOVERY_TIME

func track_tail(delta: float, loop_finished: bool, in_position: bool) -> void:
	if held > 0.0 or feedback_left > 0.0: return
	loop_complete = loop_complete or loop_finished
	if not loop_complete: return
	tail_hold = tail_hold+delta if in_position else 0.0
	if tail_hold >= TAIL_HOLD_TIME: held = 1.0

func can_fire() -> bool:
	return step == Step.TAIL and held == 1.0 and feedback_left == 0.0

func target_destroyed() -> void:
	if not can_fire(): return
	held = 2.0
	feedback_left = FEEDBACK_TIME+RECOVERY_TIME
	quest_completed.emit()


# The dodge drill as training_target.gd runs it: its stage, how far the aim has come, and what
# went wrong last time.
var dodge_stage := 0
var dodge_aim := 0.0
var dodge_note := ""

func complete_action() -> void:
	if feedback_left > 0.0: return
	held = QUESTS[step][4]
	feedback_left = FEEDBACK_TIME+RECOVERY_TIME
	quest_completed.emit()

func record_kills(kills: int) -> void:
	if finished or step != Step.COMBAT: return
	held = kills
	if held >= QUESTS[step][4]:
		finished = true
		quest_completed.emit()
