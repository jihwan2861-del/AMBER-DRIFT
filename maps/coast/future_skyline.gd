extends Node3D
## The endless sortie's landmarks: the waterfront district, the orbital elevator and the offshore
## power station, each from the story mission it belongs to. Set as the world's structure, so
## rounds and missiles stop at them.
const Lift := preload("res://maps/coast/elevator_layout.gd")
const Defense := preload("res://maps/coast/defense_layout.gd")
const Tower := preload("res://maps/coast/orbital_elevator.gd")
const District := preload("res://maps/coast/city_district.gd")
const Station := preload("res://maps/coast/power_station.gd")
const CLIMB_SECONDS := 90.0 # one trip of the passenger cabins

var tower := Tower.new()
var district := District.new()
var station := Station.new()
var clock := 0.0
var spire := Vector3.ZERO

func setup(world: Node3D) -> void:
	world.add_child(self)
	tower.position = Lift.ANCHOR
	add_child(tower)
	tower.setup()
	add_child(district)
	district.setup(world)
	district.liberate()
	station.position = Vector3(Defense.STATION.x,0,Defense.STATION.y)
	add_child(station)
	spire = world.spire
	world.structure = self

# The cabins ride up and come back down without stopping.
func advance(dt: float) -> void:
	clock += dt
	tower.set_progress(0.5-0.5*cos(clock*PI/CLIMB_SECONDS))

func collides(at: Vector3) -> bool:
	if tower.collides(at-tower.position) or district.collides(at): return true
	if at.y < spire.y+54.0 and Vector2(at.x-spire.x,at.z-spire.z).length() < 4.5: return true
	var offset := at-station.position
	var reach := Vector2(offset.x,offset.z).length()
	return (reach < 37.0 and offset.y < Station.RING_HEIGHT) or (reach < 86.0 and offset.y < Station.DECK_HEIGHT)

func occludes(from: Vector3, to: Vector3) -> bool:
	return tower.occludes(from-tower.position,to-tower.position)
