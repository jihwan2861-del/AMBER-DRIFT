extends SceneTree
## godot --headless --path . --script res://tools/bake_dreadnought.gd
## Use the player's voxel mesher at three times the cell size. Bake the skin,
## ink, illuminated aperture and collision mask once, outside the flight loop.

const Art := preload("res://aircraft_art.gd")
const Wings := preload("res://tools/dreadnought_wings.gd")
const SKIN := Wings.SKIN
const PATCH := Wings.PATCH
const SHADE := Wings.SHADE
const JOINT := Wings.JOINT
const EDGE := Wings.EDGE
const RED := Wings.RED
const BRASS := Wings.BRASS
const DARK := Color("#101721")
const TITANIUM := Color("#a2acb3")
const SLATE_RIB := Color("#606f81")
const TEMPERED := Color("#826453")
const CABIN := Color(.37,.82,.91,Art.GLOW)
const COAL := Color(.93,.26,.07,Art.GLOW)
const WHITE_HOT := Color(1.,.89,.66,Art.GLOW)

# Longitudinal stations in cells: Z, half width, half height, centre Y.
const KEEL := [
	[-77,1,1,4],[-67,7,5,5],[-52,15,8,6],[-35,23,12,7],[-14,32,16,8],
	[7,31,17,9],[33,27,19,10],[48,24,19,11],[54,21,18,12],
]
const BRIDGE := [
	[-49,2,2,14],[-36,6,5,16],[-21,10,7,19],[-3,13,7,23],
	[14,14,6,27],[23,13,6,29],[33,12,4,29],[42,8,3,29],[49,6,1,29],
]

var skin := Art.Grid.new(Vector3i(-128,-26,-84),Vector3i(128,71,85))
var signal_cells := Art.Grid.new(Vector3i(-32,-10,45),Vector3i(32,34,68))

func _initialize() -> void:
	_spine()
	_drive(51,8,-43,61,13)
	_drive(76,2,-15,51,10)
	_core()
	Wings.stamp(skin)
	var ink := Art._dilate(skin)
	var mesh := ArrayMesh.new()
	_surface(mesh,skin,false)
	_surface(mesh,ink,true)
	_surface(mesh,signal_cells,false)
	# Cap the recesses at the mouths of the four engines and the core.
	# The rest of the mask follows the one-cell outline, including fin gaps.
	for socket in [Vector3i(51,8,61),Vector3i(76,2,51),Vector3i(0,12,60)]:
		var r := 8 if socket.x==51 else 6 if socket.x==76 else 12
		for i in range(-r,r+1):
			for j in range(-r,r+1):
				if i*i+j*j>r*r: continue
				for z in range(socket.z-4,socket.z+1):
					ink.paint(socket.x+i,socket.y+j,z,Color.BLACK)
					ink.paint(-socket.x+i,socket.y+j,z,Color.BLACK)
	var mask := PackedByteArray()
	mask.resize((ink.seen.size()+7)>>3)
	for n in ink.used:
		mask[n>>3] |= 1 << (n&7)
	mesh.set_meta(&"solid",mask)
	mesh.set_meta(&"origin",ink.lo)
	mesh.set_meta(&"dimensions",ink.size)
	var err := ResourceSaver.save(mesh,"res://fleet/dreadnought.res",ResourceSaver.FLAG_COMPRESS)
	print("Dreadnought cells ",skin.used.size(),", surfaces ",mesh.get_surface_count(),", ",error_string(err))
	quit(err)

func _surface(mesh: ArrayMesh, grid: Art.Grid, ink: bool) -> void:
	# The airframe mesher emits disconnected quads. Share coincident vertices
	# but preserve hard normals and distinct occlusion at panel edges.
	var source := Art._mesh(grid,ink)
	var tool := SurfaceTool.new()
	tool.create_from(source,0)
	tool.deindex()
	tool.index()
	tool.optimize_indices_for_cache()
	tool.commit(mesh)
	print("Surface vertices ",source.surface_get_array_len(0)," -> ",mesh.surface_get_array_len(mesh.get_surface_count()-1))

func _both(x: int, y: int, z: int, c: Color) -> void:
	skin.paint(x,y,z,c)
	skin.paint(-x,y,z,c)

func _spine() -> void:
	for z in range(-77,55):
		var s := Art._station(KEEL,z)
		for y in range(ceili(s.z-s.y),floori(s.z+s.y)+1):
			var v := (y-s.z)/s.y
			var width := roundi(s.x * minf(1.,1.33-.77*absf(v)))
			for x in range(width+1):
				var c := SKIN if v>-.24 else Wings.BELLY
				if v>.55 and x<.54*width: c = PATCH
				if v>-.24 and v<.08: c = SHADE
				if z< -66: c = SHADE
				if z in [-66,-49,-27,4,26,47] or x==14 and v>.65: c = JOINT
				if z>=-55 and z<17 and v>.34 and v<.49: c = RED
				if z>25 and absf(v)<.34: c = DARK if z%4<2 else SHADE
				if z>=49: c = JOINT
				_both(x,y,z,c)
	# The glazed command deck is low and broad, with a row of small windows
	# rather than a fighter-sized bubble canopy. Stagger the windscreen bows.
	for z in range(-49,50):
		var s := Art._station(BRIDGE,z)
		for x in range(floori(s.x)+1):
			var u := x/s.x
			var roof := roundi(s.z+s.y*minf(1.,1.72-1.30*u))
			for y in range(floori(s.z-s.y),roof+1):
				var c := PATCH if u<.67 else SHADE
				if x<=1: c = RED
				if x==3 or z in [-36,10,24,37]: c = JOINT
				if z< -4 and z>=-37 and u<.9:
					c = Art.GLASS_LIGHT if u<.57 else Art.GLASS
					if x==0 or z in [-31,-17,-16,-7]: c = JOINT
					if z in [-30,-29,-15] and x in [3,4,5]: c = CABIN
				if z>=11 and z<=35 and x>=5 and y>=29:
					c = JOINT if z%4<2 else SLATE_RIB
				if z>38 and y==29 and x%4!=0: c = CABIN
				if z>12 and z<35 and y==roof and x in [4,5]: c = EDGE
				if z>14 and z<35 and x>=11 and y in [28,29]:
					c = CABIN if z%4 in [1,2] else DARK
				_both(x,y,z,c)
	# Rear cheeks between the dorsal spine and the inboard engines.
	for z in range(9,57):
		var t := (z-9.)/47.
		for x in range(21,39):
			var h := roundi(lerpf(11.,5.,t)-absf(x-29.)*.46)
			for y in range(9-h,10+h):
				var c := SHADE if y<10 else SKIN
				if z%7==0: c = JOINT
				if y==9+h and x>=26 and x<=32:
					c = SLATE_RIB if z%5!=0 else JOINT
				if x in [23,24,34]: c = EDGE
				if z>51: c = JOINT
				if z>53 and x in [26,29,32] and y>=8 and y<=11:
					signal_cells.paint(x,y,z,Color.WHITE)
					signal_cells.paint(-x,y,z,Color.WHITE)
					continue
				_both(x,y,z,c)
	# Narrow forward pitot and two stepped aerials on the dorsal fairing.
	for z in range(-82,-76): skin.paint(0,4,z,EDGE)
	for y in range(33,39):
		for z in range(y-12,28): _both(4,y,z,SHADE if z<27 else EDGE)

func _drive(cx: int, cy: int, intake: int, exit_z: int, radius: int) -> void:
	# Twin nacelles. A raked intake, a plated cowling and a bare, tapering
	# hot section with overlapping petals, rather than a flat orange disk.
	for z in range(intake,exit_z+1):
		var t := float(z-intake)/(exit_z-intake)
		var back := exit_z-z
		var outer := radius*minf(1.16,.72+t*.97)
		if back<=17: outer = radius*lerpf(.82,1.16,back/17.)
		for x in range(-ceili(outer),ceili(outer)+1):
			for y in range(-ceili(outer),ceili(outer)+1):
				var d := Vector2(x,y).length()
				if d>outer: continue
				var angle := atan2(y,x)
				var sector := fposmod(angle*8./PI,1.)
				var c := SKIN if y>0 else SHADE
				if z<intake+6:
					c = EDGE if d>outer-1.6 else DARK
					if d<outer-1.6 and z<intake+4 and (z<intake+2 or d>=radius*.22): continue
					if z==intake+4:
						if fposmod(angle*6./PI+d*.13,1.)<.42: c = SLATE_RIB
						if d<radius*.22: c = EDGE if d>1.2 else JOINT
					if z>=intake+2 and d<radius*.22: c = SHADE if d>1.2 else EDGE
				elif back>17:
					if y< -radius*.54: c = Wings.BELLY
					if y>radius*.48: c = PATCH
					# Interlocking service panels and a tapered silver shoulder.
					if y>radius*.43 and x>0:
						var cut := back+floori(x*.64)
						if cut>=25 and cut<38: c = SLATE_RIB
						if cut==25 or cut==38: c = SHADE
						if cut in [26,27]: c = EDGE
						if cut>=29 and cut<35 and y>radius*.92: c = JOINT if x%3!=0 else EDGE
					if y>0 and x<0 and z>5 and z<24 and x>=-6:
						c = EDGE if z==6 else SHADE
					if absi(x)<=2 and y>0: c = RED
					if z in [-8,8,26] or back==18: c = JOINT
					if absi(y)<=3 and z>8:
						c = DARK if (z+y/2)%4 in [0,1] else SLATE_RIB
					if z in [intake+7,intake+8]: c = RED
				else:
					c = _petal(back,sector,d/radius)
					if back<=4 and d<radius*.59:
						if back<4: continue
						c = WHITE_HOT if d<radius*.30 else Art.HOT if d<radius*.49 else COAL
					if back==0 and sector<.28: continue
				_both(cx+x,cy+y,z,c)

func _petal(back: int, sector: float, r: float) -> Color:
	if back==17 or back==13 or back==9: return JOINT
	if back==16: return EDGE
	if back>13: return RED if sector>.2 else SHADE
	if back>9: return SHADE if sector<.75 else EDGE
	if r<.65: return TEMPERED
	if back==0: return EDGE
	if sector<.28: return JOINT
	if sector<.43: return TEMPERED
	return SHADE if sector<.75 else SLATE_RIB

func _core() -> void:
	# Stack a recessed aperture, iris, luminous slit, shroud and six raised
	# retaining shoes. Only the aperture and slit change with the attack.
	for x in range(-21,22):
		for y in range(-21,22):
			var d := Vector2(x,y).length()
			if d>21: continue
			var a := atan2(y,x)/TAU
			var rib := absf(fposmod(a*6.,1.)-.5)
			var vane := fposmod(a*12.+d*.13,1.)
			var lip := 58
			var c := JOINT
			var lit := false
			if d<7.2:
				lip = 59
				c = WHITE_HOT if d<2.6 else Color.WHITE
				lit = d>=2.6
			elif d<11.1:
				lip = 58+roundi((d-7.)*.84)
				c = JOINT if vane<.22 else SLATE_RIB if vane<.41 else SHADE
			elif d<13.9:
				lip = 62
				lit = rib<.40
				c = Color.WHITE if lit else DARK
			elif d<16.2:
				lip = 62
				c = DARK if d<14.6 else TEMPERED if rib<.12 else JOINT
			elif d<19.8:
				lip = 62 if rib>.34 else 64
				c = SHADE if rib>.34 else TITANIUM if d<17.6 else SLATE_RIB
				if rib<.08: c = BRASS if d<18.1 else JOINT
			else:
				lip = 60
				c = JOINT
			for z in range(52,lip+1):
				if z==lip and lit:
					signal_cells.paint(x,12+y,z,c)
				else:
					skin.paint(x,12+y,z,c if z==lip else SHADE if z==lip-1 else DARK)
