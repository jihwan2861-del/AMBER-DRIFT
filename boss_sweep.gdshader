shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, fog_disabled;

uniform float reach;
uniform float arc;
uniform float angle;
uniform float direction;
uniform float charge;
uniform float sweep = -1.0;
varying flat int layer;
varying vec2 radial;

vec3 axis(float a) {
	return vec3(-sin(a),0.0,-cos(a));
}

void vertex() {
	layer = int(UV2.x + 0.5);
	vec3 origin = MODELVIEW_MATRIX[3].xyz;
	mat3 frame = mat3(MODELVIEW_MATRIX);
	vec2 p = UV * 2.0 - 1.0;
	radial = vec2(p.y,1.0);
	if (layer == 0) {
		// A curved line of chevrons above the sweep plane, still visible
		// when the player sees the plane exactly edge-on.
		float radius = clamp(length(origin) * 0.38, 9.0, reach * 0.6);
		vec3 point = axis(p.x * arc) * radius;
		point.y = p.y * radius * 0.06;
		VERTEX = origin + frame * point;
	} else if (layer == 1) {
		vec3 forward = frame * axis(angle);
		vec3 center = origin + forward * reach * UV.x;
		vec3 normal = cross(origin,forward);
		vec3 side = dot(normal,normal) < 0.0001 ? vec3(0,1,0) : normalize(normal);
		// A close pass must not turn the screen into a solid pink wall.
		float width = min(7.0, max(0.0,-center.z) * 0.11);
		width *= mix(0.5,1.0,smoothstep(0.0,15.0,reach * UV.x));
		// Interpolate physical offsets, then normalize. Interpolating UVs
		// directly on tapered quads bends the centre at every triangle.
		radial *= width;
		VERTEX = center + side * radial.x;
	} else {
		float radius = min(10.0,max(0.0,-origin.z) * 0.13);
		VERTEX = origin + vec3(p * radius,0.0);
	}
}

const vec3 plasma = vec3(1.0,0.03,0.28);
const vec3 hot = vec3(1.0,0.97,0.94);

vec4 guide(vec2 p) {
	float u = p.x * direction;
	float cross_section = abs(p.y);
	float dash = abs(fract(u*7.5 - charge*2.0 + cross_section*0.36) - 0.5);
	float arrow = (1.0-smoothstep(0.065,0.15,dash)) * (1.0-smoothstep(0.63,0.8,cross_section));
	float line = 1.0 - smoothstep(0.04,0.17,cross_section);
	float alpha = (0.33*line + 0.63*arrow) * smoothstep(0.0,0.22,charge);
	alpha *= smoothstep(0.05,0.23,abs(u)) * (1.0-smoothstep(0.76,1.0,abs(u)));
	alpha *= 1.0 - smoothstep(0.0,0.10,sweep);
	return vec4(mix(plasma,vec3(1.0,0.36,0.65),arrow),alpha);
}

vec4 stream(float along) {
	float across = radial.x / max(0.0001,radial.y);
	float r = abs(across);
	if (sweep < 0.0) {
		float pulse = 0.72 + 0.28 * sin(along * 0.36 - charge*17.0);
		float thin = 1.0 - smoothstep(0.016,0.066,r);
		return vec4(mix(plasma,hot,thin*0.6), (thin + 0.3*exp(-14.0*r))*pulse*charge);
	}
	float phase = along*0.34 - sweep*41.0;
	float wave = sin(phase + across*2.4) + 0.5*sin(phase*1.72 - across*4.0);
	float center = 1.0 - smoothstep(0.07,0.20,r+wave*0.019);
	float body = 1.0 - smoothstep(0.21,0.45,r-wave*0.028);
	float filament = 1.0 - smoothstep(0.004,0.038,abs(r-0.45-wave*0.042));
	float glow = exp(-r*r*5.0);
	vec3 color = mix(vec3(0.87,0.015,0.30),vec3(1.0,0.11,0.50),body);
	color = mix(color,hot,center);
	float alpha = body*0.76 + 0.50*glow + 0.62*filament;
	return vec4(color,min(alpha,1.0)*(1.0-smoothstep(0.955,1.0,sweep)));
}

vec4 source(vec2 p) {
	float d = length(p);
	float energy = sweep < 0.0 ? 0.15+0.85*charge : 1.0-smoothstep(0.91,1.0,sweep);
	float ring = 1.0-smoothstep(0.007,0.047,abs(d-mix(0.85,0.21,charge)));
	float star = exp(-abs(p.x)*3.5-abs(p.y)*25.0) + exp(-abs(p.y)*6.0-abs(p.x)*31.0);
	float center = 1.0-smoothstep(0.07,0.30,d);
	float alpha = center + 0.55*exp(-d*d*5.0) + star;
	if (sweep < 0.0) alpha += 0.74*ring;
	return vec4(mix(plasma,hot,center),energy*min(alpha,1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec4 light;
	if (layer == 0) light = guide(p);
	else if (layer == 1) light = stream(UV.x*reach);
	else light = source(p);
	ALBEDO = light.rgb;
	ALPHA = light.a * smoothstep(3.0,21.0,-VERTEX.z);
}
