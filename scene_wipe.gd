extends CanvasLayer

const COVER_SECONDS := 0.25
const REVEAL_SECONDS := 0.30
var busy := false
var curtain := Polygon2D.new()
var progress := 0.0

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	curtain.color = Color.BLACK
	add_child(curtain)
	hide()
	get_viewport().size_changed.connect(_resize)

func _resize() -> void:
	if busy: _slide(progress)

func _slide(value: float) -> void:
	progress = value
	var size := get_viewport().get_visible_rect().size
	var skew := size.y * 0.13
	var span := size.x + skew + 2.0
	var right := span * value
	var left := right - span
	curtain.polygon = PackedVector2Array([
		Vector2(left,-1), Vector2(right,-1),
		Vector2(right-skew,size.y+1), Vector2(left-skew,size.y+1)
	])

func _input(_event: InputEvent) -> void:
	if busy: get_viewport().set_input_as_handled()

func _animate(from: float, to: float, duration: float) -> void:
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_slide,from,to,duration)
	await tween.finished

func go(path: String, sortie := false) -> void:
	if busy: return
	busy = true
	var tree := get_tree()
	var was_paused := tree.paused
	tree.paused = true
	_slide(0.0)
	show()
	await _animate(0.0,1.0,COVER_SECONDS)
	await RenderingServer.frame_post_draw
	var result := tree.change_scene_to_file(path)
	if result == OK:
		await tree.scene_changed
		await RenderingServer.frame_post_draw
	else:
		push_error("Scene load failed: %s (%s)" % [path,error_string(result)])
		var scene := tree.current_scene
		if scene and "busy" in scene: scene.set("busy",false)
	if sortie and result == OK:
		var intro := preload("res://sortie_intro.gd").new()
		add_child(intro)
		intro.setup(Campaign.mission)
		curtain.hide()
		await intro.tree_exited
		curtain.show()
	else:
		await _animate(1.0,2.0,REVEAL_SECONDS)
	hide()
	tree.paused = was_paused
	busy = false

func retry() -> void:
	go(get_tree().current_scene.scene_file_path)
