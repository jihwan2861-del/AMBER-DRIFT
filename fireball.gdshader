shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

uniform float age : hint_range(0.0, 1.0);
varying flat vec2 seed;
varying flat float visible_amount;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float width = length(MODELVIEW_MATRIX[0].xyz);
	seed = fract(MODEL_MATRIX[3].xz * vec2(0.347, 0.111)) * 53.0;
	// Contain the burst on a close fly-through and lift the cooling smoke.
	width = min(width, max(0.0, -center.z) * 0.65);
	visible_amount = smoothstep(0.2, 3.0, -center.z);
	VERTEX = center + vec3(VERTEX.xy + vec2(0.0, 0.14 * age * age), 0.0) * width;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0 - 2.0*f);
	return mix(mix(hash(i), hash(i+vec2(1,0)), f.x),
			mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)), f.x), f.y);
}

void fragment() {
	// The outer envelope expands first. Faster eddies rise inside it and
	// break up the embers as they cool into the darker smoke.
	vec2 p = UV * 2.0 - 1.0;
	float expansion = 0.18 + 0.59 * (1.0 - exp(-age * 8.0)) + age * 0.18;
	vec2 q = p / expansion;
	float dist = length(q);
	if (dist > 1.14) discard;
	vec2 flow = q * 2.7 + seed + vec2(0.2, 1.35) * age;
	mat2 turn = mat2(vec2(1.65,1.24),vec2(-1.24,1.65));
	float a = noise2d(flow);
	flow = turn * flow + vec2(a, age);
	float b = noise2d(flow);
	flow = turn * flow + vec2(0.0, age * 1.7);
	float c = noise2d(flow);
	float d = noise2d(turn * flow);
	float turbulence = 0.50*a + 0.28*b + 0.15*c + 0.07*d;
	float density = 0.70 - dist + (turbulence - 0.5) * 0.86;
	float erosion = smoothstep(0.51, 1.0, age);
	float mass = smoothstep(-0.09, 0.09, density - erosion * (1.1 - b));
	float heat = 1.22 - age * 1.96 - dist * 0.7 + (turbulence - 0.5) * 1.8 + (c - 0.5)*0.27;
	vec3 smoke = mix(vec3(0.14, 0.105, 0.13), vec3(0.49, 0.46, 0.47), clamp(turbulence - q.y * 0.28, 0.0, 1.0));
	vec3 fire = mix(smoke, vec3(0.78, 0.17, 0.035), smoothstep(-0.12, 0.15, heat));
	fire = mix(fire, vec3(1.0, 0.48, 0.04), smoothstep(0.15, 0.37, heat));
	fire = mix(fire, vec3(1.0, 0.86, 0.26), smoothstep(0.36, 0.64, heat));
	fire = mix(fire, vec3(1.0, 0.99, 0.83), smoothstep(0.64, 0.91, heat));
	float halo = exp(-dist*dist*3.6) * (1.0 - smoothstep(0.04, 0.44, age));
	ALBEDO = mix(vec3(1.0,0.54,0.18), fire, mass);
	ALPHA = min(1.0, mass + halo) * visible_amount * (1.0 - erosion);
}
