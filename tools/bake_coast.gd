extends SceneTree
## Bakes the coast map into maps/coast/*.res: heights, baked light, and land cover.
##   godot --headless --path . --script res://tools/bake_coast.gd -- [--droplets=350000] [--preview=C:/x.png]
## The runtime world (coast_map.gd) only loads the results.
## Pass --dawn-only to rebuild M01's shadow mask from the saved coast.

const L = preload("res://maps/coast/coast_layout.gd")
const N := L.N
const CELL := L.CELL
const HALF := L.HALF

# 32x32 sketch, 256 m per character, north at the top.
#  ~ deep sea  - shallows  . lowland  f farmland  t town  a airbase
#  h hills  H high hills  M mountains  A peaks  P sandstone plateau
const SKETCH := [
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~-hHM-~~-HMMMH~~-hHHMh-~~~~~",
	"~~~~-hMMAMh-hMAAAMMhHMMAAMh-~~~~",
	"~~~-hMMAAAMMMMAAAAMMMMMAAMMh-~~~",
	"~~~-hMMMAMMMMMMAAMMMMMMMMMHh-~~~",
	"~~-hHMMMMMMMHMMMMMMHHMMMMHHhh-~~",
	"~~-hHMMMMHHHHHHHHHHHhHHHHHhhh-~~",
	"~~-hHPPPPPHHhhhhhHHHhhhhHHhhh-~~",
	"~~-hPPPPPPPhhh.hhhhhh.hhhHHhh-~~",
	"~~-hPPPPPPPh.......h...hhhHhh-~~",
	"~~-.hPPPPPPh..ff.f.aaa..hhHHh.-~",
	"~~-.hPPPPPPh.ffff..aaa..hhHHh.-~",
	"~~-..PPPPPh..tt.fff....fhhHHh--~",
	"~~-..hPPPh...tt.......--hHHh-~~~",
	"~~-..hhhh.-----------------hHh-~",
	"~~--.hh.--------~~~~-----.hHh-~~",
	"~~--.h.--~~~~~~~~~~~~~~~---hh.-~",
	"~~~-.h.-~~~~~~~~~~~~~~~~--h.--~~",
	"~~~-..--~~~~~~~~~~~~~~~~~-..-~~~",
	"~~~-h.-~~~~~~~~~~~~~~~~~~~-h-~~~",
	"~~~~--~~~~~~~--~~~~~~~~~~~--~~~~",
	"~~~~~~~~~~~~-hh-~~~~~~~~~~~~~~~~",
	"~~~~~~~-~~~~-hH.-~~~~~~-~~~~~~~~",
	"~~~~~-hh-~~~~--~~~~~~-hh-~~~~~~~",
	"~~~~~-hH.-~~~~~~~~~~~-Hh.-~~~~~~",
	"~~~~~~--~~~~~~~-~~~~~~--~~~~~~~~",
	"~~~~~~~~~~~~~-hh-~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~-h.-~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~--~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
]
# Per sketch character: base height, relief, alpine (0 rolling .. 1 ridged), plateau, sandstone, farmland.
const KINDS := {
	"~": [-36.0,6.0,0.0,0.0,0.0,0.0],
	"-": [-7.0,4.0,0.0,0.0,0.0,0.0],
	".": [6.0,5.0,0.0,0.0,0.0,0.0],
	"f": [7.0,2.0,0.0,0.0,0.0,1.0],
	"t": [6.0,2.0,0.0,0.0,0.0,0.0],
	"a": [7.0,1.0,0.0,0.0,0.0,0.0],
	"h": [30.0,24.0,0.15,0.0,0.0,0.0],
	"H": [64.0,42.0,0.45,0.0,0.0,0.0],
	"M": [150.0,108.0,1.0,0.0,0.0,0.0],
	"A": [225.0,130.0,1.0,0.0,0.0,0.0],
	"P": [104.0,8.0,0.0,1.0,1.0,0.0],
}

var heights := PackedFloat32Array()
var plateau := PackedFloat32Array()
var sandstone := PackedFloat32Array()
var farmland := PackedFloat32Array()
var flow := PackedFloat32Array()
var silt := PackedFloat32Array()
var river := PackedFloat32Array()
var clock := 0

func _init() -> void:
	var options := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=",true,1)
		options[pair[0]] = pair[1] if pair.size() > 1 else ""
	clock = Time.get_ticks_msec()
	if options.has("dawn-only"):
		var saved: Image = load("res://maps/coast/height.res").duplicate()
		saved.convert(Image.FORMAT_RF)
		heights = saved.get_data().to_float32_array()
		quit(_save_dawn())
		return
	flow.resize(N*N)
	silt.resize(N*N)
	river.resize(N*N)
	_shape()
	var river_course := _course(L.RIVER,70.0,320.0,61)
	var canyon_course := _course(L.CANYON,35.0,420.0,67)
	var fjord_course := _course(L.FJORD,60.0,520.0,71)
	_lap("shape")
	# The river valley goes in before erosion so the water has a course to follow.
	_carve(river_course,150.0,-5.0,26.0,0.75,0.0,14.0,0.45,900.0)
	var droplets := int(options.get("droplets","1200000"))
	if droplets > 0:
		_erode(droplets)
		_lap("erosion")
	_terrace()
	_carve(canyon_course,-6.0,-6.0,30.0,1.9,15.0,0.0,0.2)
	_carve(fjord_course,-22.0,-22.0,50.0,2.6,0.0,5.0,0.3)
	_carve(river_course,142.0,-5.0,7.0,0.4,0.0,3.0,0.0,500.0)
	_mark_river(river_course)
	_flatten_airbase()
	_edges()
	_lap("carve")
	var light := _sunlight()
	var relief := _relief()
	_lap("light")
	var cover := _cover()
	_lap("cover")
	_save(light,relief,cover)
	_save_dawn()
	if options.has("preview"):
		_preview(options["preview"],light,relief,cover)
	_lap("saved")
	quit()

func _lap(stage: String) -> void:
	print("%-8s %6.1fs" % [stage,(Time.get_ticks_msec()-clock)/1000.0])

func _noise(seed: int,period: float,octaves: int,ridged := false) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 1.0/period
	noise.fractal_octaves = octaves
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	return noise

# Catmull-Rom upsample of one sketch property from 32x32 to N x N.
func _upsample(property: int) -> PackedFloat32Array:
	var grid := PackedFloat32Array()
	for row: String in SKETCH:
		assert(row.length() == 32,"sketch rows need 32 characters")
		for c in row:
			grid.append(KINDS[c][property])
	var base := PackedInt32Array()
	var weight := PackedFloat32Array()
	base.resize(N)
	weight.resize(N*4)
	for i in N:
		var p := i/32.0-0.5
		var k := floori(p)
		var t := p-k
		base[i] = k-1
		weight[i*4] = -0.5*t*t*t+t*t-0.5*t
		weight[i*4+1] = 1.5*t*t*t-2.5*t*t+1.0
		weight[i*4+2] = -1.5*t*t*t+2.0*t*t+0.5*t
		weight[i*4+3] = 0.5*t*t*t-0.5*t*t
	var rows := PackedFloat32Array()
	rows.resize(32*N)
	for r in 32:
		for i in N:
			var sum := 0.0
			for m in 4:
				sum += grid[r*32+clampi(base[i]+m,0,31)]*weight[i*4+m]
			rows[r*N+i] = sum
	var out := PackedFloat32Array()
	out.resize(N*N)
	for j in N:
		var a := clampi(base[j],0,31)*N
		var b := clampi(base[j]+1,0,31)*N
		var c := clampi(base[j]+2,0,31)*N
		var d := clampi(base[j]+3,0,31)*N
		var w0 := weight[j*4]
		var w1 := weight[j*4+1]
		var w2 := weight[j*4+2]
		var w3 := weight[j*4+3]
		for i in N:
			out[j*N+i] = rows[a+i]*w0+rows[b+i]*w1+rows[c+i]*w2+rows[d+i]*w3
	return out

func _shape() -> void:
	var base := _upsample(0)
	var relief := _upsample(1)
	var alpine := _upsample(2)
	var flat := _upsample(3)
	var red := _upsample(4)
	var farm := _upsample(5)
	var warp := _noise(11,1500.0,3)
	var ridge := _noise(23,1250.0,5,true)
	var rolling := _noise(37,720.0,4)
	var detail := _noise(41,150.0,3)
	heights.resize(N*N)
	plateau.resize(N*N)
	sandstone.resize(N*N)
	farmland.resize(N*N)
	for j in N:
		var z := -HALF+j*CELL
		for i in N:
			var x := -HALF+i*CELL
			# Warp the sketch so its 256 m grid never shows in the coastline.
			var fx := clampf(i+warp.get_noise_2d(x,z)*30.0,0.0,N-1.001)
			var fz := clampf(j+warp.get_noise_2d(x+7310.0,z-2290.0)*30.0,0.0,N-1.001)
			var ix := int(fx)
			var iz := int(fz)
			var u := fx-ix
			var v := fz-iz
			var k := iz*N+ix
			var w00 := (1.0-u)*(1.0-v)
			var w10 := u*(1.0-v)
			var w01 := (1.0-u)*v
			var w11 := u*v
			var b := base[k]*w00+base[k+1]*w10+base[k+N]*w01+base[k+N+1]*w11
			var r := relief[k]*w00+relief[k+1]*w10+relief[k+N]*w01+relief[k+N+1]*w11
			var a := clampf(alpine[k]*w00+alpine[k+1]*w10+alpine[k+N]*w01+alpine[k+N+1]*w11,0.0,1.0)
			var crest := (ridge.get_noise_2d(x,z)+1.0)*0.5
			var shape := lerpf(rolling.get_noise_2d(x,z),(crest-0.42)*2.2,a)
			var o := j*N+i
			heights[o] = b+r*shape+detail.get_noise_2d(x,z)*(1.2+r*0.05)
			plateau[o] = clampf(flat[k]*w00+flat[k+1]*w10+flat[k+N]*w01+flat[k+N+1]*w11,0.0,1.0)
			sandstone[o] = clampf(red[k]*w00+red[k+1]*w10+red[k+N]*w01+red[k+N+1]*w11,0.0,1.0)
			farmland[o] = clampf(farm[k]*w00+farm[k+1]*w10+farm[k+N]*w01+farm[k+N+1]*w11,0.0,1.0)

# Droplet erosion (after Hans Beyer's method) on heights scaled to ~0..1.
# Records where water ran (flow) and where it dropped sediment (silt).
func _erode(droplets: int) -> void:
	const SCALE := 1.0/300.0
	const INERTIA := 0.06
	const CAPACITY := 4.0
	const MIN_CAPACITY := 0.01
	const ERODE := 0.3
	const DEPOSIT := 0.3
	const EVAPORATE := 0.012
	const GRAVITY := 4.0
	const LIFETIME := 48
	const RADIUS := 2
	var bx := PackedInt32Array()
	var bw := PackedFloat32Array()
	var total := 0.0
	for dz: int in range(-RADIUS,RADIUS+1):
		for dx: int in range(-RADIUS,RADIUS+1):
			var d := sqrt(dx*dx+dz*dz)
			if d < RADIUS+0.5:
				bx.append(dz*N+dx)
				bw.append(RADIUS+0.5-d)
				total += RADIUS+0.5-d
	for m in bw.size():
		bw[m] /= total
	var brush := bw.size()
	var g := heights.duplicate()
	for m in g.size():
		g[m] *= SCALE
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var low := float(RADIUS+1)
	var high := float(N-RADIUS-2)
	for drop in droplets:
		var px := rng.randf_range(low,high)
		var pz := rng.randf_range(low,high)
		var dir_x := 0.0
		var dir_z := 0.0
		var speed := 1.0
		var water := 1.0
		var sediment := 0.0
		for life in LIFETIME:
			var ix := int(px)
			var iz := int(pz)
			var u := px-ix
			var v := pz-iz
			var k := iz*N+ix
			var h00 := g[k]
			var h10 := g[k+1]
			var h01 := g[k+N]
			var h11 := g[k+N+1]
			var height := h00*(1.0-u)*(1.0-v)+h10*u*(1.0-v)+h01*(1.0-u)*v+h11*u*v
			if height < 0.0:
				break # the sea carries the load away
			var grad_x := (h10-h00)*(1.0-v)+(h11-h01)*v
			var grad_z := (h01-h00)*(1.0-u)+(h11-h10)*u
			dir_x = dir_x*INERTIA-grad_x*(1.0-INERTIA)
			dir_z = dir_z*INERTIA-grad_z*(1.0-INERTIA)
			var length := sqrt(dir_x*dir_x+dir_z*dir_z)
			if length < 1e-9:
				break
			dir_x /= length
			dir_z /= length
			px += dir_x
			pz += dir_z
			if px < low or px >= high or pz < low or pz >= high:
				break
			var jx := int(px)
			var jz := int(pz)
			var s := px-jx
			var t := pz-jz
			var q := jz*N+jx
			var moved := g[q]*(1.0-s)*(1.0-t)+g[q+1]*s*(1.0-t)+g[q+N]*(1.0-s)*t+g[q+N+1]*s*t
			var delta := moved-height
			var capacity := maxf(-delta*speed*water*CAPACITY,MIN_CAPACITY)
			if sediment > capacity or delta > 0.0:
				var amount := minf(delta,sediment) if delta > 0.0 else (sediment-capacity)*DEPOSIT
				sediment -= amount
				g[k] += amount*(1.0-u)*(1.0-v)
				g[k+1] += amount*u*(1.0-v)
				g[k+N] += amount*(1.0-u)*v
				g[k+N+1] += amount*u*v
				silt[k] += amount
			else:
				var amount := minf((capacity-sediment)*ERODE,-delta)
				for m in brush:
					g[k+bx[m]] -= amount*bw[m]
				sediment += amount
			speed = sqrt(maxf(0.0,speed*speed-delta*GRAVITY))
			water *= 1.0-EVAPORATE
			flow[k] += water
	for m in g.size():
		heights[m] = g[m]/SCALE
		silt[m] /= SCALE

# The sandstone plateau steps down in ledges.
func _terrace() -> void:
	for m in heights.size():
		var weight := plateau[m]
		var h := heights[m]
		if weight < 0.01 or h < 1.0:
			continue
		heights[m] = lerpf(h,_ledges(h,17.0),weight)

func _ledges(h: float,step: float) -> float:
	var t := h/step
	var k := floorf(t)
	return (k+smoothstep(0.6,1.0,t-k))*step

# A smooth course through the control points (Catmull-Rom, a sample every ~4 m),
# swung side to side by noise so it meanders. Returns [points, distance along].
func _course(controls: Array,wiggle: float,period: float,seed: int) -> Array:
	var smooth := PackedVector2Array()
	var last := controls.size()-1
	for p in last:
		var p0: Vector2 = controls[maxi(p-1,0)]
		var p1: Vector2 = controls[p]
		var p2: Vector2 = controls[p+1]
		var p3: Vector2 = controls[mini(p+2,last)]
		var steps := ceili(p1.distance_to(p2)/4.0)
		for k in steps:
			var t := float(k)/steps
			smooth.append(0.5*(2.0*p1+(p2-p0)*t+(2.0*p0-5.0*p1+4.0*p2-p3)*t*t+(3.0*p1-p0-3.0*p2+p3)*t*t*t))
	smooth.append(controls[last])
	var sway := _noise(seed,period,2)
	var points := PackedVector2Array()
	var run := 0.0
	for k in smooth.size():
		if k > 0:
			run += smooth[k].distance_to(smooth[k-1])
		var tangent := (smooth[mini(k+1,smooth.size()-1)]-smooth[maxi(k-1,0)]).normalized()
		points.append(smooth[k]+Vector2(-tangent.y,tangent.x)*sway.get_noise_1d(run)*wiggle)
	var along := PackedFloat32Array([0.0])
	for k in range(1,points.size()):
		along.append(along[k-1]+points[k].distance_to(points[k-1]))
	return [points,along]

# Distance from every sample near a course to its closest course point, and how far along
# the course that point is. Seeds the samples on the course, then sweeps nearest points
# forward and back (dead reckoning). Covers the course's box grown by reach.
func _nearest(course: Array,reach: float) -> Dictionary:
	var points: PackedVector2Array = course[0]
	var along: PackedFloat32Array = course[1]
	var lo := Vector2(INF,INF)
	var hi := Vector2(-INF,-INF)
	for p in points:
		lo = lo.min(p)
		hi = hi.max(p)
	var i0 := clampi(floori((lo.x-reach+HALF)/CELL),0,N-1)
	var i1 := clampi(ceili((hi.x+reach+HALF)/CELL),0,N-1)
	var j0 := clampi(floori((lo.y-reach+HALF)/CELL),0,N-1)
	var j1 := clampi(ceili((hi.y+reach+HALF)/CELL),0,N-1)
	var w := i1-i0+1
	var h := j1-j0+1
	var nearest := PackedInt32Array()
	nearest.resize(w*h)
	nearest.fill(-1)
	var dist := PackedFloat32Array()
	dist.resize(w*h)
	dist.fill(INF)
	for k in points.size():
		var ci := roundi((points[k].x+HALF)/CELL)-i0
		var cj := roundi((points[k].y+HALF)/CELL)-j0
		for j in range(maxi(cj-1,0),mini(cj+2,h)):
			for i in range(maxi(ci-1,0),mini(ci+2,w)):
				var d := Vector2(-HALF+(i+i0)*CELL,-HALF+(j+j0)*CELL).distance_to(points[k])
				if d < dist[j*w+i]:
					dist[j*w+i] = d
					nearest[j*w+i] = k
	var ox := PackedInt32Array([-1,0,1,-1])
	var oz := PackedInt32Array([-1,-1,-1,0])
	for sweep in 2:
		var sign := 1 if sweep == 0 else -1
		for row in h:
			var j := row if sweep == 0 else h-1-row
			var z := -HALF+(j+j0)*CELL
			for col in w:
				var i := col if sweep == 0 else w-1-col
				var at := Vector2(-HALF+(i+i0)*CELL,z)
				var q := j*w+i
				for o in 4:
					var ni := i+ox[o]*sign
					var nj := j+oz[o]*sign
					if ni < 0 or nj < 0 or ni >= w or nj >= h:
						continue
					var k := nearest[nj*w+ni]
					if k < 0:
						continue
					var d := at.distance_to(points[k])
					if d < dist[q]:
						dist[q] = d
						nearest[q] = k
	var run := PackedFloat32Array()
	run.resize(w*h)
	for q in w*h:
		run[q] = along[nearest[q]] if nearest[q] >= 0 else 0.0
	return {"i0": i0,"j0": j0,"w": w,"h": h,"dist": dist,"along": run}

# Cut a channel along a course: a bed sloping from start_bed to end_bed, a floor of half_width,
# then walls rising at wall_slope (bumpy by rough, optionally in ledges), merged with a soft minimum.
# head: meters over which the cut deepens from nothing at the course start, so a valley head
# narrows into the slope instead of ending in a round pit.
func _carve(course: Array,start_bed: float,end_bed: float,half_width: float,wall_slope: float,ledge: float,soft: float,rough: float,head := 0.0) -> void:
	var reach := half_width+360.0/wall_slope
	var near := _nearest(course,reach)
	var along: PackedFloat32Array = near.along
	var dist: PackedFloat32Array = near.dist
	var total: float = course[1][course[1].size()-1]
	var bumps := _noise(83,110.0,2)
	var w: int = near.w
	var i0: int = near.i0
	var j0: int = near.j0
	var rows: int = near.h
	for j in rows:
		for i in w:
			var q := j*w+i
			if dist[q] > reach:
				continue
			var x := -HALF+(i+i0)*CELL
			var z := -HALF+(j+j0)*CELL
			var bed := lerpf(start_bed,end_bed,along[q]/total)
			var rise := maxf(0.0,dist[q]-half_width)*wall_slope
			if rough > 0.0:
				rise *= 1.0+bumps.get_noise_2d(x,z)*rough
			if ledge > 0.0:
				rise = _ledges(rise,ledge)
			var target := bed+rise
			var m := (j+j0)*N+i+i0
			var h := heights[m]
			var cut := minf(h,target)
			if soft > 0.0:
				var blend := maxf(soft-absf(h-target),0.0)/soft
				cut -= blend*blend*soft*0.25
			if head > 0.0:
				cut = lerpf(h,cut,smoothstep(0.0,head,along[q]))
			heights[m] = cut

# Water in the river channel, faded at the banks.
func _mark_river(course: Array) -> void:
	var near := _nearest(course,16.0)
	var dist: PackedFloat32Array = near.dist
	var along: PackedFloat32Array = near.along
	var w: int = near.w
	var rows: int = near.h
	for j in rows:
		for i in w:
			var q := j*w+i
			var width := lerpf(0.35,1.0,smoothstep(0.0,700.0,along[q])) # a brook at the spring
			river[(j+near.j0)*N+i+near.i0] = 1.0-smoothstep(4.5*width,9.0*width,dist[q])

func _flatten_airbase() -> void:
	var half := L.AIRBASE_PAD*0.5
	for j in N:
		for i in N:
			var at := L.airbase_local(-HALF+i*CELL,-HALF+j*CELL)
			var outside := maxf(absf(at.x)-half.x,absf(at.y)-half.y)
			if outside > 140.0:
				continue
			var weight := 1.0-smoothstep(0.0,140.0,outside)
			var m := j*N+i
			heights[m] = lerpf(heights[m],L.AIRBASE_HEIGHT,weight)

# Nothing but open sea along the map border, so the ocean beyond lines up.
func _edges() -> void:
	for j in N:
		for i in N:
			var d := minf(minf(i,N-1-i),minf(j,N-1-j))*CELL
			if d > 480.0:
				continue
			var keep := smoothstep(60.0,480.0,d)
			var m := j*N+i
			heights[m] = lerpf(L.SEA_FLOOR,heights[m],keep)

# Sun shadows: sweep rows from the sun's side, carrying the tallest horizon toward the sun.
func _sunlight(direction := L.SUN) -> PackedFloat32Array:
	var sun := direction.normalized()
	var flat := Vector2(sun.x,sun.z)
	var rise := sun.y/flat.length()
	flat = flat.normalized()
	var light := PackedFloat32Array()
	light.resize(N*N)
	var horizon := PackedFloat32Array()
	horizon.resize(N*N)
	# March across the axis that moves fastest toward the sun.
	var along_z := absf(flat.y) >= absf(flat.x)
	var step_cells := 1.0/absf(flat.y if along_z else flat.x)
	var drift := (flat.x/absf(flat.y)) if along_z else (flat.y/absf(flat.x))
	var drop := step_cells*CELL*rise
	var forward := 1 if (flat.y if along_z else flat.x) > 0.0 else -1
	var order := range(N-1,-1,-1) if forward > 0 else range(N)
	var first := true
	var previous := 0
	for line: int in order:
		for c in N:
			var m := line*N+c if along_z else c*N+line
			var ground := maxf(heights[m],0.0)
			if first:
				horizon[m] = ground
				light[m] = 1.0
				continue
			var from := c+drift
			var f := clampf(from,0.0,N-1.001)
			var fi := int(f)
			var ft := f-fi
			var a := previous*N+fi if along_z else fi*N+previous
			var b := a+(1 if along_z else N)
			var incoming := lerpf(horizon[a],horizon[b],ft)-drop
			if from < 0.0 or from > N-1:
				incoming = -INF
			horizon[m] = maxf(ground,incoming)
			light[m] = clampf(1.0-(incoming-ground)/2.5,0.0,1.0)
		first = false
		previous = line
	return _blur(light,1)

# Separate single-channel bake. All other missions retain the original shade map.
func _save_dawn() -> Error:
	var light := _sunlight(L.RELAY_SUN)
	var mask := Image.create_from_data(N,N,false,Image.FORMAT_RF,light.to_byte_array())
	mask.convert(Image.FORMAT_R8)
	return ResourceSaver.save(mask,"res://maps/coast/occupation/horizon.res",ResourceSaver.FLAG_COMPRESS)

# How much a spot stands out of (1) or sinks into (0) its surroundings.
func _relief() -> PackedFloat32Array:
	var ground := PackedFloat32Array(heights)
	for m in ground.size():
		ground[m] = maxf(ground[m],0.0)
	var near := _blur(ground,3)
	var wide := _blur(ground,14)
	var out := PackedFloat32Array()
	out.resize(N*N)
	for m in out.size():
		out[m] = clampf(0.5+(ground[m]-near[m])/14.0+(ground[m]-wide[m])/90.0,0.0,1.0)
	return out

func _blur(field: PackedFloat32Array,radius: int) -> PackedFloat32Array:
	var temp := PackedFloat32Array()
	temp.resize(N*N)
	var out := PackedFloat32Array()
	out.resize(N*N)
	var span := 2*radius+1
	for j in N:
		var sum := 0.0
		for k: int in range(-radius,radius+1):
			sum += field[j*N+clampi(k,0,N-1)]
		for i in N:
			temp[j*N+i] = sum/span
			sum += field[j*N+mini(i+radius+1,N-1)]-field[j*N+maxi(i-radius,0)]
	for i in N:
		var sum := 0.0
		for k: int in range(-radius,radius+1):
			sum += temp[clampi(k,0,N-1)*N+i]
		for j in N:
			out[j*N+i] = sum/span
			sum += temp[mini(j+radius+1,N-1)*N+i]-temp[maxi(j-radius,0)*N+i]
	return out

# Forest, fields, sandstone and river water as 0..1 weights.
func _cover() -> Array[PackedFloat32Array]:
	var grove := _noise(53,430.0,3)
	var thicket := _noise(59,110.0,2)
	var wet := _wetness()
	var forest := PackedFloat32Array()
	var fields := PackedFloat32Array()
	forest.resize(N*N)
	fields.resize(N*N)
	for j: int in range(1,N-1):
		var z := -HALF+j*CELL
		for i: int in range(1,N-1):
			var x := -HALF+i*CELL
			var m := j*N+i
			var h := heights[m]
			var slope := Vector2(heights[m+1]-heights[m-1],heights[m+N]-heights[m-N]).length()/(2.0*CELL)
			var at := L.airbase_local(x,z)
			var base := maxf(absf(at.x)-L.AIRBASE_PAD.x*0.5,absf(at.y)-L.AIRBASE_PAD.y*0.5)
			var open := smoothstep(60.0,220.0,base)
			open *= smoothstep(L.TOWN_RADIUS*0.75,L.TOWN_RADIUS*1.2,Vector2(x,z).distance_to(L.TOWN))
			open *= 1.0-river[m]
			# Woods gather on hillsides and in damp hollows; open meadow on the flats.
			var hillside := smoothstep(0.05,0.3,slope)*0.22
			var trees := smoothstep(-0.05,0.3,grove.get_noise_2d(x,z)*0.85+thicket.get_noise_2d(x,z)*0.4+wet[m]*0.45+hillside-0.16)
			trees *= smoothstep(2.5,7.0,h)*(1.0-smoothstep(170.0,235.0,h))
			trees *= 1.0-smoothstep(0.55,0.9,slope)
			trees *= 1.0-farmland[m]*0.92
			trees *= 1.0-sandstone[m]*0.75
			forest[m] = trees*open
			var farm := farmland[m]*(1.0-smoothstep(0.07,0.18,slope))*smoothstep(1.5,3.5,h)
			fields[m] = farm*open
	return [forest,fields,sandstone,river]

func _wetness() -> PackedFloat32Array:
	var spread := _blur(flow,2)
	var out := PackedFloat32Array()
	out.resize(N*N)
	for m in out.size():
		out[m] = 1.0-exp(-spread[m]/6.0)
	return out

func _pack(channels: Array) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(N*N*4)
	for m in N*N:
		for c in 4:
			bytes[m*4+c] = clampi(roundi(channels[c][m]*255.0),0,255)
	return Image.create_from_data(N,N,false,Image.FORMAT_RGBA8,bytes)

func _save(light: PackedFloat32Array,relief: PackedFloat32Array,cover: Array[PackedFloat32Array]) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://maps/coast"))
	var height := Image.create_from_data(N,N,false,Image.FORMAT_RF,heights.to_byte_array())
	height.convert(Image.FORMAT_RH)
	ResourceSaver.save(height,"res://maps/coast/height.res",ResourceSaver.FLAG_COMPRESS)
	var wet := _wetness()
	var settled := PackedFloat32Array()
	settled.resize(N*N)
	for m in settled.size():
		settled[m] = 1.0-exp(-silt[m]/1.5)
	ResourceSaver.save(_pack([light,relief,wet,settled]),"res://maps/coast/shade.res",ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(_pack(cover),"res://maps/coast/cover.res",ResourceSaver.FLAG_COMPRESS)
	var top := -INF
	var land := 0
	for h in heights:
		top = maxf(top,h)
		if h > 0.0: land += 1
	print("highest %.0f m, land %.0f%%" % [top,100.0*land/heights.size()])

# Top-down check image: rough version of the terrain colors with sun and shadows.
func _preview(path: String,light: PackedFloat32Array,relief: PackedFloat32Array,cover: Array[PackedFloat32Array]) -> void:
	var sun := L.SUN.normalized()
	var image := Image.create_empty(N,N,false,Image.FORMAT_RGB8)
	for j: int in range(1,N-1):
		for i: int in range(1,N-1):
			var m := j*N+i
			var h := heights[m]
			var normal := Vector3(heights[m-1]-heights[m+1],2.0*CELL,heights[m-N]-heights[m+N]).normalized()
			var color: Color
			if h < 0.0:
				color = Color("#2b74b8").lerp(Color("#4fb7cf"),smoothstep(-14.0,0.0,h))
			elif cover[3][m] > 0.5:
				color = Color("#3f93c4")
			elif h < 1.6:
				color = Color("#e6d69c")
			else:
				color = Color("#62a63f").lerp(Color("#8aa356"),smoothstep(40.0,150.0,h))
				color = color.lerp(Color("#d9b05a"),cover[1][m]*0.6)
				color = color.lerp(Color("#2f6e31"),cover[0][m])
				color = color.lerp(Color("#c98450"),cover[2][m]*smoothstep(8.0,20.0,h))
				if normal.y < 0.78: color = Color("#8b8478") if cover[2][m] < 0.5 else Color("#b06a3e")
				if h > 215.0 and normal.y > 0.7: color = Color("#f1f4f4")
			var lit := 0.55+0.45*maxf(normal.dot(sun),0.0)*light[m] if h > 0.0 else 0.9+0.1*light[m]
			lit *= 0.8+0.4*relief[m] if h > 0.0 else 1.0
			image.set_pixel(i,j,color*lit)
	if not path.ends_with("_full.png"): image.resize(820,820,Image.INTERPOLATE_BILINEAR)
	image.save_png(path)
