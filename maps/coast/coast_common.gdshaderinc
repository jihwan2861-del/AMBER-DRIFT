// Shared by the coast terrain, ocean and props: map lookups, sunlight, and sea color.
#include "res://flight_sun.gdshaderinc"

uniform bool occupation_dawn = false;

const float MAP_HALF = 4096.0;
const float MAP_CELL = 8.0;
const float MAP_SAMPLES = 1025.0;

float coast_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Texture coordinate of a world point on the baked maps (one texel per height sample).
vec2 coast_uv(vec2 xz) {
	return ((xz + MAP_HALF) / MAP_CELL + 0.5) / MAP_SAMPLES;
}

// Facet light: the sun on the face, cut by the baked ridge shadows, over a cool sky fill.
vec3 coast_light(vec3 normal, float sunlit, float relief) {
	float facing = clamp(dot(normal, normalize(sun_direction)), 0.0, 1.0);
	return sky_fill * mix(0.70, 1.08, relief) + sun_color * facing * sunlit * 0.99;
}

// Integrate only the part of the sightline inside the shallow river layer.
float river_mist(vec3 world, vec3 eye, float distance_m) {
	if (min(world.y,(world+eye).y)>38.0) return 0.0;
	vec3 ray = -eye/max(distance_m,0.001);
	float slope = abs(ray.y)<0.0001 ? 0.0001 : ray.y;
	vec2 bounds = (vec2(-1.0,38.0)-(world+eye).y)/slope;
	float start = max(0.0,min(bounds.x,bounds.y));
	float end = min(min(distance_m,560.0),max(bounds.x,bounds.y));
	if (end <= start) return 0.0;
	float stride = (end-start)/10.0;
	float column = 0.0;
	for (int i=0;i<10;i++) {
		float t = start+(float(i)+0.5)*stride;
		vec3 p = (world+eye)+ray*t;
		vec2 bank = abs(p.xz-vec2(-1960.0,-1230.0));
		float canyon = 1.0-smoothstep(0.0,205.0,max(bank.x-256.0,bank.y-1020.0));
		if (canyon <= 0.0) continue;
		vec3 q = (p+vec3(-0.55,0.0,1.4)*squall_time)/vec3(285.0,112.0,380.0);
		float noise = textureLod(billows,q,0.0).r*0.75+textureLod(billows,q*2.63,0.0).r*0.25;
		float density = smoothstep(0.27,0.69,noise)*(1.0-smoothstep(1.0,12.0+26.0*noise,p.y));
		column += canyon*density*(1.0-smoothstep(280.0,560.0,t));
	}
	return 0.38*(1.0-exp(-column*stride*0.016));
}

// Low valleys fill with haze before the peaks. Looking toward the sun picks up
// warm scattered light, while the opposite ridgeline recedes into cool blue.
vec3 coast_air(vec3 color, vec3 world, vec3 eye) {
	if (occupation_dawn) {
		float d = length(eye);
		float f = smoothstep(-0.7,0.55,dot(-normalize(eye).xz,vec2(0.81,-0.584)));
		float dawn = pow(max(0.0,dot(-normalize(eye),normalize(sun_direction))),4.0);
		vec3 veil = mix(vec3(0.34,0.39,0.51),vec3(0.52,0.405,0.47),f);
		veil = mix(veil,vec3(0.88,0.48,0.32),dawn);
		float low = 1.0 - smoothstep(0.0,108.0,world.y);
		float air = 1.0-exp(-max(0.0,d-100.0)*(0.00057+0.00012*low));
		air *= 1.0-0.14*smoothstep(750.0,2100.0,d)*(1.0-smoothstep(3600.0,5800.0,d));
		air += low*0.18*smoothstep(100.0,470.0,d)*(1.0-air);
		color = mix(color,mix(vec3(0.36,0.42,0.55),vec3(0.59,0.43,0.49),f),river_mist(world,eye,d));
		veil = mix(veil, mix(vec3(0.28,0.31,0.43),vec3(0.75,0.39,0.39),f),smoothstep(3400.0,8200.0,d));
		veil = mix(veil,vec3(0.28,0.29,0.38),smoothstep(5600.0,8800.0,d));
		return mix(color,veil,air);
	}
	float distance_fog = smoothstep(140.0, 5800.0, length(eye)) * (1.0 - 0.21*smoothstep(500.0,2000.0,eye.y));
	float valley = (1.0 - smoothstep(20.0, 280.0, world.y)) * 0.18;
	float depth = mix(distance_fog, 1.0, (0.13 + valley) * smoothstep(240.0, 2100.0, length(eye)));
	float forward = pow(max(dot(-normalize(eye), sun_direction), 0.0), 6.0);
	vec3 mist = sky_fill * 1.19 + sun_color * (0.23 + 0.32 * forward);
	mist = mix(mist, horizon_color(), smoothstep(3400.0, 8100.0, length(eye)));
	return mix(color, mist, depth);
}

// Depth and shore wash share a continuous, world-space wave field across terrain tiles.
vec3 coast_sea(vec2 xz, float depth, float sunlit, float time, float far, vec3 eye) {
	if (occupation_dawn) {
		vec2 drift = vec2(time*0.013,-time*0.029);
		vec2 shore = vec2(dot(xz,vec2(0.87,0.49)),dot(xz,vec2(-0.49,0.87)));
		float swell = textureLod(weather,shore / vec2(330.0,89.0) + drift*0.36,0.0).r-0.5;
		float ripple = textureLod(weather,shore / vec2(58.0,29.0) - drift,0.0).r-0.5;
		float fine = textureLod(weather,vec2(dot(xz,vec2(0.96,-0.28)),dot(xz,vec2(0.28,0.96))) / vec2(19.0,13.0) + drift*1.65,0.0).r-0.5;
		float facets = mix(ripple*0.63+fine*0.4,0.0,smoothstep(210.0,940.0,far)) + swell*0.62;
		vec3 v = normalize(-eye);
		vec3 water = mix(vec3(0.048,0.109,0.185),vec3(0.16,0.216,0.29),exp(-depth*0.24));
		water += vec3(0.21,0.24,0.25)*(1.0-smoothstep(0.0,1.8,depth+1.6*facets));
		vec2 gleam = normalize(sun_direction.xz);
		float sun = max(0.0,dot(normalize(v.xz+vec2(1e-6)),gleam));
		float graze = pow(1.0-clamp(-v.y,0.0,1.0),3.0);
		float glint = smoothstep(0.04,0.18,facets+0.072*graze);
		vec3 rays = vec3(1.0,0.36,0.085)*pow(sun,144.0)*(0.08+1.25*glint);
		water += vec3(0.12,0.14,0.19)*(facets+0.08);
		water += vec3(0.15,0.075,0.084)*graze + rays*(1.0-0.39*abs(v.y));
		return mix(water,sea_reflection(water,xz,eye,sunlit,time),0.42);
	}
	float swell = textureLod(weather, xz / 370.0 + vec2(0.0, time * 0.006), 0.0).r;
	float water_depth = max(0.0, depth * (0.84 + 0.32 * swell));
	vec3 color = mix(vec3(0.065, 0.235, 0.33), vec3(0.10, 0.41, 0.46), exp(-water_depth * 0.095));
	color = mix(color, vec3(0.43, 0.69, 0.65), exp(-water_depth * 0.41));
	float wash = 0.5 + 0.5 * sin(depth * 5.0 - time * 1.5 + swell * 9.0);
	float lace = textureLod(weather,xz/vec2(63.,38.)+vec2(0.014,-0.021)*time,0.).r;
	float foam = (1.0-smoothstep(0.0,2.6,depth+lace-0.5))*smoothstep(0.16,0.78,lace+wash*0.58);
	color = mix(color, vec3(0.80, 0.90, 0.91), foam * (1.0 - smoothstep(250.0, 1350.0, far)));
	color *= mix(sky_fill, vec3(1.0), 0.30 + 0.60 * sunlit * sun_color.g);
	return sea_reflection(color, xz, eye, sunlit, time);
}
