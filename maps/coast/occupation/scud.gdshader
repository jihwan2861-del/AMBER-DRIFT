shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
#include "res://maps/coast/occupation/squall_field.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.0,1.0);
}

void fragment() {
	vec4 clip = vec4(vec3(SCREEN_UV,textureLod(depth_map,SCREEN_UV,0.0).r)*2.0-1.0,1.0);
	vec4 view = INV_PROJECTION_MATRIX * clip;
	vec3 endpoint = view.xyz/view.w;
	vec3 ray = normalize((INV_VIEW_MATRIX*vec4(endpoint,0.0)).xyz);
	vec3 eye = CAMERA_POSITION_WORLD;
	float slope = abs(ray.y)<0.0001 ? 0.0001 : ray.y;
	float a = (320.0-eye.y)/slope;
	float b = (1575.0-eye.y)/slope;
	float start = max(min(a,b),0.0);
	float finish = min(max(a,b),min(8900.0,length(endpoint)));
	if (finish <= start) discard;
	float trans = 1.0;
	vec3 color = vec3(0.0);
	float glow = pow(max(0.0,dot(ray,sunrise)),6.0);
	float phase = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(0.06711,0.005838))));
	float count = clamp((finish-start)/52.0,6.0,64.0);
	float stride = (finish-start)/float(count);
	for (int i=0;i<int(ceil(count));i++) {
		float t = start + (float(i)+0.5+0.55*(phase-0.5))*stride;
		vec3 p = eye + t*ray;
		float d = scud_mass(p);
		if (d < 0.002) continue;
		float shade = exp(-2.5*scud_mass(p+sunrise*95.0)-1.38*scud_mass(p+sunrise*341.0));
		vec3 shadow = mix(vec3(0.15,0.177,0.275),vec3(0.454,0.207,0.262),glow);
		vec3 bright = mix(vec3(0.395,0.447,0.57),vec3(1.14,0.521,0.315),glow);
		vec3 tint = mix(shadow,bright,0.12+0.62*shade);
		tint += vec3(0.56,0.19,0.055)*pow(glow,4.0)*(0.45+shade);
		float opacity = (1.0-exp(-d*stride*0.00345))*(1.0-smoothstep(5700.0,8900.0,t));
		color += trans*opacity*tint;
		trans *= 1.0-opacity;
		if (trans<0.1) break;
	}
	if (trans>0.997) discard;
	ALBEDO = color/(1.0-trans);
	ALPHA = (1.0-trans)*(0.86-0.54*pow(glow,3.0));
}
