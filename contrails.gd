extends MultiMeshInstance3D
## The vapour that aircraft leave behind at their wingtips: the player's jet, every enemy, the boss
## and the wingmates. The tighter the turn, the thicker it is and the longer it lasts; afterwards it
## widens, sinks and breaks up where it was left.
##
## All of them share one mesh. Each instance is a short piece of one trail, written once, and the
## shader (contrails.gdshader) works out its age, so a sky full of trails costs next to nothing.
## An instance's transform carries the piece's two ends, the times they were left and its size; its
## colour and custom data carry the tip's velocity and the strength at each end.

const PIECES := 4096        # in the air at once, all aircraft together; the oldest make room
const HEADS := 96           # plus, for each tip, the piece it is still drawing
const PIECE_SECONDS := 0.05
const ROWS := 4             # cross-sections along a piece, which bends with the flight path
const JUMP := 700.0         # m/s; faster than this it was moved, not flown
const EASY_PULL := 14.0     # m/s2: up to here a trail stays at its faintest
const HARD_PULL := 85.0     # and from here it is at its thickest
const GRAVITY := Vector3(0,9.8,0)

class Wake:
	var body: Node3D
	var tips: Array         # in the body's own space
	var radius: float
	var faint: float        # strength in level flight
	var slots: Array[int] = []
	var drawn := false
	var at := PackedVector3Array()
	var speed := PackedVector3Array()
	var pull := PackedFloat32Array()
	# The last point fixed for each tip.
	var old_at := PackedVector3Array()
	var old_speed := PackedVector3Array()
	var old_strength := PackedFloat32Array()
	var old_time := 0.0

var wakes: Array[Wake] = []
var clock := 0.0
var flown := false
var next_piece := 0
var heads := 0
var paint := ShaderMaterial.new()

func _ready() -> void:
	paint.shader = preload("res://contrails.gdshader")
	paint.render_priority = -2 # behind smoke, rounds and blasts
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE*-20000.0,Vector3.ONE*40000.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _ribbon()
	multimesh.instance_count = HEADS+PIECES
	clear()

# UV: -1 or 1 across, 0 to 1 along.
func _ribbon() -> ArrayMesh:
	var corners := PackedVector3Array()
	var uv := PackedVector2Array()
	var white := PackedColorArray() # the instance's colour is multiplied into this
	var index := PackedInt32Array()
	for row in ROWS+1:
		for side in [-1.0,1.0]:
			corners.append(Vector3(side,0,row))
			uv.append(Vector2(side,float(row)/ROWS))
			white.append(Color.WHITE)
		if row == ROWS: break
		var n := row*2
		index.append_array([n,n+1,n+2,n+2,n+1,n+3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = white
	arrays[Mesh.ARRAY_INDEX] = index
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return ribbon

## Draws the trails of an aircraft from now on, whenever it is visible.
func follow(body: Node3D, tips: Array, radius := 0.4, faint := 0.2) -> void:
	for wake in wakes:
		if wake.body == body:
			wake.tips = tips
			return
	if heads+tips.size() > HEADS: return
	var wake := Wake.new()
	wake.body = body
	wake.tips = tips
	wake.radius = radius
	wake.faint = faint
	for tip in tips:
		wake.slots.append(heads)
		heads += 1
	for list in [wake.at,wake.speed,wake.old_at,wake.old_speed]: list.resize(tips.size())
	wake.pull.resize(tips.size())
	wake.old_strength.resize(tips.size())
	wakes.append(wake)

## Called for every step the player's jet flies. Trails hang still while it does not.
func sample(pilot: Node3D) -> void:
	# The airframe shakes on a boost; the vapour does not.
	follow(pilot,[pilot.visual.wingtip(-1.0),pilot.visual.wingtip(1.0)],0.3,0.3)
	flown = true

## Wipes every trail.
func clear() -> void:
	for i in multimesh.instance_count: _blank(i)
	for wake in wakes: wake.drawn = false

func _blank(slot: int) -> void:
	multimesh.set_instance_transform(slot,Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3(-1000,-1000,0)),Vector3.ZERO))

# Runs after everything has moved: the flight scene steps before its children.
func _physics_process(dt: float) -> void:
	if not flown: return
	flown = false
	clock += dt
	for i in range(wakes.size()-1,-1,-1):
		var wake := wakes[i]
		if is_instance_valid(wake.body) and wake.body.is_inside_tree(): _advance(wake,dt)
		elif wake.drawn: _let_go(wake)
	paint.set_shader_parameter("now",clock)

func _advance(wake: Wake, dt: float) -> void:
	if not wake.body.is_visible_in_tree():
		if wake.drawn: _let_go(wake)
		return
	var pose := wake.body.global_transform
	if wake.drawn and (pose*(wake.tips[0] as Vector3)).distance_to(wake.at[0]) > JUMP*dt: _let_go(wake)
	var begun := wake.drawn
	var fix := clock-wake.old_time >= PIECE_SECONDS-0.001
	for k in wake.tips.size():
		var at: Vector3 = pose*(wake.tips[k] as Vector3)
		if not begun:
			wake.speed[k] = Vector3.ZERO
			wake.pull[k] = 0.0
		else:
			var speed := (at-wake.at[k])/dt
			if wake.speed[k] == Vector3.ZERO:
				wake.speed[k] = speed
				wake.old_speed[k] = speed
			# What the wing has to carry: its turn and roll, on top of the aircraft's weight.
			var pull := ((speed-wake.speed[k])/dt+GRAVITY).length()
			wake.pull[k] = lerpf(wake.pull[k],minf(pull,HARD_PULL*1.4),1.0-exp(-dt/0.14))
			wake.speed[k] = speed
		wake.at[k] = at
		var strength := lerpf(wake.faint,1.0,smoothstep(EASY_PULL,HARD_PULL,wake.pull[k]))
		if begun:
			_write(wake.slots[k],wake,k,strength)
			if fix:
				_write(HEADS+next_piece,wake,k,strength)
				next_piece = (next_piece+1)%PIECES
		if fix or not begun:
			wake.old_at[k] = at
			wake.old_speed[k] = wake.speed[k]
			wake.old_strength[k] = strength
	if fix or not begun: wake.old_time = clock
	wake.drawn = true

# The aircraft is gone: what it was drawing stays in the air with the rest.
func _let_go(wake: Wake) -> void:
	for k in wake.tips.size():
		multimesh.set_instance_transform(HEADS+next_piece,multimesh.get_instance_transform(wake.slots[k]))
		multimesh.set_instance_color(HEADS+next_piece,multimesh.get_instance_color(wake.slots[k]))
		multimesh.set_instance_custom_data(HEADS+next_piece,multimesh.get_instance_custom_data(wake.slots[k]))
		next_piece = (next_piece+1)%PIECES
		_blank(wake.slots[k])
	wake.drawn = false

func _write(slot: int, wake: Wake, k: int, strength: float) -> void:
	var a := wake.old_speed[k]
	var b := wake.speed[k]
	multimesh.set_instance_transform(slot,Transform3D(Basis(wake.old_at[k],wake.at[k],Vector3(wake.old_time,clock,wake.radius)),Vector3(wake.slots[k],0,0)))
	multimesh.set_instance_color(slot,Color(a.x,a.y,a.z,wake.old_strength[k]))
	multimesh.set_instance_custom_data(slot,Color(b.x,b.y,b.z,strength))
