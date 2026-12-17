shader_type spatial;
render_mode unshaded, cull_back, blend_add;

uniform float beam_age;
uniform float beam_length = 175.0;
uniform float fire_time = 2.4;

varying float along;
varying vec2 radial;

void vertex() {
	along = -VERTEX.z;
	radial = VERTEX.xy;
	float distance = along * beam_length;
	float throat = mix(0.06, 1.0, smoothstep(0.0, 18.0, distance));
	float taper = mix(1.0, 0.44, along) * (1.0 - smoothstep(0.85, 1.0, along));
	float surge = 1.0 + 0.12 * sin(distance * 0.54 - beam_age * 32.0);
	float opening = mix(0.2, 1.0, smoothstep(0.0, 0.075, beam_age));
	float closing = mix(0.09, 1.0, smoothstep(0.0, 0.13, fire_time - beam_age));
	VERTEX.xy *= 2.2 * throat * taper * surge * opening * closing;
}

void fragment() {
	float distance = floor(along * beam_length * 1.7) / 1.7;
	float angle = atan(radial.y, radial.x);
	float flow = distance * 0.73 - beam_age * 43.0;
	float filament = sin(flow + angle * 2.0 + 0.6 * sin(flow * 0.51));
	float streak = sin(distance * 0.19 - beam_age * 22.0 + angle * 3.0);
	float edge = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	// Broad palette bands keep the energy legible in the low-res viewport.
	vec3 deep = vec3(0.10, 0.38, 0.98);
	vec3 aqua = vec3(0.06, 0.95, 0.88);
	vec3 white = vec3(0.94, 1.0, 0.98);
	float glow = 1.0 - edge + 0.16 * filament + 0.08 * streak;
	ALBEDO = mix(deep, aqua, step(0.27, glow));
	ALBEDO = mix(ALBEDO, white, step(0.57, glow));
	ALPHA = 0.12 + 0.35 * step(0.25, glow) + 0.51 * step(0.54, glow);
}
