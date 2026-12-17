shader_type spatial;
render_mode unshaded, cull_disabled;
// Rocks: flat facets lit in a few bands by the sun, cut by the baked ridge shadows. On sandstone,
// strata run across the sides in the rock's own height, wavy and of uneven thickness, pale and
// rusty layers among the plain ones; tops carry a dusting of sand and the foot sits darker in
// the ground. Granite gets patches of lichen instead. The fine grain fades out before it could
// shimmer, and far rocks settle toward the ground they lie on, so the plateau does not speckle.
// Vertex color rgb × 2 scales the instance tint; alpha is how strongly the strata show.
#include "res://maps/coast/coast_common.gdshaderinc"

uniform sampler2D shade_map : filter_linear, repeat_disable;
uniform vec3 tint_a : source_color = vec3(0.72, 0.4, 0.24);
uniform vec3 tint_b : source_color = vec3(0.86, 0.6, 0.38);
uniform vec3 pale : source_color = vec3(0.93, 0.78, 0.57); // pale layers
uniform vec3 rust : source_color = vec3(0.56, 0.29, 0.19); // rusty layers
uniform vec3 dust : source_color = vec3(0.8, 0.65, 0.44); // what settles on top
uniform vec3 lichen_color : source_color = vec3(0.6, 0.62, 0.4);
uniform vec3 settle_color : source_color = vec3(0.74, 0.55, 0.36);
uniform float strata = 1.0;
uniform float lichen = 0.0;
uniform float layer_height = 0.42; // in the mesh's own units
uniform float light_steps = 4.0;

varying vec3 world;
varying vec3 facet; // the facet's own normal, in the world
varying vec3 local;
varying vec3 paint;
varying float layered;
varying float settle;
varying flat float seed;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The old striped boulders on nearly vertical walls float above the new bedding.
	// Sink only the low sandstone cluster into the wall for the occupied coast.
	if (occupation_dawn && strata > 0.5 && MODEL_MATRIX[3].y < 94.0) {
		VERTEX *= 0.001;
		VERTEX.y -= 5.0;
	}
	local = VERTEX;
	facet = normalize(transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL);
	seed = coast_hash(MODEL_MATRIX[3].xz * 0.173);
	paint = mix(tint_a, tint_b, seed) * COLOR.rgb * 2.0;
	layered = COLOR.a * strata;
	settle = smoothstep(70.0, 340.0, distance(world, CAMERA_POSITION_WORLD));
}

void fragment() {
	vec3 normal = normalize(facet);
	float far = distance(world, CAMERA_POSITION_WORLD);
	float fine = 1.0 - smoothstep(45.0, 130.0, far);
	vec3 color = paint;
	// Strata: bands of the rock's height, bent a little around it and of uneven thickness.
	float around = atan(local.z, local.x);
	float u = local.y / layer_height + 0.22 * sin(around * 2.0 + seed * 19.0) + 0.08 * sin(around * 5.0 + seed * 7.0);
	u += 0.3 * sin(local.y * 1.3 + seed * 4.0);
	float layer = floor(u);
	float pick = coast_hash(vec2(layer * 1.7 + 3.0, seed * 53.0 + 11.0));
	vec3 banded = pick < 0.24 ? mix(color, pale, 0.5) : (pick < 0.46 ? mix(color, rust, 0.45) : color * (pick < 0.6 ? 0.92 : 1.0));
	// A thin darker seam under each layer, only up close.
	banded *= 1.0 - 0.1 * step(fract(u), 0.12) * fine;
	float side = 1.0 - smoothstep(0.55, 0.75, normal.y);
	color = mix(color, banded, layered * side);
	// Sand on the flat tops, lichen on granite where the rain runs off slowest.
	float top = smoothstep(0.6, 0.82, normal.y);
	color = mix(color, dust, top * 0.25 * strata);
	vec2 patch_cell = floor(local.xz * 2.6 + vec2(floor(local.y * 2.6) * 0.37, 0.0));
	float spots = step(0.7, coast_hash(patch_cell + seed * 37.0)) * smoothstep(0.25, 0.6, normal.y);
	color = mix(color, lichen_color, spots * lichen * 0.55);
	// Grain: small cubes of the rock's own space, a little lighter or darker, gone by 100 m.
	float grain = coast_hash(floor(local.xz * 7.0) + floor(local.y * 7.0) * vec2(7.1, 3.3) + seed * 13.0);
	color *= 1.0 + (grain - 0.5) * 0.1 * (1.0 - smoothstep(35.0, 100.0, far));
	// The foot is darker where it meets the ground.
	color *= mix(0.74, 1.0, smoothstep(-0.35, 0.9, local.y));
	vec4 shade = texture(shade_map, coast_uv(world.xz));
	shade.r *= cloud_sun(world);
	float facing = clamp(dot(normal, normalize(sun_direction)), 0.0, 1.0) * shade.r;
	// Rounded to the nearest band, so a flat top is about as bright as the ground around it.
	float lit = floor(facing * light_steps + 0.5) / light_steps;
	vec3 light = sky_fill * 0.97 + sun_color * lit * 1.08;
	// A far rock is lit like the ground under it, and its color settles toward the ground's.
	light = mix(light, coast_light(vec3(0.0, 1.0, 0.0), shade.r, 0.62), settle * 0.85);
	color = mix(color, settle_color, settle * 0.55);
	ALBEDO = color * light;
}
