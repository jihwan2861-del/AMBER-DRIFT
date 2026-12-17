extends RefCounted
## Metres in the coast's X/Z plane. Bearings are clockwise from north.
const STATION := Vector2(900,1020)
const ENTRY := Vector2(1040,1630)
const APPROACH_RADIUS := 1380.0
const BEARINGS := [0,90,270,180]

static func approach(degrees: float) -> Vector2:
	return STATION + Vector2.UP.rotated(deg_to_rad(degrees))*APPROACH_RADIUS
