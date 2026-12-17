shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

varying flat vec3 tint;
varying flat float mine;
varying flat float stretch;
varying flat float visibility;
varying vec2 coord;

void vertex() {
	tint = COLOR.rgb;
	mine = INSTANCE_CUSTOM.w;
	vec3 eye = MODELVIEW_MATRIX[3].xyz;
	float depth = max(0.01, -eye.z);
	visibility = smoothstep(1.2, 6.0, depth);
	// The arc mines settle in place. Moving rounds keep a tail in the
	// direction they came from, even when the camera is banked.
	vec3 velocity = mat3(VIEW_MATRIX) * INSTANCE_CUSTOM.xyz;
	vec2 motion = velocity.xy + eye.xy * velocity.z / depth;
	float speed = length(motion);
	vec2 dir = speed > 0.01 ? -motion / speed : vec2(1.0,0.0);
	stretch = min(3.3, speed * 0.07);
	float size = clamp(length(MODEL_MATRIX[0].xyz)*1.35, 0.007*depth, 0.049*depth);
	coord = vec2(mix(-2.25, 2.25+stretch, UV.x), (UV.y-0.5)*4.5);
	VERTEX = eye + vec3((dir*coord.x + vec2(-dir.y,dir.x)*coord.y)*size,0.0);
}

void fragment() {
	float t = clamp(coord.x / max(stretch,0.001),0.0,1.0);
	float age = t * smoothstep(0.0,0.65,stretch);
	vec2 p = vec2(coord.x - clamp(coord.x,0.0,stretch),coord.y);
	float r = length(p) / (1.0 - 0.8*age);
	float d = length(coord);
	float spark = exp(-abs(coord.y)*9.0-abs(coord.x)*1.55);
	float halo = exp(-1.28*r*r);
	float shell = 1.0 - smoothstep(0.57,0.85,r);
	float hot = 1.0 - smoothstep(0.16,0.54,r + 0.42*age);
	vec3 ink = vec3(0.17,0.032,0.068);
	vec3 light = mix(tint, vec3(1.0,0.995,0.84),hot);
	vec3 edge = mix(tint*vec3(0.96,0.39,0.57), ink, smoothstep(0.65,0.86,r));
	vec3 color = mix(edge,light,1.0-smoothstep(0.35,0.67,r));
	float opacity = max(shell,halo * 0.94) * (1.0-age);
	// A split, faceted casing makes the stationary mines distinct from
	// the needle-like rounds, even against white cloud.
	if (mine > 0.5) {
		vec2 a = abs(coord);
		float rim = max(a.x*0.88 + a.y*0.49,a.y);
		float cut = smoothstep(0.05,0.17,min(a.y,abs(a.x-0.57*a.y)));
		float plate = smoothstep(0.65,0.79,rim) * (1.0-smoothstep(0.95,1.07,rim))*cut;
		vec3 plate_color = mix(ink, tint*vec3(1.0,0.5,0.6), 0.78*(1.0-smoothstep(0.76,0.88,rim)));
		color = mix(color,plate_color,plate);
		opacity = max(opacity,plate);
	}
	float glow = (0.34 * exp(-0.86*d*d) + 0.48*spark);
	ALBEDO = mix(tint,color,clamp(opacity*1.4,0.0,1.0));
	ALPHA = clamp(opacity+glow,0.0,1.0)*visibility;
}
