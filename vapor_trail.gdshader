shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

void fragment() {
	float age = UV.y;
	// Use the birth time of each sample so wisps stay at their bends.
	float phase = UV2.x * 23.0 + age * 1.4;
	float wave = 0.16 * sin(phase) + 0.09 * sin(phase * 2.37);
	float across = abs(UV.x + age * wave);
	float center = exp(-across * across * 8.0);
	float edge = 1.0 - smoothstep(0.05, 0.92, across);
	float density = (0.28 + 0.46 * center) * edge;
	float fade = (1.0 - smoothstep(0.01, 1.0, age)) * smoothstep(1.2, 8.0, -VERTEX.z);
	ALBEDO = mix(COLOR.rgb, vec3(0.72,0.77,0.85), smoothstep(0.0,0.19,age) * 0.70);
	ALPHA = density * fade * COLOR.a * (0.92 + wave * 0.46);
}
