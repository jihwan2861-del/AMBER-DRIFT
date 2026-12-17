extends RefCounted
## X/Z metres in the same coordinate space as CoastLayout and the briefing.
const ENTRY := Vector2(550,1880)
const GATES := [
	Vector2(-250,1130), Vector2(-1420,435), Vector2(-2040,-300),
	Vector2(-2205,-665), Vector2(-1875,-990), Vector2(-2100,-1330),
	Vector2(-1725,-1690), Vector2(-1970,-2040), Vector2(-1795,-2380),
	Vector2(-2330,-2390),
]
const SITES := [
	Vector2(-3090,-2490), Vector2(-3610,-1650), Vector2(-3270,-760),
	Vector2(-2910,180), Vector2(-2040,750),
]
const EXIT := Vector2(-1570,1660)
const EXIT_RADIUS := 200.0
const LIMIT := 120.0
const GUIDE_HEIGHT := 98.0

static func point(xz: Vector2, altitude := GUIDE_HEIGHT) -> Vector3:
	return Vector3(xz.x,altitude,xz.y)
