shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never;
varying float intensity;

// A light can either be a local bloom or a beam with two world-space endpoints.
// Keep the depth test so the gorge and the hull still mask distant lights.
void vertex() {
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX,1.0)).xyz;
	float r = abs(UV2.x);
	if (UV2.y < 0.0) {
		vec3 d = (MODELVIEW_MATRIX * vec4(NORMAL,0.0)).xyz;
		vec3 across = normalize(cross(d,p)+vec3(0.0001));
		p += across * (2.0*UV.x-1.0) * r;
		p.z += min(r*0.085,2.1);
	} else {
		p.xy += (UV*2.0-1.0)*r;
		p.z += min(r*0.06,1.2);
	}
	float dist = length(p);
	intensity = abs(UV2.y)*smoothstep(1.0,8.0,dist)*(1.0-smoothstep(1650.0,4200.0,dist));
	POSITION = PROJECTION_MATRIX * vec4(p,1.0);
}

void fragment() {
	vec2 q = UV*2.0-1.0;
	float x = dot(q,q);
	float glow = exp(-5.0*x)*0.35 + exp(-31.0*x)*0.72;
	if (UV2.x < 0.0) {
		glow = (0.45*exp(-7.4*q.x*q.x)+0.83*exp(-75.0*q.x*q.x))*(1.0-smoothstep(0.78,1.0,abs(q.y)));
	} else if (UV2.y < 0.0) {
		float w = q.x/(0.12+1.3*UV.y);
		glow = (exp(-3.6*w*w)*0.8+0.25*exp(-15.0*w*w))*pow(1.0-UV.y,1.55);
	}
	ALBEDO = COLOR.rgb;
	ALPHA = glow*intensity;
}
