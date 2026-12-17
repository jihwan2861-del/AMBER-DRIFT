shader_type spatial;
render_mode unshaded, cull_disabled;
// Trees, houses and airbase buildings: vertex colors on flat facets, in the baked ridge shadows.
// With tinted on, vertices whose color alpha is 1 (canopy, roof) take a tint chosen per instance.
// With foliage on (trees, rocks), each one settles with distance into one ground color.
#include "res://maps/coast/coast_common.gdshaderinc"

uniform sampler2D shade_map : filter_linear, repeat_disable;
uniform bool tinted = false;
uniform bool pick_one = false; // one of the four tints per instance, instead of a blend of the first two
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
uniform vec3 tint_c : source_color = vec3(1.0);
uniform vec3 tint_d : source_color = vec3(1.0);
uniform bool foliage = false;
uniform vec3 settle_color : source_color = vec3(0.24, 0.46, 0.22); // what a far one fades toward

varying vec3 world;
varying vec3 paint;
varying float settle;
varying float lamp; // color alpha 0.5 is a light: it keeps its own color in any light

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	paint = COLOR.rgb;
	vec3 tint = COLOR.rgb;
	if (tinted) {
		// Each instance picks its color from where it stands, so no per-instance data is needed.
		float r = coast_hash(MODEL_MATRIX[3].xz * 0.173);
		tint = pick_one ? (r < 0.25 ? tint_a : r < 0.5 ? tint_b : r < 0.75 ? tint_c : tint_d) : mix(tint_a, tint_b, r);
		paint = mix(COLOR.rgb, tint, COLOR.a);
	}
	lamp = foliage ? 0.0 : step(abs(COLOR.a - 0.5), 0.1);
	if (lamp > 0.5) paint = COLOR.rgb;
	settle = 0.0;
	if (foliage) {
		// A far tree is a few pixels. Its trunk, its own tint and the split between its sunny
		// and shaded sides would dot the forest, so past 60 m they fade: the trunk into the
		// crown, the crown halfway to a canopy green near the forest floor under the trees.
		settle = smoothstep(60.0, 320.0, distance(world, CAMERA_POSITION_WORLD));
		paint = mix(mix(paint, tint, settle), settle_color, settle * 0.55);
	}
}

void fragment() {
	vec3 normal = normalize(cross(dFdx(world), dFdy(world)));
	if (dot(normal, CAMERA_POSITION_WORLD - world) < 0.0) normal = -normal;
	vec4 shade = texture(shade_map, coast_uv(world.xz));
	shade.r *= cloud_sun(world);
	vec3 light = coast_light(normal, shade.r, 0.62);
	// A far crown is lit like the ground it covers, whichever way its facets face.
	light = mix(light, coast_light(vec3(0.0, 1.0, 0.0), shade.r, 0.62), settle * 0.85);
	ALBEDO = mix(paint * (light + ring_spill(world)), paint, lamp);
}
