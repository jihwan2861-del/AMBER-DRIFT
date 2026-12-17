extends "res://maps/coast/occupation/yard_mesh.gd"
## A distant, non-interactive fleet silhouette. The keel stays above the ceiling.
## Sections are longitudinal station, half-width, deck height, and keel height.
const STATIONS := [
	Vector4(-746,6,2,-2), Vector4(-675,34,9,-12), Vector4(-516,72,14,-24),
	Vector4(-218,94,20,-39),Vector4(-110,130,22,-52),Vector4(70,154,23,-72),
	Vector4(258,146,24,-57),Vector4(421,110,27,-39),Vector4(615,98,32,-30),
	Vector4(702,63,43,-1),Vector4(745,44,55,43)
]
const NIGHT := Color("252a39")
const INK := Color("141923")
const SLATE := Color("373b4a")

func build(parent: Node3D,pose: Transform3D) -> MeshInstance3D:
	for i in range(1,STATIONS.size()):
		var a := _section(STATIONS[i-1])
		var b := _section(STATIONS[i])
		for j in 10:
			var k := (j+1)%10
			var paint := NIGHT
			if j in [0,1,9]: paint = SLATE
			if j in [2,8]: paint = INK
			face(a[j],b[j],b[k],a[k],paint,PLATE,65.0)
		if i==1 or i==STATIONS.size()-1:
			var stop := a if i==1 else b
			for j in [1,3,5,7]:
				face(stop[0],stop[j],stop[j+1],stop[j+2],NIGHT)
	# Terraces under the flight deck, base of the conning tower and aft fins.
	block(Vector3(41,-84,0),Vector2(138,74),Vector2(342,180),34,INK,18)
	block(Vector3(67,-94,0),Vector2(83,43),Vector2(139,76),13,NIGHT,8)
	block(Vector3(182,20,0),Vector2(495,194),Vector2(381,138),17,NIGHT,37,Vector2(36,0))
	block(Vector3(302,36,0),Vector2(204,118),Vector2(153,90),18,SLATE,17)
	block(Vector3(321,51,0),Vector2(69,58),Vector2(84,61),21,INK,11)
	block(Vector3(308,70,0),Vector2(130,69),Vector2(222,87),17,NIGHT,18)
	block(Vector3(308,87,0),Vector2(214,91),Vector2(177,78),8,SLATE,17)
	block(Vector3(325,95,0),Vector2(125,58),Vector2(74,36),12,NIGHT,12)
	for i in 5:
		beacon(Vector3(301+i*13,106,8-i*3),[10.0,18.0,12.0,48.0,27.0][i],RED)
	for s: float in [-1,1]:
		var root := Vector3(477,18,61*s)
		block(root,Vector2(106,25),Vector2(46,13),139,NIGHT,3,Vector2(108,12*s))
		block(root+Vector3(106,151,12*s),Vector2(79,15),Vector2(113,14),11,SLATE,5,Vector2(17,0))
		strip(root+Vector3(66,157,20*s),root+Vector3(125,158,20*s),2.85,RED,0.9)
		strip(root+Vector3(-3,56,15*s),root+Vector3(78,56,15*s),3.1,RED,0.85)
		bar(root+Vector3(-4,53,0),root+Vector3(146,55,5*s),6,19,NIGHT)
		var nav := Vector3(313,84,44*s)
		box(nav,Vector3(157,3.15,2),LAMP,WINDOWS)
		strip(nav-X*103,nav-X*78,2.0,AMBER,0.55)
		_foredeck(s)
		for station: Vector3 in [Vector3(-405,-33,57),Vector3(-75,-63,99),Vector3(202,-66,97),Vector3(475,-45,64)]:
			station.z *= s
			_lift(station)
	return mount(parent,"HighFleetCarrier",pose)

func _section(p: Vector4) -> PackedVector3Array:
	var top := p.z
	var bottom := p.w
	var rim := lerpf(top,bottom,0.28)
	var skirt := lerpf(top,bottom,0.66)
	var beam := p.y
	var edge := minf(7.0,(top-bottom)*0.1)
	return PackedVector3Array([
		Vector3(p.x,top,beam*0.82), Vector3(p.x,top,-beam*0.82),
		Vector3(p.x,rim,-beam), Vector3(p.x,rim-edge,-beam),
		Vector3(p.x,skirt,-beam*0.86),Vector3(p.x,bottom,-beam*0.57),
		Vector3(p.x,bottom,beam*0.57),Vector3(p.x,skirt,beam*0.86),
		Vector3(p.x,rim-edge,beam),Vector3(p.x,rim,beam)])

func _foredeck(s: float) -> void:
	var span := Vector3(1,1,s)
	for i in [1,2]:
		var nose := _section(STATIONS[i])[9]*span
		var aft := _section(STATIONS[i+1])[9]*span
		var offset := Vector3(0,-1.0,1.6*s)
		strip(nose.lerp(aft,0.06)+offset,nose.lerp(aft,0.75)+offset,3.7,RED,0.64)
		strip(nose.lerp(aft,0.8)+offset,nose.lerp(aft,0.92)+offset,3.0,RED,0.61)
	var rim := Vector3(82,17,99*s)
	block(rim,Vector2(245,48),Vector2(189,42),11,INK,9,Vector2(20,0))
	for i in 12:
		var base := Vector3(-37+31*i,27+8*floorf(i/8.0),82*s)
		box(base,Vector3(24,4.4,5),NIGHT)
		if i%3!=0:
			box(base+Z*2.65*s,Vector3(20,1.9,1.2),AMBER,WINDOWS)
	for i in [2,3,4,5,6,7,8]:
		var corner := _section(STATIONS[i])[8]*span
		var end := _section(STATIONS[i+1])[8]*span
		var drop := Vector3(0,-7.5,1.4*s)
		var count := 6 if i%2==0 else 4
		for j in count:
			var a := corner.lerp(end,(j+0.04)/count)+drop
			var b := corner.lerp(end,(j+0.69)/count)+drop
			if (j+i)%5==1: continue
			bar(a,b,2.4,1.75,LAMP,WINDOWS)
		if i%3==0:
			beacon(corner+UP*13,16)
	for i in 4:
		var x := -128.0+52.0*i
		block(Vector3(x,-37,s*115),Vector2(13,18),Vector2(21,27),47,NIGHT,2,Vector2(38,s*18))
		strip(Vector3(x,-38,s*126),Vector3(x+17,-38,s*126),1.65,AMBER)

func _lift(origin: Vector3) -> void:
	block(origin,Vector2(89,56),Vector2(158,81),26,INK,16)
	block(origin-UP*5,Vector2(64,37),Vector2(89,56),5,SLATE,7)
	block(origin-UP*8,Vector2(46,24),Vector2(62,36),3,INK,6)
	var lamp := origin-UP*9.75
	box(lamp,Vector3(38,2.7,14),ICE,LIGHT)
	glow(lamp-UP*2,62.0,Color("36b6ff"),0.78)
	glow(lamp-UP*4,130.0,Color("44aaff"),0.34)
	shaft(lamp,lamp-UP*123,79,Color("66c5ff"),0.53)
