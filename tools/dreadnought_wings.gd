extends RefCounted
## Stamps both sides of the dreadnought into the airframe grid. Coordinates
## here are in 21 cm cells, with the nose at -Z. Preserve the existing pods.
const Art := preload("res://aircraft_art.gd")

const SKIN := Color("#425064")
const PATCH := Color("#535e70")
const SHADE := Color("#303a4b")
const BELLY := Color("#717b8c")
const JOINT := Color("#1d2430")
const EDGE := Color("#8994a2")
const RED := Color("#b44032")
const OXIDE := Color("#83342e")
const PAINT := Color("#d3d7d6")
const BRASS := Color("#df993b")

# Span, center height, leading edge, trailing edge, maximum half thickness.
const STATIONS := [
	[20,5,-48,35,9], [42,4,-37,40,8], [67,2,-24,43,6],
	[89,-4,-3,54,4], [100,-6,8,60,3], [114,-7,28,68,2],
	[119,2,44,73,2], [122,6,55,78,1],
]

# Double chevron and split diamond. Offset each row with the sweep of
# the fin to keep the marking centered between its spar and its rudder.
const CREST := [
	"........#........",
	".......###.......",
	"......##.##......",
	".......###.......",
	"##......#......##",
	"####.........####",
	".#####.....#####.",
	"...#####.#####...",
	".....#######.....",
	"..++...###...++..",
	"....++..#..++....",
	"......++.++......",
	"........+........",
]

static func stamp(g: Art.Grid) -> void:
	for n in STATIONS.size()-1:
		var a: Array = STATIONS[n]
		var b: Array = STATIONS[n+1]
		for x in range(a[0],b[0]+int(n==STATIONS.size()-2)):
			var t := float(x-a[0])/float(b[0]-a[0])
			var y := roundi(lerpf(a[1],b[1],t))
			var front := roundi(lerpf(a[2],b[2],t))
			var back := roundi(lerpf(a[3],b[3],t))
			var thickness := lerpf(a[4],b[4],t)
			_section(g,x,y,front,back,thickness)
	_ventral(g)
	_fins(g)

static func _section(g: Art.Grid, x: int, y: int, front: int, back: int, thickness: float) -> void:
	# The tip folds up. End the outboard flap just before the bend.
	var hinge := back-roundi((back-front)*.22)
	var actuator := x in [32,33,90,91,110,111]
	for z in range(front,back+1):
		if x in [29,66,98,113] and z>hinge: continue
		var f := float(z-front)/(back-front)
		var h := roundi(thickness*(.17+.83*sin(PI*pow(f,.74))))
		if x>=114: h = maxi(h,1)
		if z>=hinge and x<114:
			h = maxi(0,h-1)
			if actuator: h += 1
		var color := _skin(x,z,front,back,hinge,actuator)
		for row in range(-h,h+1):
			var j := y+row
			# Keep the intake ducts open even where the wing and pods interlock.
			if (x-51)*(x-51)+(j-8)*(j-8)<81: continue
			if (x-76)*(x-76)+(j-2)*(j-2)<49: continue
			var c := BELLY if row<0 and color in [SKIN,PATCH] else color
			if x>=120 and z-front<=3:
				_pair(g,x,j,z,Art.NAV_RED,Art.NAV_GREEN)
			else:
				_pair(g,x,j,z,c,c)

static func _skin(x: int, z: int, front: int, back: int, hinge: int, actuator: bool) -> Color:
	if x>=114:
		if x==114 or z==back: return JOINT
		if z-front<3 or x==122: return EDGE
		if x==117: return PAINT
		if x==118 or x==119: return RED
		return SHADE
	if z==front: return EDGE
	if z-front<=3: return SHADE
	if z-front==4: return JOINT
	if actuator and z>=hinge-2:
		if z==hinge: return BRASS
		return EDGE if x%2 else SHADE
	if z==hinge or z==back: return JOINT
	if z>hinge:
		if x in [30,67,99,112]: return EDGE
		return PATCH if x>=99 else SHADE
	if x in [31,64,97,113]: return SHADE
	# Swept stripe cut into the outer panel and its narrow silver keyline.
	var stripe := x+floori((z-front)*.16)
	if stripe==107: return PAINT
	if stripe>=109 and stripe<=112: return RED if stripe>109 else OXIDE
	if stripe==113: return JOINT
	if x>=90 and x<=95 and hinge-z>=5 and hinge-z<=13:
		if x==90 or x==95 or hinge-z==5 or hinge-z==13: return JOINT
		return BRASS if hinge-z==12 else PATCH
	if (z-front)==10 and x>84: return SHADE
	if x<38 and z>=-18 and z<6 and z%4 in [0,1]: return JOINT
	return PATCH if (x*2-z>170 and z-front>10) or (z+x<13) else SKIN

static func _ventral(g: Art.Grid) -> void:
	for j in range(-20,1):
		var t := -j/20.
		var mid := roundi(lerpf(26,37,t))
		var front := roundi(lerpf(0,37,t))
		var back := roundi(lerpf(38,58,t))
		for z in range(front,back+1):
			var h := roundi(lerpf(4,1,t)*sin(PI*float(z-front)/(back-front)))
			var c := SHADE if z>back-6 else SKIN
			if z==back-6: c = JOINT
			if z==front: c = EDGE
			if j==-16: c = PAINT
			if j< -16: c = RED if z<back-5 else OXIDE
			for x in range(mid-maxi(h,1),mid+maxi(h,1)+1):
				_pair(g,x,j,z,c,c)

static func _fins(g: Art.Grid) -> void:
	for j in range(10,63):
		var t := (j-10)/52.
		var mid := roundi(lerpf(43,76,t))
		var front := roundi(lerpf(-14,51,t))
		var back := roundi(lerpf(43,72,t))
		var hinge := back-roundi(lerpf(13,5,t))
		var hinge_boss := j in [25,26,43,44,53,54]
		for z in range(front,back+1):
			var chord := float(z-front)/(back-front)
			var width := roundi(lerpf(5,1,t)*sin(chord*PI))
			if z>=hinge: width = 1
			if hinge_boss and absi(z-hinge)<=2: width += 1
			var c := _fin_skin(j,z,front,back,hinge,hinge_boss)
			for x in range(mid-maxi(width,1),mid+maxi(width,1)+1):
				_pair(g,x,j,z,c,c)

static func _fin_skin(j: int, z: int, front: int, back: int, hinge: int, hinge_boss: bool) -> Color:
	if j>=60: return JOINT if z>hinge else EDGE
	if j>=55: return RED if z<hinge else OXIDE
	if j==53: return PAINT
	if j==54 or j==52: return JOINT
	if z==front: return EDGE
	if z-front<3: return SHADE
	if hinge_boss and absi(z-hinge)<=2: return BRASS if z==hinge else EDGE
	if z==hinge or z==back: return JOINT
	if z>hinge: return PATCH if j>27 else SHADE
	if j>=32 and j<=44:
		var u := z-roundi((front+hinge)*.5)+8
		if u>=0 and u<17:
			match CREST[44-j][u]:
				"#": return PAINT
				"+": return BRASS
	if j<25: return SHADE if j<23 else JOINT
	if j==27 and z-front>=5 and z-front<=12: return EDGE
	return SHADE if z>front+6 and j<48 else SKIN

static func _pair(g: Art.Grid, x: int, y: int, z: int, port: Color, starboard: Color) -> void:
	if not g.filled(-x,y,z): g.paint(-x,y,z,port)
	if not g.filled(x,y,z): g.paint(x,y,z,starboard)
