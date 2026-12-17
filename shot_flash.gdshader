shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, skip_vertex_transform, blend_add;

uniform vec3 tint : source_color;
varying flat float strength;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	strength = length(MODELVIEW_MATRIX[0].xyz);
	float size = min(1.0, max(-center.z, 0.0) * 0.14 / max(abs(VERTEX.x) * 2.0, 0.001));
	VERTEX = center + vec3(VERTEX.xy * size * (0.62 + 0.38 * strength), 0.0);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float r2 = dot(p,p);
	float flare = exp(-p.x * 3.4 - p.y * 23.0) + 0.65 * exp(-p.y * 5.6 - p.x * 28.0);
	float center = exp(-r2 * 20.0);
	ALBEDO = mix(tint, vec3(1.0, 0.93, 0.69), center);
	ALPHA = min(1.0, center + 0.43 * exp(-r2 * 5.0) + flare) * strength;
}
