shader_type sky;
#include "res://maps/coast/occupation/squall_field.gdshaderinc"

// Solar disc from the world-space light direction. A long-distance ray/sphere
// intersection keeps its angular diameter constant in all camera views.
vec3 atmosphere(vec3 ray) {
	float h = max(0.0,ray.y);
	float sun = max(dot(sunrise,ray),0.0);
	float front = smoothstep(-0.52,0.96,dot(sunrise,ray));
	float band = exp(-abs(h-0.085)*8.0);
	vec3 horizon = mix(vec3(0.405,0.392,0.49),vec3(1.31,0.48,0.264),front);
	vec3 dome = mix(vec3(0.34,0.355,0.52),vec3(0.077,0.141,0.248),smoothstep(0.012,0.73,h));
	vec3 sky = mix(dome,horizon,band);
	sky += vec3(0.72,0.26,0.072)*pow(sun,20.0)*exp(-abs(h-0.08)*7.0);
	sky += vec3(0.79,0.355,0.142)*pow(sun,260.0);
	float dist = length(cross(ray,sunrise));
	float disk = (1.0-smoothstep(0.013,0.015,dist))*step(0.0,sun);
	sky += vec3(1.0,1.24,1.8)*disk + vec3(0.74,0.45,0.16)*pow(sun,1750.0);
	return mix(vec3(0.28,0.29,0.38),sky,smoothstep(-0.10,0.022,ray.y));
}

vec4 upper_deck(vec3 eye,vec3 ray,vec2 pixel) {
	if (ray.y <= 0.045) return vec4(0.0);
	float start = (1350.0-eye.y)/ray.y;
	float finish = min((3190.0-eye.y)/ray.y,29500.0);
	if (finish <= start) return vec4(0.0);
	float align = max(dot(ray,sunrise),0.0);
	float sunset = pow(align,3.0);
	float low = (1.0-smoothstep(0.07,0.39,ray.y));
	float daylight = low*(0.32+sunset*0.68);
	float steps = mix(84.0,34.0,smoothstep(0.09,0.62,ray.y));
	float gap = finish-start;
	vec3 color = vec3(0.0);
	float trans = 1.0;
	float noise = fract(52.982*fract(dot(pixel,vec2(0.06711,0.005838))));
	for (int i=0;i<int(ceil(steps));i++) {
		float u = (float(i)+0.5+(noise-0.5)*0.48)/steps;
		float stride = gap*(0.62+0.76*u)/steps;
		float dist = start+gap*u*(0.62+0.38*u);
		vec3 p = eye+ray*dist;
		float mass = ceiling_mass(p);
		if (mass < 0.003) continue;
		float near_shade = ceiling_mass(p+sunrise*110.0);
		float far_shade = ceiling_mass(p+sunrise*456.0);
		float sun = exp(-2.51*near_shade-1.55*far_shade);
		float h = (p.y-1350.0)/1840.0;
		float light = clamp(0.06+0.19*h+0.66*sun+0.14*(1.0-mass),0.0,1.0);
		vec3 dark = mix(vec3(0.124,0.162,0.254),vec3(0.49,0.176,0.291),daylight);
		vec3 rim = mix(vec3(0.44,0.505,0.655),vec3(1.94,0.691,0.33),daylight);
		vec3 lit = mix(dark,rim,light);
		float opacity = 1.0-exp(-mass*stride*0.0041);
		color += trans*opacity*lit;
		trans *= 1.0-opacity;
		if (trans<0.012) break;
	}
	float haze = smoothstep(0.044,0.155,ray.y)*(1.0-0.32*pow(align,94.0));
	color += (1.0-trans)*trans*vec3(1.28,0.61,0.12)*daylight;
	return vec4(color,1.0-trans)*haze;
}

// Distant banks beyond the low cloud pass. Fade into sea haze at the skyline.
vec3 distant_banks(vec3 sky, vec3 ray, vec3 eye) {
	if (ray.y <= 0.0 || ray.y >= 0.16) return sky;
	vec3 q = (eye + ray*14500.0)/vec3(14500.0,6400.0,14500.0);
	q.x -= seconds*0.00078;
	float body = swell(q) + 0.48*(billow(q*2.7)-0.5)
		+ 0.23*(swell(q*6.3)-0.5) + 0.10*(swell(q*15.0)-0.5);
	float height = ray.y + eye.y/14500.0;
	float density = body + 0.16 - height*2.9;
	float mask = smoothstep(0.24,0.59,density)*smoothstep(0.0,0.026,ray.y)
		*(1.0-smoothstep(0.073,0.16,height));
	float facing = max(0.0,dot(ray,sunrise));
	vec3 shade = mix(vec3(0.15,0.18,0.285),vec3(0.47,0.215,0.28),pow(facing,3.0));
	float light = 1.0-smoothstep(0.36,0.79,density);
	shade += light*mix(vec3(0.15,0.16,0.19),vec3(0.65,0.28,0.14),pow(facing,5.0));
	return mix(sky,shade,mask*0.83*(1.0-pow(facing,100.0)));
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = atmosphere(EYEDIR);
	} else {
		vec4 layer = upper_deck(POSITION,EYEDIR,FRAGCOORD.xy);
		COLOR = layer.rgb + (1.0-layer.a)*distant_banks(atmosphere(EYEDIR),EYEDIR,POSITION);
	}
}
