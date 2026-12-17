extends Node3D
## The player's imported airframe and the stores of its loadout.
## Mount points come from the airframe's layout, so shots, missiles, exhaust and wingtip
## trails leave from where the parts are drawn.

signal refitted

const ART := preload("res://aircraft_art.gd")
const STORES := preload("res://aircraft_stores.gd")
const AIRFRAMES := [
	preload("res://art/jet/models/kestrel_stealth.glb"),
	preload("res://art/jet/models/merlin_A_tripo.glb"),
	preload("res://art/jet/models/peregrine_B_tripo.glb"),
	preload("res://art/jet/models/gyrfalcon_C_tripo.glb"),
	preload("res://art/jet/models/shrike.glb"),
]
# Tripo exports face +X at unit length. Native models already face -Z in metres.
const TRIPO_FITS := {
	1: {"length": 9.1, "offset": Vector3(0,0.75,-0.45)},
	2: {"length": 10.0, "offset": Vector3(0,0.97,-0.05)},
	3: {"length": 8.7, "offset": Vector3(0,0.81,-0.15)},
}
var fitted := Vector3i(-1,-1,-1)
var layout: Dictionary = ART.LAYOUT[0]
var paint: Material

func _init() -> void:
	var parked := StandardMaterial3D.new()
	parked.metallic = 0.1
	parked.roughness = 0.42
	parked.vertex_color_use_as_albedo = true
	paint = parked

func _ready() -> void:
	# Whoever owns the jet fits its loadout during setup; fall back to the starter jet.
	_fit_default.call_deferred()

func _fit_default() -> void:
	if fitted.x < 0: fit(0,0,0)

func fit(airframe: int, cannon: int, rack: int) -> void:
	var selection := Vector3i(airframe,cannon,rack)
	if fitted == selection: return
	fitted = selection
	layout = ART.LAYOUT[airframe]
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var hull := AIRFRAMES[airframe].instantiate() as Node3D
	if airframe in TRIPO_FITS:
		var placement: Dictionary = TRIPO_FITS[airframe]
		hull.rotation.y = PI * 0.5
		hull.scale = Vector3.ONE * placement.length
		hull.position = placement.offset
	for part in hull.find_children("*","MeshInstance3D",true,false):
		part.layers = 2
	add_child(hull)
	var store := "missile" if Campaign.AIRCRAFT[airframe][5] else "rockets"
	for side: float in [-1.0,1.0]:
		_add("gun",cannon_mount(side,false))
		if cannon == 1: _add("gun_heavy",cannon_mount(side,true))
		_add(store,secondary_mount(side))
		if rack == 1: _add("ammo",rack_mount(side))
	refitted.emit()

func cannon_mount(side: float, extra: bool) -> Vector3:
	return layout["cannon_extra" if extra else "cannon"]*Vector3(side,1,1)

func secondary_mount(side: float) -> Vector3:
	return layout["store"]*Vector3(side,1,1)

func rack_mount(side: float) -> Vector3:
	return layout["rack"]*Vector3(side,1,1)

func nozzles() -> Array:
	return layout["nozzles"]

func nozzle_radius() -> float:
	return layout["nozzle_radius"]

func wingtip(side: float) -> Vector3:
	return layout["wingtip"]*Vector3(side,1,1)

## Tops of the wheel struts for a parked jet: nose gear first.
func gear() -> Array:
	return layout["gear"]

func _add(part: String, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = STORES.mesh(part)
	node.material_override = paint
	node.position = at
	node.layers = 2
	add_child(node)
