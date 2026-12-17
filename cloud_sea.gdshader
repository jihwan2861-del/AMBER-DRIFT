shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// The layer of cloud between the map and the boss: one screen-filling quad that marches each view
// ray through the layer, stopping at whatever solid stands in the way. Flown through, it thins and
// thickens around the jet; seen from above, the coast shows between the banks.
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D banks : repeat_enable, filter_linear;
uniform sampler3D billows : repeat_enable, filter_linear;
uniform float base = 360.0;
uniform float top = 500.0;
uniform float cover : hint_range(0.0, 1.0) = 0.53;
uniform vec3 sun_direction = vec3(-0.52, 0.55, 0.65);
uniform float twilight : hint_range(0.0, 1.0) = 0.0;
uniform bool storm = false;
uniform vec2 eye_center;
uniform float flash = 0.0;
const int STEPS = 84;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float density(vec3 p, float detail) {
	float h = (p.y - base) / (top - base);
	if (h <= 0.0 || h >= 1.0) return 0.0;
	if (storm) p.xz += TIME * vec2(23.0, -11.0);
	float bank = textureLod(banks, p.xz / 5200.0, 0.0).r;
	float lobe = 1.0 - textureLod(billows, p / vec3(900.0, 640.0, 900.0), 0.0).r;
	float mass = (bank - (1.0 - cover)) * 2.6 + (lobe - 0.5) * 0.95;
	// Flat-bottomed, and heaped higher where the bank is thickest.
	float crown = 0.25 + 0.75 * clamp(mass + 0.15, 0.0, 1.0);
	float shape = mass * smoothstep(0.0, 0.14, h) - max(0.0, h - crown * 0.45) * 1.5;
	if (shape <= -0.2) return 0.0;
	if (detail > 0.0) {
		float fringe = textureLod(billows, p / 210.0, 0.0).r;
		shape -= (fringe - 0.3) * 0.42 * detail;
	}
	return smoothstep(0.0, 0.26, shape) * (1.0 - smoothstep(0.75, 1.0, h));
}

void fragment() {
	vec4 point = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, textureLod(depth_map, SCREEN_UV, 0.0).r) * 2.0 - 1.0, 1.0);
	vec3 view = point.xyz / point.w;
	float solid = length(view);
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(view, 0.0)).xyz);
	vec3 eye = CAMERA_POSITION_WORLD;
	float slope = abs(ray.y) < 0.0001 ? 0.0001 : ray.y;
	float a = (base - eye.y) / slope;
	float b = (top - eye.y) / slope;
	float from = max(min(a, b), 0.0);
	float to = min(max(a, b), min(solid, 8200.0));
	// Four neighbouring pixels start a quarter step apart and are averaged at the end, so
	// they show neither steps nor grain. A ray that misses the layer still takes part.
	vec2 cell = mod(floor(FRAGCOORD.xy), 2.0);
	float offset = (cell.x * 2.0 + abs(cell.y - cell.x) + 0.5) * 0.25;
	float t = from;
	float clear = 1.0;
	bool fine = false; // long strides through clear air, short ones through cloud
	int thin = 0;
	vec3 light = vec3(0.0);
	vec3 shade = mix(vec3(0.50, 0.60, 0.77), vec3(0.36, 0.33, 0.50), twilight);
	vec3 lit = mix(vec3(1.04, 0.985, 0.91), vec3(1.0, 0.68, 0.50), twilight);
	if (storm) {
		shade = vec3(0.12, 0.19, 0.31);
		lit = vec3(0.50, 0.63, 0.78) + flash * vec3(0.42, 0.51, 0.64);
	}
	for (int i = 0; i < STEPS; i++) {
		float stride = fine ? max(5.0, t * 0.0085) : max(18.0, t * 0.034);
		float at = t + stride * offset;
		if (at >= to) break;
		vec3 p = eye + ray * at;
		float detail = 1.0 - smoothstep(900.0, 3200.0, at);
		float mass = density(p, detail);
		if (storm) {
			mass *= smoothstep(65.0, 410.0, at);
			mass *= smoothstep(390.0, 800.0, distance(p.xz, eye_center));
		}
		if (mass > 0.003 && !fine) {
			// Met a cloud: back up and take its face in short strides.
			fine = true;
			thin = 0;
			t = max(from, t - stride);
			continue;
		}
		if (mass > 0.003) {
			thin = 0;
			float h = (p.y - base) / (top - base);
			float ahead = density(p + sun_direction * 34.0, 0.0);
			float glow = clamp(0.30 + 0.62 * exp(-1.5 * ahead) * (0.45 + 0.55 * smoothstep(0.1, 0.65, h)) + 0.22 * (1.0 - mass), 0.0, 1.0);
			float opacity = 1.0 - exp(-mass * stride * 0.021);
			// Distance haze, as the land below gets.
			vec3 tone = mix(mix(shade, lit, glow), mix(vec3(0.80, 0.87, 0.94), vec3(0.88, 0.62, 0.50), twilight), smoothstep(700.0, 7000.0, at) * 0.8);
			light += clear * opacity * tone;
			clear *= 1.0 - opacity;
			if (clear < 0.02) break;
		} else if (fine && ++thin > 8) fine = false;
		t += stride;
	}
	vec4 cloud = vec4(light, 1.0 - clear);
	vec2 pair = 0.5 - cell;
	cloud += dFdx(cloud) * pair.x * dFdx(FRAGCOORD.x);
	cloud += dFdy(cloud) * pair.y * dFdy(FRAGCOORD.y);
	light = max(cloud.rgb, vec3(0.0));
	float body = clamp(cloud.a, 0.0, 1.0);
	if (body < 0.004) discard;
	ALBEDO = light / body;
	ALPHA = body * (1.0 - smoothstep(5200.0, 8000.0, from));
}
