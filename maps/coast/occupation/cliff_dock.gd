extends "res://maps/coast/occupation/yard_mesh.gd"
## Bluff-side rail service berth. Opening faces local +Z; its deck stands at y=80.
const PARKED := preload("res://art/jet/models/kestrel_stealth.glb")

func build(parent: Node3D,pose: Transform3D) -> MeshInstance3D:
	# A deep caisson follows the receding foot of the cliff.
	block(Vector3(0,-8,6),Vector2(80,54),Vector2(69,40),86,DARK,6,Vector2(0,-19))
	block(Vector3(0,72,-11),Vector2(77,38),Vector2(85,50),7,STEEL,5)
	box(Vector3(0,79,-9),Vector3(85,1.98,48),DARK,DUCTS)
	block(Vector3(0,100,-16),Vector2(78,40),Vector2(68,32),8,STEEL,5)
	box(Vector3(0,100,2.9),Vector3(61,2.2,6),CARBON,VENTS)
	box(Vector3(0,78,14.9),Vector3(75,0.68,0.46),OCHRE,CAUTION)
	# Inner dock walls and recessed bay. A lit inner bulkhead backlights the plane.
	face(Vector3(-32,101,-19),Vector3(32,101,-19),Vector3(32,79,-19),Vector3(-32,79,-19),LAMP,BAY)
	for i in range(-3,4):
		var x := i*8.0
		box(Vector3(x,89.4,-18.5),Vector3(0.48,18.6,0.65),OCHRE)
		box(Vector3(x,99.2,-7.0),Vector3(0.85,1.6,23),DARK)
		strip(Vector3(x-2.65,98.7,1),Vector3(x+2.65,98.7,1),0.62,LAMP,0.8)
		strip(Vector3(x-2.65,98.7,-9),Vector3(x+2.65,98.7,-9),0.51,AMBER,0.8)
		strip(Vector3(x-3.9,80.6,-15.5),Vector3(x+3.9,80.6,-15.5),0.83,LAMP,0.84)
		glow(Vector3(x,84,-10),15,AMBER,0.54)
	for side: float in [-1,1]:
		var foot := Vector3(35*side,80,-10)
		block(foot,Vector2(11.2,39),Vector2(18,36),22,DARK,2,Vector2(-side*3.3,-2))
		var a := Vector3(30.6*side,81,8.74)
		var b := Vector3(25.7*side,99.5,6)
		bar(a,b,2.4,2.4,CARBON)
		strip(a+Z*1.8-X*side*0.8,b+Z*1.8-X*side*0.8,0.53,RED,1.18)
		glow(foot+Vector3(-side*7.5,11,13),17.0,AMBER,0.53)
		# Sealed service tower, warning lights, stair buttress and an underslung flood.
		block(foot+Vector3(0,-39,18),Vector2(11,14),Vector2(9,11),33,STEEL,2)
		box(foot+Vector3(0,-15,25.25),Vector3(8.6,3.0,0.65),LAMP,WINDOWS)
		beacon(foot+Vector3(0,0,21),3.2,AMBER)
		beacon(foot+Vector3(0,23,2),12.8)
		var lamp := Vector3(side*7,70.2,12.45)
		box(lamp+Vector3(0,1,-1.8),Vector3(3,6.8,4.4),CARBON)
		box(lamp,Vector3(1.65,1.48,1.65),Color.WHITE,LIGHT)
		glow(lamp+Z*0.9,6.6,Color("ffefdb"),0.72)
		shaft(lamp,lamp+Vector3(side*8,-59,51),16,Color("ffeada"),0.62)
		# Narrow safety rail leaving the taxi lane clear.
		bar(Vector3(15*side,81.55,14.4),Vector3(39*side,81.55,14.4),0.13,0.13,STEEL)
		for i in 9:
			var p := Vector3((15+3*i)*side,80,14.4)
			bar(p,p+UP*1.55,0.12,0.16,DARK)
			if i%2==0: glow(p+UP*1.65,1.84,LAMP,0.8)
	for i in 3:
		var origin := Vector3(-22+22*i,107,-16)
		block(origin,Vector2(22,30),Vector2(17,22),9,DARK,1.65,Vector2(0,-2))
		box(origin+Vector3(0,4,-0.52),Vector3(19,2.2,2.36),AMBER,WINDOWS)
		box(origin+Vector3(0,9,0),Vector3(16,2.8,14),STEEL,VENTS)
	block(Vector3(-21,115,-15),Vector2(11,11),Vector2(9,8),16,DARK,1.8)
	beacon(Vector3(-22,131,-12),9)
	beacon(Vector3(-19,131,-14),5,AMBER)
	_crane(Vector3(29,108,-1),31)
	_crane(Vector3(-29,103,-7),21)
	var dock := mount(parent,"CliffServiceBay",pose)
	var jet: Node3D = PARKED.instantiate()
	jet.name = "ParkedAirframe"
	jet.position = Vector3(1.0,82.95,-1.5)
	jet.rotation.y = -2.3
	jet.scale = Vector3.ONE*2.05
	dock.add_child(jet)
	for part: MeshInstance3D in jet.find_children("*","MeshInstance3D",true,false):
		part.visibility_range_end = 620
	return dock

func _crane(at: Vector3,reach: float) -> void:
	block(at,Vector2(10,12),Vector2(6,7),9,DARK,1)
	var start := at+UP*8
	var nose := start+Z*reach+X*8
	bar(start-Z*8,nose,4.5,3.0,STEEL,DUCTS)
	bar(start-UP*6,nose-Z*11,1.5,1.5,DARK)
	bar(start+UP*1.9,nose+UP*1.9,0.65,3.7,OCHRE)
	bar(start+UP*4,nose+UP*4,0.38,0.38,STEEL)
	for k in 7:
		var p := start.lerp(nose,k/6.0)
		bar(p+UP*1.8,p+UP*4,0.32,0.32,DARK)
		if k%2==0: glow(p+UP*4,3.1,AMBER,0.91)
	beacon(nose+UP,4.6)
	for s: float in [-1,1]:
		bar(nose+X*s,nose+X*s-UP*12,0.18,0.18,DARK)
	box(nose-UP*12,Vector3(3.5,2.6,3.5),OCHRE,CAUTION)
