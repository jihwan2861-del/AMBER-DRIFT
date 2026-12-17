#include "res://flight_weather.gdshaderinc"

uniform vec3 sun_direction = vec3(-0.52, 0.55, 0.65);
uniform vec3 sun_color : source_color = vec3(1.0, 0.86, 0.64);
uniform vec3 sky_fill : source_color = vec3(0.40, 0.49, 0.67);
uniform vec4 ring_light; // xyz center, w radiance
uniform vec4 ring_plane; // xyz normal, w radius
uniform float squall_time = -1.0; // M01 only, seconds since launch

// Distance to the nearest part of the luminous tube, including down on the ground.
vec3 ring_spill(vec3 world) {
	if (ring_light.w <= 0.0) return vec3(0.0);
	vec3 offset = world - ring_light.xyz;
	float axial = dot(offset, ring_plane.xyz);
	float radial = length(offset - ring_plane.xyz * axial) - ring_plane.w;
	float falloff = exp(-0.006 * (axial * axial + radial * radial));
	return vec3(0.54, 0.095, 0.37) * ring_light.w * falloff;
}

// Project two slices of the sky's density field along the sun. Crossing a bank
// softens the direct key but leaves the blue light from the rest of the sky.
float cloud_sun(vec3 world) {
	vec3 ray = sun_direction / max(sun_direction.y, 0.1);
	if (squall_time >= 0.0) {
		// Project the broad bodies of the M01 ceiling along the same light ray
		// used for the disc and water. Skip the fine turbulent fringes on the ground.
		vec3 p = world+ray*(1870.0-world.y);
		vec3 q = p/vec3(12500.0,8860.0,13200.0);
		q += squall_time*vec3(-0.00078,0.0,0.00031)+vec3(0.5249,0.0,0.207);
		return 1.0-0.45*smoothstep(0.36,0.73,textureLod(billows,q,0.0).r);
	}
	vec3 base = world + ray * (cloud_base - world.y);
	float lower = density(base + ray * (thickness * 0.32), 0.32);
	float upper = density(base + ray * (thickness * 0.52), 0.52);
	return 1.0 - 0.64 * smoothstep(0.0, 1.35, lower + upper * 0.65);
}

// Keep large wind streaks visible from altitude. Short waves fade before aliasing.
vec3 sea_reflection(vec3 color, vec2 xz, vec3 eye, float sunlit, float time) {
	float d = length(eye);
	vec3 v = normalize(eye);
	vec2 wind = vec2(dot(xz,vec2(0.91,0.41)), dot(xz,vec2(-0.41,0.91)));
	vec2 drift = vec2(0.003,-0.009)*time;
	float bank = textureLod(weather,wind/vec2(3850.,1680.)+drift*0.14,0.).r-0.5;
	float swell = textureLod(weather,wind/vec2(1320.,375.)+drift*0.48,0.).r-0.5;
	float cross_wave = textureLod(weather,xz/vec2(575.,920.)-drift*0.36,0.).r-0.5;
	float chop = textureLod(weather,wind/vec2(210.,64.)+drift,0.).r-0.5;
	float ripple = textureLod(weather,xz/vec2(51.,23.)-drift*2.1,0.).r-0.5;
	chop *= 1.-smoothstep(180.,980.,d);
	ripple *= 1.-smoothstep(45.,260.,d);
	float distant = 1.-smoothstep(1700.,6500.,d);
	vec2 slope = vec2(cross_wave-swell*0.4,swell+cross_wave*0.35)*0.21*distant;
	slope += vec2(chop-ripple,chop+ripple)*vec2(0.24,0.37);
	vec3 n = normalize(vec3(slope.x,1.,slope.y));
	vec3 r = reflect(-v,n);
	float grazing = 1.-clamp(dot(v,n),0.,1.);
	vec3 sky = mix(horizon_color(),sky_fill,smoothstep(0.,0.76,r.y));
	color *= vec3(0.74,0.90,0.99)*(0.87+0.13*sunlit+bank*0.32+swell*0.13*distant);
	color = mix(color,sky,0.065+0.83*pow(grazing,4.));
	float crest = smoothstep(0.30,0.47,swell+chop*0.72+ripple*0.54);
	color = mix(color,vec3(0.69,0.85,0.89)*sunlit,crest*0.56*(1.-smoothstep(150.,890.,d)));
	float alignment = clamp(dot(r,normalize(sun_direction)),0.,1.);
	float sheen = 0.14*pow(alignment,12.)+0.51*pow(alignment,110.)+1.16*pow(alignment,625.);
	return color+(1.-color*0.65)*sun_color*sunlit*sheen;
}
