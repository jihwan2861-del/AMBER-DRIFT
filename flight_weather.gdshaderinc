uniform sampler2D weather : repeat_enable, filter_linear;
uniform sampler3D billows : repeat_enable, filter_linear;
uniform float cloud_base = 2450.0;
uniform float thickness = 3400.0;
uniform float twilight : hint_range(0.0, 1.0) = 0.0;

vec3 horizon_color() {
	return mix(vec3(0.82, 0.89, 0.97), vec3(0.95, 0.64, 0.46), twilight);
}

float density(vec3 p, float h) {
	vec2 uv = p.xz / vec2(54000.0, 42000.0);
	float bank = textureLod(weather, uv + vec2(0.13, 0.34), 0.0).r;
	vec3 q = p / 6800.0;
	float dome = 1.0 - textureLod(billows, q, 0.0).r;
	float fringe = textureLod(billows, q * 3.4, 0.0).r;
	// A shared low base joins the lobes; each tower reaches its own height.
	float crest = 0.20 + smoothstep(0.44, 0.78, bank) * (0.30 + 0.58 * dome);
	float base = 0.05 + 0.22 * (1.0 - dome) + 0.10 * fringe;
	float outline = crest - h - 0.19 * fringe;
	float coverage = bank - 0.54 + (dome - 0.5) * 0.42 - 0.05 * fringe;
	return smoothstep(0.0, 0.11, h - base) * smoothstep(0.0, 0.19, outline)
		* smoothstep(0.0, 0.16, coverage) * (1.0 - smoothstep(0.86, 1.0, h));
}
