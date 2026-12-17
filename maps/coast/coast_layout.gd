extends RefCounted
## Layout of the coast map, shared by the bake tool and the flight world.
## World meters; north is -z, east is +x. The aircraft starts over the bay near the origin.

const N := 1025 # height samples per side
const CELL := 8.0 # meters between samples
const HALF := 4096.0 # the map spans -HALF..HALF on x and z
const SEA_FLOOR := -36.0
const STORY_ENTRY := Vector2(-36,170) # Shared by the briefing and the campaign spawn (x, z).
# Toward the sun: low in the south-west, so slopes facing the usual northbound start are lit.
const SUN := Vector3(-0.52,0.55,0.65)
const RELAY_SUN := Vector3(0.560,0.125,-0.821) # Dawn through the eastern canyon

const RIVER := [Vector2(60,-2830),Vector2(-90,-2520),Vector2(70,-2180),Vector2(-140,-1820),Vector2(-110,-1470),
	Vector2(-350,-1120),Vector2(-560,-780),Vector2(-690,-470),Vector2(-790,-180),Vector2(-850,120)]
const CANYON := [Vector2(-1750,-2420),Vector2(-1950,-2050),Vector2(-1760,-1690),Vector2(-2080,-1330),
	Vector2(-1930,-980),Vector2(-2180,-640),Vector2(-2040,-300),Vector2(-1720,60)]
const FJORD := [Vector2(-4300,-2470),Vector2(-3600,-2380),Vector2(-3000,-2500),Vector2(-2400,-2370),
	Vector2(-1750,-2420),Vector2(-1250,-2350)]

const TOWN := Vector2(-600,-500)
const TOWN_RADIUS := 340.0
const AIRBASE := Vector2(1150,-1030)
const AIRBASE_ANGLE := -0.2 # runway heading, radians from +x
const AIRBASE_PAD := Vector2(1150,260) # flattened ground, length x width
const AIRBASE_HEIGHT := 7.0
const RUNWAY := Vector2(900,34)

# Boost ring chains. Each lists ring spots ("points") or a guide "path" with ring spacing
# ("step") and how far across to look for low ground ("seek"); "trace" follows a valley floor.
# "clear" is the gap between the ground and the bottom of each ring.
const BOOST_CHAINS := [
	{"name":"해안","clear":7.0,"points":[Vector2(200,-200),Vector2(440,-260),Vector2(680,-310),Vector2(920,-370),Vector2(1160,-450)]},
	{"name":"강","clear":12.0,"path":[Vector2(-350,-1120),Vector2(-110,-1470),Vector2(-140,-1820),Vector2(70,-2180),Vector2(-90,-2520)],"step":300.0,"seek":70.0},
	{"name":"협곡","clear":8.0,"path":[Vector2(-1720,60),Vector2(-2040,-300),Vector2(-2180,-640),Vector2(-1930,-980)],"step":230.0,"seek":80.0,"trace":true},
	{"name":"피오르","clear":9.0,"path":[Vector2(-1500,-2390),Vector2(-1750,-2420),Vector2(-2400,-2370),Vector2(-3000,-2500)],"step":300.0,"seek":120.0,"trace":true},
	{"name":"활주로","clear":5.0,"points":[Vector2(828,-965),Vector2(1043,-1009),Vector2(1257,-1052),Vector2(1472,-1096)]},
	{"name":"설산","clear":12.0,"points":[Vector2(320,-1880),Vector2(335,-2080),Vector2(320,-2280),Vector2(290,-2480),Vector2(250,-2680),Vector2(200,-2880)]},
	{"name":"섬","clear":8.0,"points":[Vector2(120,1450),Vector2(80,1750),Vector2(10,2050),Vector2(-130,2350),Vector2(-330,2600)]},
	{"name":"마을","clear":18.0,"points":[Vector2(-900,-300),Vector2(-750,-420),Vector2(-600,-540),Vector2(-450,-660),Vector2(-300,-780)]},
]

# Local (along runway, across runway) coordinates of a world point.
static func airbase_local(x: float,z: float) -> Vector2:
	var dx := x-AIRBASE.x
	var dz := z-AIRBASE.y
	return Vector2(dx*cos(AIRBASE_ANGLE)+dz*sin(AIRBASE_ANGLE),-dx*sin(AIRBASE_ANGLE)+dz*cos(AIRBASE_ANGLE))
