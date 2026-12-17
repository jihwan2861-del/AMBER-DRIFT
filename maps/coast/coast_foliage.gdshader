shader_type spatial;
render_mode unshaded, cull_disabled;
// Leaf cards of the fluffy trees (coast_trees.gd builds them). All four corners of a card sit on
// one point of the crown's blob; UV says which corner, and the vertex shader spreads them into
// a square facing the camera, so the crown keeps its round shape from every side. A card keeps
// the blob's normal: banded light, a rim on the sunny edge and the baked ridge shadows fall
// across the crown as across one soft shape. The crown darkens smoothly toward its foot by
// height, not card by card, so cards in one band of light merge instead of glittering as the
// view moves. Far crowns settle into one canopy color, as the trees used to, so a forest does
// not speckle; their cards stop swaying and grow a little.
#include "res://maps/coast/coast_common.gdshaderinc"

uniform sampler2D leaf_mask : filter_nearest_mipmap, repeat_disable; // r: cut-out, g: light across the leaves
uniform sampler2D shade_map : filter_linear, repeat_disable;
uniform vec3 tint_a : source_color = vec3(0.27, 0.5, 0.2);
uniform vec3 tint_b : source_color = vec3(0.44, 0.61, 0.25);
uniform vec3 settle_color : source_color = vec3(0.24, 0.46, 0.22);
uniform float card_size = 2.0; // meters across a card of size 1 on a tree of scale 1
uniform float light_steps = 3.0;
uniform float sway = 0.08; // radians a card tips back and forth in the wind
uniform float lean_spread = 1.2; // radians between the most tilted cards either way
uniform float leaf_detail = 0.08; // how much the light painted across the leaves shows
uniform vec2 crown_span = vec2(3.5, 7.2); // heights of the crown's foot and top, tree of scale 1

const vec2 ATLAS = vec2(4.0, 2.0);

varying vec3 crown_normal;
varying vec3 spot;
varying vec3 world;
varying vec3 paint;
varying flat vec2 tree; // ground height and scale
varying float settle;
varying float sunlit;
varying flat vec2 cell;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	paint = mix(tint_a, tint_b, coast_hash(origin.xz * 0.173));
	tree = vec2(origin.y, length(MODEL_MATRIX[0].xyz));
	float index = round(COLOR.a * 7.0);
	cell = vec2(mod(index, ATLAS.x), floor(index / ATLAS.x));
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	settle = smoothstep(80.0, 360.0, distance(spot, CAMERA_POSITION_WORLD));
	sunlit = texture(shade_map, coast_uv(origin.xz)).r * cloud_sun(origin);
	crown_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Each card leans its own way; slow gusts rolling across the forest tip it back and forth.
	float gust = sin(TIME * 1.3 + spot.x * 0.05 + spot.z * 0.04)
		+ 0.5 * sin(TIME * 2.3 + spot.x * 0.13 - spot.z * 0.09 + COLOR.r * 6.0);
	float lean = (COLOR.r - 0.5) * lean_spread + gust * sway * (1.0 - settle);
	vec2 corner = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	corner = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))) * corner;
	float reach = card_size * 0.5 * UV2.x * tree.y * mix(1.0, 1.3, settle);
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xy += corner * reach;
	world = (INV_VIEW_MATRIX * view).xyz;
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	vec4 leaf = texture(leaf_mask, (cell + UV) / ATLAS);
	ALPHA = leaf.r;
	// Mipmapped cut-outs thin out with distance: the threshold drops to keep far crowns whole.
	ALPHA_SCISSOR_THRESHOLD = mix(0.5, 0.3, settle);
	vec3 n = normalize(crown_normal);
	float facing = clamp(dot(n, normalize(sun_direction)), 0.0, 1.0) * sunlit;
	float banded = ceil(facing * light_steps - 0.15) / light_steps;
	vec3 light = sky_fill * 0.97 + sun_color * max(banded, 0.0) * 1.08;
	// Rim: the crown's edge as the camera sees it, only where the sun reaches. It fades in over
	// a few degrees of view, so cards do not blink on and off as the jet flies past.
	float rim = 1.0 - clamp(dot(n, normalize(CAMERA_POSITION_WORLD - spot)), 0.0, 1.0);
	rim = smoothstep(0.5, 0.8, rim * rim * 1.6) * step(0.34, banded);
	light = mix(light, coast_light(vec3(0.0, 1.0, 0.0), sunlit, 0.62), settle * 0.85);
	// Cards are nearly flat color, as in a painted tree: the crown's light bands do the shaping,
	// with a soft shade toward the foot of the crown.
	float lift = smoothstep(crown_span.x, crown_span.y, (world.y - tree.x) / tree.y);
	float detail = mix(mix(0.8, 1.0, lift) * mix(1.0 - leaf_detail, 1.0 + leaf_detail * 0.5, leaf.g), 1.0, settle);
	vec3 color = mix(paint * detail, settle_color, settle * 0.55);
	ALBEDO = color * light + paint * sun_color * rim * 0.22 * (1.0 - settle);
}
