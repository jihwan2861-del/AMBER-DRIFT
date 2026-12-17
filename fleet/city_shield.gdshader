shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;

// Thin shell. Keep the centre clear so the hull and its motion stay legible.
void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float sweep = fract(UV.y * 3.0 + TIME * 0.45);
	float band = smoothstep(0.84, 1.0, sweep);
	ALBEDO = mix(vec3(0.13,0.44,0.92),vec3(0.56,0.92,1.0),edge + 0.18*band);
	ALPHA = 0.12 + 0.65*edge + 0.13*band;
}
