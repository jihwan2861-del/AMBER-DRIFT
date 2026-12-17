shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

uniform vec3 hot : source_color;
uniform vec3 edge : source_color;
uniform float radius;
uniform float min_angle;
uniform float max_angle;

varying vec3 ribbon;
varying flat float span;
varying flat float visibility;

void vertex() {
	// Project both ends before building the strip. Even directly head-on it
	// still covers a round point of light. A near miss cannot fill the view.
	vec3 nose = MODELVIEW_MATRIX[3].xyz;
	vec3 end = nose + MODELVIEW_MATRIX[2].xyz;
	float near_z = max(0.5, -nose.z);
	float far_z = max(0.5, -end.z);
	float width = clamp(radius * length(MODELVIEW_MATRIX[0].xyz) / near_z, min_angle, max_angle);
	vec2 origin = nose.xy / near_z;
	vec2 delta = end.xy / far_z - origin;
	float len = length(delta);
	vec2 axis = len > 0.00001 ? delta / len : vec2(1.0, 0.0);
	span = len / width;
	visibility = smoothstep(0.6, 2.6, -nose.z);
	vec2 p = vec2(mix(-3.5, span + 3.5, UV.x), (UV.y - 0.5) * 7.0);
	float depth = mix(near_z, far_z, UV.x);
	vec2 projected = origin + width * (axis * p.x + vec2(-axis.y, axis.x) * p.y);
	VERTEX = vec3(projected * depth, -depth);
	// Cancel perspective on the strip coordinates while keeping the actual
	// depth test against aircraft, scenery and clouds.
	ribbon = vec3(p, 1.0) * depth;
}

void fragment() {
	vec2 p = ribbon.xy / ribbon.z;
	float t = clamp(p.x / max(span, 0.001), 0.0, 1.0);
	float stretch = smoothstep(0.0, 2.4, span);
	float age = t * stretch;
	float off = p.x - clamp(p.x, 0.0, span);
	float d = length(vec2(off, p.y));
	float width = 1.0 - 0.81 * age;
	float r = d / width;
	float body = (1.0 - smoothstep(0.65, 1.12, r)) * (1.0 - smoothstep(0.14, 1.0, age));
	float core = 1.0 - smoothstep(0.18, 0.65, r + age * 1.12);
	float aura = exp(-0.41 * d * d) * (1.0 - age);
	vec3 tint = mix(hot, edge, smoothstep(0.44, 1.02, r) * body + 0.38 * age);
	ALBEDO = mix(tint, vec3(1.0, 0.995, 0.89), core);
	ALPHA = min(1.0, body + 0.5 * aura) * visibility;
}
