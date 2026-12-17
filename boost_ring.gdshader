shader_type spatial;
// Boost ring: a neon band with a pale inner edge and bright arcs racing around it.
// lit fades the ring to a dim resting color after use; flash whitens it right after a pass.
render_mode unshaded, cull_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.33, 0.84);
uniform vec3 core : source_color = vec3(1.0, 0.86, 0.97);
uniform vec3 rest : source_color = vec3(0.34, 0.24, 0.4);
uniform float lit = 1.0;
uniform float flash = 0.0;
uniform float phase = 0.0; // offsets the arcs and the breathing so a chain ripples

varying vec3 spot; // position on the unit ring, before the pulse

void vertex() {
	spot = VERTEX;
	VERTEX *= 1.0 + 0.035 * sin(TIME * 3.2 + phase * 6.2832) * lit;
}

void fragment() {
	float sweep = fract(atan(spot.z, spot.x) / 6.2832 * 3.0 - TIME * 0.8 + phase);
	float spark = smoothstep(0.0, 0.04, sweep) * (1.0 - smoothstep(0.04, 0.24, sweep));
	float inner = 1.0 - smoothstep(0.91, 0.95, length(spot.xz));
	vec3 ready = mix(tint, core, max(inner * 0.7, spark));
	ALBEDO = mix(mix(rest, ready, lit), vec3(1.0), flash);
}
