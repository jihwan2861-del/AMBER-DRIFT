extends RefCounted

# Coast control points in chart coordinates. Rasterize once, then warp in world space.
const LAND := [
	[[-80,-60],[865,-60],[832,28],[765,47],[782,79],[861,100],[825,135],[742,123],[703,97],[665,118],[628,164],[561,180],[515,151],[546,121],[617,91],[568,70],[502,79],[439,120],[398,112],[369,154],[333,180],[272,168],[238,206],[179,220],[162,181],[209,154],[180,123],[122,143],[66,189],[-70,203]],
	[[-60,270],[42,234],[102,247],[174,288],[245,269],[298,223],[349,228],[398,189],[455,181],[468,199],[422,221],[397,259],[358,282],[373,315],[439,374],[-60,426]],
	[[453,404],[513,315],[485,268],[507,238],[562,264],[604,225],[668,214],[705,161],[765,186],[838,179],[891,144],[875,85],[955,34],[1040,13],[1060,415],[792,406],[823,310],[771,275],[755,231],[699,245],[685,301],[600,295],[556,390]],
	[[60,190],[118,162],[128,201],[97,226],[66,213]],
	[[427,138],[483,112],[501,137],[470,163],[438,164]],
	[[404,287],[454,246],[465,291],[438,327]],
	[[852,235],[888,210],[924,244],[891,278]]
]
static var mask := PackedByteArray()
var warp := FastNoiseLite.new()
var hills := FastNoiseLite.new()

func _init():
	warp.seed = 179
	warp.frequency = 0.0024
	warp.fractal_octaves = 5
	warp.fractal_gain = 0.54
	hills.seed = 719
	hills.frequency = 0.0038
	if not mask.is_empty(): return
	mask.resize(1200*600)
	for poly in LAND:
		for row in 600:
			var y := row-120
			var hits := PackedInt32Array()
			for k in poly.size():
				var a: Array = poly[k-1]
				var b: Array = poly[k]
				if (a[1]>y) != (b[1]>y):
					hits.append(roundi(a[0]+float(y-a[1])*(b[0]-a[0])/(b[1]-a[1]))+120)
			hits.sort()
			for k in range(0,hits.size(),2):
				for x in range(hits[k],hits[k+1]): mask[row*1200+x] = 1
	# Two-pass distance to shore, signed at sampling time.
	for y in range(1,599):
		for x in range(1,1199):
			var i := y*1200+x
			if mask[i]: mask[i] = mini(80,1+mini(mask[i-1],mask[i-1200]))
	for y in range(598,0,-1):
		for x in range(1198,0,-1):
			var i := y*1200+x
			if mask[i]: mask[i] = mini(mask[i],1+mini(mask[i+1],mask[i+1200]))

func elevation(x: float,z: float) -> float:
	var u := roundi(600+x/6+warp.get_noise_2d(x,z)*54)
	var v := roundi(296+z/11.25+warp.get_noise_2d(x+3781,z-910)*31)
	if u<1 or v<1 or u>=1199 or v>=599: return -4
	var d := mask[v*1200+u]
	if d == 0: return -3
	var ridge := 1.0-absf(hills.get_noise_2d(x,z))
	var belt := smoothstep(-0.42,0.48,warp.get_noise_2d(x*0.46-194,z*0.46))
	return minf(16,d*1.2)+smoothstep(2,24,d)*pow(ridge,3)*belt*66