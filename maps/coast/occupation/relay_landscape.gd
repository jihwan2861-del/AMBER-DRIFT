extends Node3D
## Scenic layer for M01, in the same world coordinates as RelayRoute.
const Freight := preload("res://maps/coast/occupation/freight_line.gd")
const Dawn := preload("res://maps/coast/occupation/dawn.gd")
const Dock := preload("res://maps/coast/occupation/cliff_dock.gd")
const Carrier := preload("res://maps/coast/occupation/sky_carrier.gd")
const Pipes := preload("res://maps/coast/occupation/conduits.gd")
const STATION := Vector3(-440,675,-1400)
var carrier: MeshInstance3D
const BERTH := Transform3D(Basis(Vector3(0.9171208,0,-0.3986093),Vector3.UP,Vector3(0.3986093,0,0.9171208)),Vector3(-2059,0,-894))
const BRIDGE := Transform3D(Basis(Vector3(0.98006658,0,0.19866933),Vector3.UP,Vector3(-0.19866933,0,0.98006658)),Vector3(-1976,0,-883))
var shuttle: MeshInstance3D
var weather := Dawn.new()
var elapsed := 0.0

func build(world: Node3D) -> void:
	name = "OccupiedCoast"
	world.add_child(self)
	weather.apply(world)
	world.terrain.set_shader_parameter("dock_frame",Vector4(BERTH.origin.x,BERTH.origin.z,BERTH.basis.x.x,BERTH.basis.x.z))
	Dock.new().build(self,BERTH)
	carrier = Carrier.new().build(self,Transform3D(Basis(Vector3.UP,-0.782),STATION))
	Pipes.new().follow(self,world,3,1,0.17,0.73,58.0)
	Pipes.new().follow(self,world,4,1,0.03,0.78,79.0)
	Pipes.new().follow(self,world,4,-1,0.08,0.55,69.0)
	Pipes.new().follow(self,world,5,-1,0.16,0.92,68.0)
	Pipes.new().follow(self,world,7,1,0.08,0.78,55.0)
	Pipes.new().follow(self,world,9,-1,0.28,0.96,73.0)
	var bridge := Freight.new().build(self,BRIDGE)
	shuttle = Freight.new().train(bridge)
	advance(0.0)

func advance(delta: float) -> void:
	elapsed += delta
	weather.advance(elapsed)
	shuttle.position.x = 269.0*sin((elapsed-66.0)*0.094)
	var drift := 225.0*sin((elapsed-66.0)/225.0)
	carrier.position = STATION + Vector3(-2.65*drift,3.0*sin(elapsed*0.24),-1.76*drift)
