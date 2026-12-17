shader_type spatial;
render_mode unshaded, cull_disabled;

// The sea of cloud under the boss fight. Billows come from world position, so the sheet can ride
// along with the jet while the clouds stream past underneath. Light comes in a few soft bands like
// the rest of the clouds; detail fades with distance so nothing crawls.
varying vec3 world;
uniform vec3 sun_direction;
uniform bool puff = false;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float billows(vec2 p, float detail) {
	float h = noise(p) * 0.55 + noise(p * 2.1 + 3.7) * 0.28;
	h += noise(p * 4.3 + 9.1) * 0.17 * detail;
	return h;
}

void fragment() {
	float far = distance(world, CAMERA_POSITION_WORLD);
	float tone;
	if (puff) {
		vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		tone = smoothstep(-0.5, 0.95, dot(normal, sun_direction));
	} else {
		float detail = 1.0 - smoothstep(250.0, 900.0, far);
		vec2 p = world.xz / 85.0;
		float h = billows(p, detail);
		float lit = (h - billows(p + normalize(sun_direction.xz) * 0.08, detail)) * 7.0;
		tone = clamp(h * 0.75 + lit * 0.5 + 0.1, 0.0, 1.0);
	}
	tone = mix(tone, 0.62, smoothstep(600.0, 3000.0, far));
	float f = tone * 3.0;
	float w = fwidth(f) + 0.04;
	float banded = (floor(f) + smoothstep(1.0 - w, 1.0, fract(f))) / 3.0;
	vec3 shadow = vec3(0.48, 0.59, 0.77);
	vec3 bright = vec3(1.0, 0.955, 0.86);
	ALBEDO = mix(shadow, bright, mix(banded, tone, 0.72));
}
