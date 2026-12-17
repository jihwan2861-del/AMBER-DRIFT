shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://flight_sun.gdshaderinc"

uniform vec3 paint_tint = vec3(1.0);
uniform sampler2D hull_map : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 core_color : source_color = vec4(0.0);
varying vec3 local_pos;

varying vec3 paint;
varying vec3 face;
varying float sunlight;
varying vec3 spill;

void vertex() {
	local_pos = VERTEX;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	paint = COLOR.rgb / max(COLOR.a, 0.60);
	sunlight = cloud_sun(MODEL_MATRIX[3].xyz);
	spill = ring_spill((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float facing = max(dot(face, sun_direction), 0.0);
	float sky = 0.84 + 0.26 * face.y;
	vec3 light = sky_fill * sky + sun_color * sunlight * facing * 1.05;
	// Broad satin reflection across a banked wing, strongest at grazing angles.
	float gloss = max(dot(reflect(-sun_direction, face), eye), 0.0);
	float grazing = 1.0 - abs(dot(face, eye));
	vec3 reflection = sun_color * sunlight * (0.22 * pow(gloss, 14.0) + 0.15 * facing * grazing * grazing);
	vec3 surface = paint * texture(hull_map, UV).rgb;
	ALBEDO = COLOR.a < 0.5 ? COLOR.rgb : (surface * light + reflection + spill * (0.45 + surface)) * paint_tint;
	if (core_color.a > 0.0 && local_pos.x < -0.30) {
		vec2 offset = local_pos.zy * vec2(51.0,39.0) + vec2(1.65,4.35);
		float r = length(offset);
		float rim = smoothstep(0.055,0.48,surface.b-surface.r) * (1.0-smoothstep(2.7,3.6,r));
		ALBEDO += core_color.rgb * (rim + 1.45*exp(-r*r*1.7));
	}
}
