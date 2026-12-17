extends "res://maps/coast/occupation/yard_mesh.gd"
## A through-truss carrying the rail line and two service conduits.
const DECK := 154.0
const HALF_LENGTH := 384.0
const SPACING := 32.0
const SUPPORTS := [-347.0,-255.0,-177.0,118.0,270.0,347.0]

func build(parent: Node3D,pose: Transform3D) -> MeshInstance3D:
	for s: float in [-1.0,1.0]:
		var z := s*8.0
		box(Vector3(0,DECK-13,z),Vector3(768,2,2),STEEL)
		box(Vector3(0,DECK-11.8,z+s*0.55),Vector3(768,0.46,1.45),CARBON)
		box(Vector3(0,DECK-0.1,z),Vector3(768,1.65,2.6),DARK,DUCTS)
		bar(Vector3(-384,DECK+7.2,2.15*s),Vector3(384,DECK+7.2,2.15*s),0.8,1.4,ALLOY)
		for i in range(-12,12):
			_bay(i*SPACING,z,s,i)
	box(Vector3(0,DECK+0.1,0),Vector3(768,1.7,17),CARBON)
	box(Vector3(0,DECK+3.0,0),Vector3(768,4.4,6.8),DARK,VENTS)
	box(Vector3(0,DECK+6.0,0),Vector3(768,1.6,8.7),STEEL)
	for x: float in SUPPORTS:
		_pier(x)
	for s: float in [-1.0,1.0]:
		_terminal(s*343.0)
	return mount(parent,"FreightViaduct",pose)

func _bay(x: float,z: float,s: float,i: int) -> void:
	var p := Vector3(x,DECK-12.4,z)
	var top := p+UP*11.9
	bar(p,top,1.5,1.65,STEEL)
	var mid := p+X*16
	bar(top,mid,1.8,1.35,OCHRE)
	bar(mid,top+X*32,1.8,1.35,OCHRE)
	for join: Vector3 in [mid,top]:
		box(join,Vector3(4.8,2.6,2.0),DARK)
		box(join+Z*s*1.1,Vector3(3.6,1.6,0.28),STEEL)
	bar(p,p-Z*z,1.35,1.7,DARK)
	bar(p,mid-Z*z,0.73,1.1,STEEL)
	var lamp := top+Vector3(8.5,-0.87,s*1.38)
	strip(lamp,lamp+X*14.4,0.53,AMBER,0.61)
	var pipe := Vector3(x,DECK+4.66,z*0.92)
	tube(pipe,pipe+X*32,3.85,DARK,16)
	# The yellow identification stripe wraps just the outward face.
	for k in range(3,5):
		var a := PI*k/8.0
		var b := PI*(k+1)/8.0
		var lo := pipe+Vector3(2.1,cos(a)*3.89,s*sin(a)*3.89)
		var hi := pipe+Vector3(2.1,cos(b)*3.89,s*sin(b)*3.89)
		face(lo,lo+X*23,hi+X*23,hi,OCHRE if i%3!=1 else STEEL)
	var rim := IVORY if i%3==0 else STEEL
	tube(pipe-X*1.27,pipe+X*1.27,4.12,rim,16)
	for j: float in [-1.36,1.36,15.9]:
		var a := pipe+X*j
		tube(a,a+X*0.28,4.21,CARBON,16)
	if i%2==0:
		beacon(top+UP+Z*s*3.3,12.8 if i%4==0 else 8.4)
		box(top+UP*0.28+Z*s*3.1,Vector3(2.8,1.8,3.7),DARK)
	if posmod(i,3)==1:
		strip(pipe+Vector3(4,-1.8,s*3.48),pipe+Vector3(11,-1.8,s*3.48),0.32,AMBER)

func _pier(x: float) -> void:
	var direction := signf(x)
	var p := X*x
	var near_river := absf(x)<145
	var rake := -direction*14 if near_river else 0.0
	block(p+X*rake-UP*8,Vector2(75,76),Vector2(59,58),80.0,DARK,8.0)
	block(p+X*rake+UP*70,Vector2(62,62),Vector2(59,59),3.0,STEEL,7.5)
	block(p+X*rake+UP*73,Vector2(57,57),Vector2(29,29),68,STEEL,5,Vector2(-rake,0))
	block(p+UP*138,Vector2(32,31),Vector2(43,33),3,DARK,4)
	var inner_base := p+Vector3(rake-direction*28.67,73.0,0)
	var crown := p+Vector3(-direction*14.72,141.0,0)
	face(inner_base-Z*18,inner_base-Z*6,crown+Z*9,crown+Z*2,OCHRE)
	var belt := inner_base.lerp(crown,0.56)
	face(belt-Z*15,belt+Z*15,belt+Z*15+UP*4+X*direction*1.60,belt-Z*15+UP*4+X*direction*1.60,IVORY)
	strip(inner_base-Z*19,inner_base+Z*19,0.52,AMBER,0.50)
	for s: float in [-1.0,1.0]:
		# Raked buttress, deck bearing and flush painted diagonal on the cheek.
		var a := p+Vector3(rake,73.0,28.64*s)
		var b := p+Vector3(0,140.0,14.88*s)
		face(a-X*direction*17,a-X*direction*7,b+X*direction*10,b+X*direction*3,OCHRE)
		var middle := a.lerp(b,0.45)
		face(middle-X*17,middle+X*17,middle+X*17+Vector3(0,3.6,-0.70*s),middle-X*17+Vector3(0,3.6,-0.70*s),IVORY)
		var leg := p+Z*16.8*s
		block(leg+UP*88,Vector2(15,24),Vector2(9,10),76,DARK,2)
		beacon(leg+UP*164,13.2)
		var rim := p+Vector3(rake,73.5,s*29.6)
		strip(rim-X*22,rim+X*22,0.54,AMBER,0.48)
		var base := p+Vector3(-direction*7,122,s*6.7)
		bar(base,base+Vector3(-direction*34,18,0),3.2,3.6,DARK)
		bar(base+UP*5,base+Vector3(-direction*24,18,0),1.35,2.8,OCHRE)
		strip(base+Vector3(-direction*9,2.7,0),base+Vector3(-direction*31,14,0),0.55,AMBER,0.7)
		if near_river:
			var deck := p+Vector3(0,110,s*39)
			box(deck,Vector3(18,2.5,41),DARK,DUCTS)
			box(deck-UP*9.0,Vector3(8,18,9),STEEL)
			for i in 6:
				var lamp := deck+Vector3(-direction*8,1.8,(i-2)*6)
				box(lamp,Vector3(0.46,1,0.46),AMBER,LIGHT)
				glow(lamp,5.7,AMBER,0.8)
			bar(deck+Vector3(-direction*8,2.5,-19),deck+Vector3(-direction*8,2.5,19),0.2,0.25,STEEL)

func _terminal(x: float) -> void:
	var p := Vector3(x,DECK+0.5,0)
	for s: float in [-1,1]:
		block(p+Vector3(0,-14,16*s),Vector2(84,9),Vector2(78,8),33,STEEL,2.8)
		box(p+Vector3(0,12,20.6*s),Vector3(73,4,1.7),DARK,VENTS)
		strip(p+Vector3(-30,9,20.9*s),p+Vector3(30,9,20.9*s),0.53,AMBER)
	block(p+UP*19,Vector2(85,42),Vector2(70,33),8,DARK,4.5)
	beacon(p+UP*27,18)
	for s: float in [-1,1]:
		box(p+Vector3(s*42,8,0),Vector3(1.5,18,31),CARBON)
		box(p+Vector3(-signf(x)*39,10,0),Vector3(0.65,10.5,11.0),CARBON)

func train(parent: Node3D) -> MeshInstance3D:
	for i in 8:
		var center := Vector3((i-3.5)*17.5,DECK+7.65,0)
		block(center,Vector2(16.6,6.4),Vector2(16.6,6.4),1.6,CARBON,0.4)
		block(center+UP*1.6,Vector2(16.2,6.65),Vector2(15.5,6.1),5.6,STEEL,0.55,Vector2.ZERO,CARGO if i%3!=0 else VENTS)
		if i==0 or i==7:
			var dir := -1.0 if i==0 else 1.0
			block(center+UP*1.3,Vector2(17.2,6.9),Vector2(15,6.6),6.6,DARK,1.0)
			for side: float in [-1,1]:
				var pane := center+Vector3(0,5.15,side*3.43)
				box(pane,Vector3(12.4,1.28,0.1),LAMP,WINDOWS)
				var light := center+Vector3(8.05*dir,5,2*side)
				box(light,Vector3(0.75,0.98,1.5),LAMP,LIGHT)
				glow(light,6.0,AMBER,0.9)
	return mount(parent,"CargoShuttle")
