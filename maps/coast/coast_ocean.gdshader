shader_type spatial;
render_mode unshaded, fog_disabled;
// Open sea beyond the map square; inside it the terrain draws its own water.
#include "res://maps/coast/coast_common.gdshaderinc"

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (abs(world.x) < MAP_HALF && abs(world.z) < MAP_HALF) discard;
	vec3 eye = CAMERA_POSITION_WORLD - world;
	vec3 sea = coast_sea(world.xz, 36.0, cloud_sun(world), TIME, length(eye), eye);
	ALBEDO = coast_air(sea, world, eye);
}
