extends RefCounted
## The same four silhouettes identify a hangar station on the rail and in its header.
enum { AIRFRAME, EQUIPMENT, UPGRADE, SETTINGS }

static func draw(canvas: Control, index: int, center: Vector2, tint: Color, radius := 10.0) -> void:
	var density := maxf(1.0,canvas.get_global_transform_with_canvas().x.length())
	var unit := radius/10.0*density
	var scale_icon := Transform2D.IDENTITY.scaled(Vector2.ONE*unit)
	canvas.draw_set_transform(center,0,Vector2.ONE/density)
	match index:
		AIRFRAME:
			var shape := PackedVector2Array([
				Vector2(0,-10),Vector2(1.6,-6),Vector2(2,-2),Vector2(9,3),
				Vector2(9,5),Vector2(2,3),Vector2(1.5,6.5),Vector2(4,8.5),
				Vector2(4,10),Vector2(0,9),Vector2(-4,10),Vector2(-4,8.5),
				Vector2(-1.5,6.5),Vector2(-2,3),Vector2(-9,5),Vector2(-9,3),
				Vector2(-2,-2),Vector2(-1.6,-6)
			])
			shape = scale_icon*shape
			canvas.draw_colored_polygon(shape,tint)
			shape.append(shape[0])
			canvas.draw_polyline(shape,tint,1.0,true)
		EQUIPMENT:
			canvas.draw_polyline(scale_icon*PackedVector2Array([Vector2(0,-9),Vector2(9,-4),Vector2(0,1),Vector2(-9,-4),Vector2(0,-9)]),tint,1.8*unit,true)
			for y in [0,4]:
				canvas.draw_polyline(scale_icon*PackedVector2Array([Vector2(-9,y),Vector2(0,y+5),Vector2(9,y)]),tint,1.8*unit,true)
		UPGRADE:
			for y in [-8,-1]:
				canvas.draw_polyline(scale_icon*PackedVector2Array([Vector2(-8,y+6),Vector2(0,y),Vector2(8,y+6)]),tint,2.5*unit,true)
		SETTINGS:
			for i in 3:
				var y := i*7-7
				var x := 4 if i==1 else -4
				canvas.draw_line(Vector2(-9,y)*unit,Vector2(9,y)*unit,tint,1.7*unit,true)
				canvas.draw_circle(Vector2(x,y)*unit,2.6*unit,tint,true,-1,true)
	canvas.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
