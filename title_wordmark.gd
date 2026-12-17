extends RefCounted

# Upright outlines on an 80-unit cap line. The open A, R and the taller
# amber slash share the same rake as the rest of the lettering.
static var _a := PackedVector2Array([
	Vector2(4,86), Vector2(58,0), Vector2(81,0), Vector2(134,80),
	Vector2(50,80), Vector2(63,60), Vector2(98,60), Vector2(73,26), Vector2(36,86)
])
static var _m := PackedVector2Array([
	Vector2(0,80), Vector2(0,0), Vector2(29,0), Vector2(59,39), Vector2(89,0),
	Vector2(119,0), Vector2(119,80), Vector2(92,80), Vector2(92,35),
	Vector2(60,77), Vector2(59,77), Vector2(27,35), Vector2(27,80)
])
# Split the closed bowls into a spine and an open outline.
static var _spine := PackedVector2Array([Vector2(0,0), Vector2(28,0), Vector2(28,80), Vector2(0,80)])
static var _b := PackedVector2Array([
	Vector2(26,0), Vector2(73,0), Vector2(84,0.7), Vector2(92,3),
	Vector2(98,7), Vector2(101,12), Vector2(102,19), Vector2(102,24),
	Vector2(101,30), Vector2(98,35), Vector2(93,39), Vector2(100,42),
	Vector2(104,47), Vector2(106,53), Vector2(106,60), Vector2(105,66),
	Vector2(102,71), Vector2(97,75), Vector2(91,78), Vector2(83,79.5),
	Vector2(74,80), Vector2(26,80), Vector2(26,60), Vector2(71,60),
	Vector2(75,59), Vector2(77,57), Vector2(77,52), Vector2(75,49),
	Vector2(71,48), Vector2(26,48), Vector2(26,30), Vector2(68,30),
	Vector2(72,29), Vector2(74,27), Vector2(74,23), Vector2(72,21),
	Vector2(68,20), Vector2(26,20)
])
static var _e := PackedVector2Array([
	Vector2(0,80), Vector2(0,0), Vector2(94,0), Vector2(84,20),
	Vector2(28,20), Vector2(28,30), Vector2(86,30), Vector2(76,49),
	Vector2(28,49), Vector2(28,60), Vector2(96,60), Vector2(86,80)
])
static var _r := PackedVector2Array([
	Vector2(26,0), Vector2(71,0), Vector2(82,0.6),
	Vector2(90,3), Vector2(96,7), Vector2(100,13), Vector2(101,19),
	Vector2(101,32), Vector2(100,38), Vector2(97,43), Vector2(92,47),
	Vector2(85,50), Vector2(76,52), Vector2(101,80), Vector2(73,80),
	Vector2(46,52), Vector2(26,52), Vector2(26,44), Vector2(33,34),
	Vector2(65,34), Vector2(70,33), Vector2(73,30), Vector2(73,24),
	Vector2(71,21), Vector2(66,20), Vector2(26,20)
])
static var _d := PackedVector2Array([
	Vector2(26,0), Vector2(71,0), Vector2(83,1), Vector2(91,4),
	Vector2(97,8), Vector2(101,14), Vector2(103,21), Vector2(103,59),
	Vector2(101,66), Vector2(97,72), Vector2(91,76), Vector2(83,79),
	Vector2(71,80), Vector2(26,80), Vector2(26,60), Vector2(64,60),
	Vector2(69,59), Vector2(73,56), Vector2(74,52), Vector2(74,28),
	Vector2(73,24), Vector2(69,21), Vector2(64,20), Vector2(26,20)
])
static var _f := PackedVector2Array([
	Vector2(0,80), Vector2(0,0), Vector2(94,0), Vector2(84,20), Vector2(28,20),
	Vector2(28,30), Vector2(84,30), Vector2(76,49), Vector2(28,49), Vector2(28,80)
])
static var _t := PackedVector2Array([
	Vector2(10,0), Vector2(106,0), Vector2(96,20), Vector2(66,20),
	Vector2(66,80), Vector2(38,80), Vector2(38,20), Vector2(0,20)
])
static var _slash := PackedVector2Array([Vector2(644,-46), Vector2(623,44), Vector2(586,134), Vector2(605,44)])
static var _heat := PackedColorArray([Color("ff7c08"), Color("ffa000"), Color("ffd22a"), Color("ffae00")])

static func draw(canvas: CanvasItem, center: Vector2, width: float) -> void:
	if width <= 0.0: return
	var k := width / 1161.0
	var placement := Transform2D(Vector2(k,0), Vector2(-0.525,1)*k, center-Vector2(538.5,44)*k)
	_letter(canvas,placement,_a)
	_letter(canvas,placement.translated_local(Vector2(141,0)),_m)
	_letter(canvas,placement.translated_local(Vector2(271,0)),_b,true)
	_letter(canvas,placement.translated_local(Vector2(383,0)),_e)
	_letter(canvas,placement.translated_local(Vector2(483,0)),_r,true)
	_letter(canvas,placement.translated_local(Vector2(661,0)),_d,true)
	_letter(canvas,placement.translated_local(Vector2(774,0)),_r,true)
	_letter(canvas,placement.translated_local(Vector2(882,0)),_spine)
	_letter(canvas,placement.translated_local(Vector2(922,0)),_f)
	_letter(canvas,placement.translated_local(Vector2(1013,0)),_t)
	var spark := placement * _slash
	canvas.draw_polygon(spark,_heat)
	spark.append(spark[0])
	canvas.draw_polyline(spark,Color("ffac00aa"),0.65,true)

static func _letter(canvas: CanvasItem, placement: Transform2D, outline: PackedVector2Array, with_spine := false) -> void:
	if with_spine:
		_letter(canvas,placement,_spine)
	var points := placement * outline
	canvas.draw_colored_polygon(points,Color.WHITE)
	points.append(points[0])
	canvas.draw_polyline(points,Color("ffffffcc"),0.65,true)
