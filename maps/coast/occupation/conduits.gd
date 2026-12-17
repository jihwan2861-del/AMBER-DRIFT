extends "res://maps/coast/occupation/yard_mesh.gd"
## Follow one bank at a fixed elevation. Anchor each bracket into the sampled
## cliff, not into a flat strip across the river.
const Route := preload("res://maps/coast/relay_route.gd")
const PAIR := 2.54
const SIZE := 2.10

func follow(parent: Node3D,world: Node3D,leg: int,side: int,start: float,end: float,h: float) -> void:
	var a: Vector2 = Route.GATES[leg-1]
	var b: Vector2 = Route.GATES[leg]
	var right := a.direction_to(b).rotated(PI*0.5)*side
	var count := ceili(a.distance_to(b)*(end-start)/28.0)
	var last := Vector3.ZERO
	for i in count+1:
		var center := a.lerp(b,lerpf(start,end,float(i)/count))
		var depth := 30.0
		while depth < 140.0:
			var wall := center+right*depth
			if world.height_at(wall.x,wall.y)>h-2.0: break
			depth += 1.5
		var joint := Route.point(center+right*(depth-5),h)
		if i>0: _segment(last,joint,side,i,i==count)
		last = joint
	mount(parent,"CoolingLine"+str(leg))

func _segment(a: Vector3,b: Vector3,side: int,index: int,finish: bool) -> void:
	var axis := a.direction_to(b)
	var out := axis.cross(UP)*side
	var basis := Basis(axis,UP,axis.cross(UP))
	for d: float in [-PAIR,PAIR]:
		var shift := UP*d
		tube(a+shift-axis,b+shift+axis,SIZE,ALLOY,12)
		for x: float in [0.20,0.72]:
			var belt := a.lerp(b,x)+shift
			tube(belt,belt+axis*0.5,SIZE+0.08,CARBON,12)
		if (index%2==0)==(d>0):
			var stripe := a.lerp(b,0.28)+shift
			tube(stripe,stripe+axis*5.8,SIZE+0.057,OCHRE,12)
		tube(a+shift-axis*2.6,a+shift+axis*2.6,SIZE+0.21,DARK,10)
		if finish: tube(b+shift-axis,b+shift+axis*1.1,SIZE+0.2,DARK,10,PLATE,true)
	for p in [a,b] if finish else [a]:
		# A thin bright strap in front of the pipes, a web sunk into the cliff behind.
		box(p+out*5.5,Vector3(4.7,13.5,15.7),DARK,DUCTS,basis)
		box(p,Vector3(2.6,11.9,6.1),STEEL,PLATE,basis)
		box(p-out*3.16,Vector3(1.14,11.9,0.45),IVORY,PLATE,basis)
		for y: float in [-5.74,5.74]:
			var cap: Vector3 = p+UP*y
			box(cap,Vector3(4.9,1.1,7.6),DARK,PLATE,basis)
			var lamp := cap-out*3.85
			strip(lamp-axis*1.47,lamp+axis*1.47,0.35,AMBER,0.82)
			if y>0:
				box(cap+UP,Vector3(1,1.7,1),AMBER,LIGHT)
				glow(cap+UP,6.6,AMBER,0.81)
