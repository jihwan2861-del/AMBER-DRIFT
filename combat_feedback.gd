extends Node3D

const FIRE_CLIPS := [
	preload("res://audio/flight/fire-01.wav"),
	preload("res://audio/flight/fire-02.wav"),
	preload("res://audio/flight/fire-03.wav"),
	preload("res://audio/flight/fire-04.wav"),
	preload("res://audio/flight/fire-05.wav"),
]
const HIT_CLIPS := [
	preload("res://audio/flight/hit-01.wav"),
	preload("res://audio/flight/hit-02.wav"),
	preload("res://audio/flight/hit-03.wav"),
	preload("res://audio/flight/hit-04.wav"),
	preload("res://audio/flight/hit-05.wav"),
]
const HURT_CLIPS := [
	preload("res://audio/flight/hurt-01.wav"),
	preload("res://audio/flight/hurt-02.wav"),
	preload("res://audio/flight/hurt-03.wav"),
]
const BREAKUP := preload("res://audio/amber/breakup.wav")
const DETONATION := preload("res://audio/amber/detonation.wav")
const Trail := preload("res://cannon_trail.gd")
# Reserve the main explosion even when a chain reaction fills the VFX budget.
const EFFECT_CHILD_LIMIT := 33 + 4 # Allow for the four persistent audio players.

var weapon_voice := AudioStreamPlayer.new()
var impact_voice := AudioStreamPlayer.new()
var hurt_voice := AudioStreamPlayer.new()
var blast_voice := AudioStreamPlayer.new()
var chip := CylinderMesh.new()
var fireball := QuadMesh.new()
var hull_flash := Trail.flash_mesh(3.0,Color("#ff8d2b"))
var heavy_flash := Trail.flash_mesh(10.0,Color("#73edff"))
var spark_fade := Gradient.new()
var flash_paint := StandardMaterial3D.new()
var ash := QuadMesh.new()
var ash_fade := Gradient.new()
var ash_growth := Curve.new()
var hit_delay := 0.0
var shake := 0.0
var shake_phase := 0.0
var smoke := CPUParticles3D.new()
var hit_tint := StandardMaterial3D.new()
var tinted := false
var white_flash := 0.0
const WHITE_FLASH := 0.1
@onready var drones = get_node("../Drones")
@onready var aircraft = get_node("../Aircraft")

func _ready() -> void:
	_setup_voice(weapon_voice,FIRE_CLIPS,-8.0)
	_setup_voice(impact_voice,HIT_CLIPS,-8.2)
	_setup_voice(hurt_voice,HURT_CLIPS,-3.9)
	add_child(blast_voice)
	_build_impact_art()
	get_node("../Shots").fired.connect(_fired)
	get_node("../Drones").impact.connect(_impact)
	get_node("../Drones").rounds.dispelled.connect(_spark)
	get_node("../Drones").missiles.fizzled.connect(_spark)
	get_node("../Drones").player_hit.connect(_player_hit)
	_build_smoke()
	hit_tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hit_tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hit_tint.render_priority = 1

func _build_impact_art() -> void:
	# The wide (+Y) end leads each spark. The narrow end trails along its velocity.
	chip.top_radius = 0.067
	chip.bottom_radius = 0.012
	chip.height = 1.35
	chip.radial_segments = 5
	chip.rings = 0
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	chip.material = paint
	spark_fade.set_color(0,Color.WHITE)
	spark_fade.set_color(1,Color("#ff501000"))
	spark_fade.add_point(0.26,Color("#fff8da"))
	spark_fade.add_point(0.66,Color("#ffa445ce"))

	# Share one soft falloff between the brief light and the longer smoke puffs.
	var falloff := GradientTexture2D.new()
	falloff.width = 64
	falloff.height = 64
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5,0.5)
	falloff.fill_to = Vector2(1.0,0.5)
	falloff.gradient = Gradient.new()
	falloff.gradient.set_color(0,Color.WHITE)
	falloff.gradient.set_color(1,Color(1,1,1,0))
	falloff.gradient.add_point(0.48,Color(1,1,1,0.39))
	falloff.gradient.add_point(0.78,Color(1,1,1,0.06))
	flash_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_paint.vertex_color_use_as_albedo = true
	flash_paint.albedo_texture = falloff
	flash_paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flash_paint.billboard_keep_scale = true
	ash.material = flash_paint.duplicate()
	flash_paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ash_fade.set_color(0,Color("#ff983500"))
	ash_fade.set_color(1,Color("#73778600"))
	ash_fade.add_point(0.19,Color("#ba614439"))
	ash_fade.add_point(0.43,Color("#433c4967"))
	ash_fade.add_point(0.70,Color("#5552613f"))
	ash_growth.add_point(Vector2(0,0.24))
	ash_growth.add_point(Vector2(1,1))

func _warm_flash(at: Vector3, width: float) -> void:
	if get_child_count() >= EFFECT_CHILD_LIMIT: return
	var camera := get_viewport().get_camera_3d()
	if camera:
		# Keep nearby hits localized, including impacts on the player's own airframe.
		width = minf(width, -camera.to_local(to_global(at)).z * 0.42)
		if width <= 0.0: return
	var light := Sprite3D.new()
	light.layers = 2
	light.texture = flash_paint.albedo_texture
	light.material_override = flash_paint
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.pixel_size = width / light.texture.get_width()
	light.modulate = Color("#ff9e4390")
	light.position = at
	add_child(light)
	var anim := light.create_tween().set_parallel()
	anim.tween_property(light,"modulate:a",0.0,0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	anim.tween_property(light,"scale",Vector3.ONE*1.35,0.16)
	anim.chain().tween_callback(light.queue_free)

func _blast_smoke(at: Vector3, width: float) -> void:
	if get_child_count() >= EFFECT_CHILD_LIMIT: return
	var cloud := CPUParticles3D.new()
	cloud.layers = 2
	cloud.emitting = false
	cloud.mesh = ash
	cloud.amount = 5
	cloud.lifetime = 0.92
	cloud.lifetime_randomness = 0.18
	cloud.direction = Vector3.UP
	cloud.spread = 100
	cloud.gravity = Vector3.UP*3.2
	cloud.initial_velocity_min = width*0.18
	cloud.initial_velocity_max = width*0.52
	cloud.scale_amount_min = width*0.75
	cloud.scale_amount_max = width*1.15
	cloud.scale_amount_curve = ash_growth
	cloud.color_ramp = ash_fade
	_emit_once(cloud,at)

# Sparks and a hot flash on the jet's skin, on the side the round came from, plus a hard shake.
func _player_hit(at: Vector3, from: Vector3) -> void:
	hurt_voice.play()
	var skin := at+from*1.6
	_warm_flash(skin,4.0)
	_burst(skin,0.85,Color("#ffb05c"),0.35)
	_burst(skin,0.6,Color.WHITE,0.35)
	_impact_flash(skin,hull_flash)
	shake = maxf(shake,0.8)
	white_flash = WHITE_FLASH

# Trailing smoke once the hull is low: dark puffs with a flicker of fire at the source.
func _build_smoke() -> void:
	var puff := SphereMesh.new()
	puff.radius = 0.55
	puff.height = 1.1
	puff.radial_segments = 6
	puff.rings = 3
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = paint
	smoke.mesh = puff
	smoke.amount = 90
	smoke.lifetime = 1.1
	smoke.emitting = false
	smoke.local_coords = false
	smoke.spread = 25
	smoke.direction = Vector3.UP
	smoke.gravity = Vector3.UP*2.5
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 3.0
	smoke.scale_amount_min = 0.7
	smoke.scale_amount_max = 1.2
	var growth := Curve.new()
	growth.add_point(Vector2(0,0.6))
	growth.add_point(Vector2(1,3.2))
	smoke.scale_amount_curve = growth
	var ramp := Gradient.new()
	ramp.set_color(0,Color("#ffb050d0"))
	ramp.set_color(1,Color(0.55,0.56,0.6,0.0))
	ramp.add_point(0.08,Color(0.2,0.2,0.23,0.8))
	ramp.add_point(0.5,Color(0.38,0.39,0.42,0.45))
	smoke.color_ramp = ramp
	smoke.layers = 2
	add_child(smoke)

func _spark(at: Vector3) -> void:
	_burst(at,0.8,Color.WHITE)

func _physics_process(dt: float) -> void:
	hit_delay = maxf(0,hit_delay-dt)
	var damaged: bool = drones.hull > 0 and aircraft.visible and drones.critical_hull()
	smoke.emitting = damaged
	if damaged: smoke.global_position = aircraft.global_position+aircraft.global_basis.z*2.6
	# One short white flash on the jet when it is hit.
	white_flash = maxf(0.0,white_flash-dt)
	var flashing: bool = white_flash > 0.0
	if flashing: hit_tint.albedo_color = Color(1,1,1,0.85*white_flash/WHITE_FLASH+0.15)
	if flashing != tinted:
		tinted = flashing
		for part in aircraft.visual.find_children("*","MeshInstance3D",true,false):
			part.material_overlay = hit_tint if flashing else null
	shake *= exp(-dt*10.0)
	shake_phase = fmod(shake_phase+dt*47.0, TAU*100)

func _setup_voice(voice: AudioStreamPlayer, clips: Array, gain: float) -> void:
	var variations := AudioStreamRandomizer.new()
	variations.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	variations.random_pitch = 1.025
	for clip in clips:
		variations.add_stream(-1,clip)
	voice.stream = variations
	voice.volume_db = gain
	voice.max_polyphony = 3
	add_child(voice)

func _fired() -> void:
	weapon_voice.play()

func _impact(at: Vector3, heavy: bool, destroyed: bool, boss: bool) -> void:
	if heavy:
		_burst(at,2.3,Color("#baf7ff"),0.61)
	if destroyed:
		blast_voice.stream = DETONATION if boss else BREAKUP
		blast_voice.pitch_scale = randf_range(0.94,1.05)
		blast_voice.volume_db = -6.0 if boss else -10.0
		blast_voice.play()
		shake = maxf(shake,1.0 if boss else 0.5)
		var width := (24.0 if boss else 9.0) * (1.55 if heavy else 1.0)
		_explosion(at,width)
		_warm_flash(at,width*1.8)
		_blast_smoke(at,width)
		if not heavy:
			_burst(at,1.85,Color("#ffeba2"))
		if boss:
			for i in 3:
				var offset := Vector3(randf_range(-7,7),randf_range(0,3),randf_range(-9,9))
				get_tree().create_timer(0.09*(i+1)).timeout.connect(_explosion.bind(at+offset,15.0))
	elif hit_delay <= 0 or heavy:
		_warm_flash(at,12.0 if heavy else 6.0)
		if heavy:
			_impact_flash(at,heavy_flash)
		else:
			_burst(at,1.0,Color("#ffe295"))
		if hit_delay <= 0:
			impact_voice.play()
		hit_delay = 0.045
		shake = maxf(shake,0.27 if heavy else 0.09)

func _impact_flash(at: Vector3, art: QuadMesh) -> void:
	if get_child_count() >= EFFECT_CHILD_LIMIT: return
	var flash := Trail.flash_node(art)
	flash.position = at
	add_child(flash)
	var anim := flash.create_tween()
	anim.tween_property(flash,"scale",Vector3.ONE*0.01,0.14)
	anim.tween_callback(flash.queue_free)

func _explosion(at: Vector3, width: float) -> void:
	var sprite := MeshInstance3D.new()
	sprite.mesh = fireball
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://fireball.gdshader")
	sprite.material_override = paint
	sprite.scale = Vector3.ONE * width * 1.32
	sprite.layers = 2
	sprite.position = at
	add_child(sprite)
	var anim := sprite.create_tween()
	anim.tween_method(func(t: float): paint.set_shader_parameter("age",t),0.0,1.0,0.72)
	anim.tween_callback(sprite.queue_free)

func _burst(at: Vector3, strength: float, tint: Color, size := 1.0) -> void:
	if get_child_count() >= EFFECT_CHILD_LIMIT: return
	var burst := CPUParticles3D.new()
	burst.emitting = false
	burst.amount = roundi(11*strength)
	burst.lifetime = 0.23+0.14*strength
	burst.lifetime_randomness = 0.32
	burst.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY,true)
	burst.spread = 180
	burst.gravity = Vector3.DOWN*14
	burst.initial_velocity_min = 9.0
	burst.initial_velocity_max = 17.0+strength*6
	burst.scale_amount_min = strength*0.55*size
	burst.scale_amount_max = strength*size
	burst.color = tint
	burst.color_ramp = spark_fade
	burst.layers = 2
	burst.mesh = chip
	_emit_once(burst,at)

func _emit_once(effect: CPUParticles3D, at: Vector3) -> void:
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effect.one_shot = true
	effect.explosiveness = 1.0
	effect.position = at
	add_child(effect)
	effect.finished.connect(effect.queue_free)
	effect.emitting = true
