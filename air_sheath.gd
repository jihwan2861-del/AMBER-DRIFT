extends MeshInstance3D
## Wind wrapping the jet while it dashes: soft streaks of air peel off around the nose and
## slide back past it, bending the scenery seen through them (air_sheath.gdshader), so the
## jet looks to punch through the air. A dash kicking in swells the sheath and rushes the
## streaks for a moment.

const KICK_SECONDS := 0.5  # a kick's flare, from full to settled
const SPACING := 0.35      # shortest time between two kicks
const FORM_SECONDS := 0.08 # how quickly the sheath forms as a dash starts
const FADE_SECONDS := 0.4  # and how quickly it thins once the jet slows
const HOLD := 0.7          # strength while a dash holds; a kick adds the rest
const PACE := 2.0          # sheath lengths a second the streaks slide back; a kick rushes them
const RINGS := 18          # mesh rings from the point to the open back
const SIDES := 40          # mesh segments around
var kick_age := KICK_SECONDS
var level := 0.0     # eased dash strength, 0..1
var strength := 0.0  # what shows: 0 hidden, HOLD while dashing, up to 1 as a dash kicks in
var flow := 0.0      # how far the streaks have slid back, in sheath lengths
var enabled := true  # off while a crash or a results screen holds the view still (flight.gd)
var paint := ShaderMaterial.new()

func _init() -> void:
	paint.shader = preload("res://air_sheath.gdshader")
	# Drawn before every other see-through effect: the sheath repaints the scenery behind it
	# from a copy of the opaque scene, which would erase a shot's glow or smoke drawn first.
	# Before the cloud layer too (cloud_sea.gd), which that copy also lacks.
	paint.render_priority = -11
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

## Wraps the sheath around the airframe like a bow wave: blunt just ahead of the nose, a
## little wider than the wings at their tips and still widening a few meters past the
## nozzles, where a chase view sees the streaks leave the jet's outline.
func fit(visual: Node3D) -> void:
	var box := _bounds(visual)
	var tip: Vector3 = visual.wingtip(1.0)
	var front := box.position.z - 1.0
	var back := box.end.z + 3.0
	var half_width := maxf(-box.position.x, box.end.x) * 1.12
	var half_height := maxf(box.size.y * 0.55, half_width * 0.38)
	mesh = _shell(front, back, (tip.z - front) / (back - front), half_width, half_height, box.get_center().y)

## Flares the sheath unless a kick has only just happened; says whether it did.
func burst() -> bool:
	if kick_age < SPACING: return false
	kick_age = 0.0
	return true

func _process(dt: float) -> void:
	var pilot = get_parent()
	var dashing: bool = pilot.boosting
	var goal := 0.0
	if enabled: goal = 1.0 if dashing else clampf(pilot.speed_rush() * 1.6, 0.0, 1.0)
	level = move_toward(level, goal, dt / (FORM_SECONDS if goal > level else FADE_SECONDS))
	kick_age += dt
	var kick := pow(clampf(1.0 - kick_age / KICK_SECONDS, 0.0, 1.0), 2.0) if enabled else 0.0
	strength = minf(1.0, level * HOLD + kick * (1.0 - HOLD))
	visible = strength > 0.01
	if not visible: return
	flow += dt * PACE * (1.0 + 1.5 * kick)
	scale = Vector3.ONE * (1.0 + 0.08 * kick)
	paint.set_shader_parameter("strength", strength)
	paint.set_shader_parameter("flow", flow)
	paint.set_shader_parameter("kick", kick)

# The airframe's extent in its own space, over every mesh part.
func _bounds(visual: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var to_visual := Transform3D.IDENTITY
		var node: Node = part
		while node != visual:
			to_visual = (node as Node3D).transform * to_visual
			node = node.get_parent()
		var piece := to_visual * part.get_aabb()
		box = piece if first else box.merge(piece)
		first = false
	return box

# An open shell around the z axis, widening like a paraboloid from its blunt front: full
# size where the wingtips are, a little more at the back. UV runs around (x) and from front
# to back (y).
func _shell(front: float, back: float, tips: float, half_width: float, half_height: float, center_y: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS + 1:
		var along := float(ring) / RINGS
		var size := maxf(0.08, sqrt(along / tips))
		for side in SIDES + 1:
			var around := float(side) / SIDES
			tool.set_uv(Vector2(around, along))
			tool.add_vertex(Vector3(cos(around * TAU) * half_width * size, center_y + sin(around * TAU) * half_height * size, lerpf(front, back, along)))
	for ring in RINGS:
		for side in SIDES:
			var a := ring * (SIDES + 1) + side
			var b := a + SIDES + 1
			for corner in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(corner)
	tool.generate_normals()
	return tool.commit()
