shader_type spatial;
render_mode unshaded;
#include "res://flight_sun.gdshaderinc"
varying vec2 ocean;
void vertex() { ocean = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz; }
void fragment() {
	vec3 world = vec3(ocean.x, 0.0, ocean.y);
	float sunlit = cloud_sun(world);
	vec3 base = vec3(0.065, 0.245, 0.35) * mix(sky_fill, vec3(1.0), 0.3 + 0.6 * sunlit * sun_color.g);
	ALBEDO = sea_reflection(base, ocean, CAMERA_POSITION_WORLD - world, sunlit, TIME);
}
