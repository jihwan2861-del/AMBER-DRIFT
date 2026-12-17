shader_type sky;
#include "res://flight_weather.gdshaderinc"

void sky() {
	vec3 ray = EYEDIR;
	float elevation = max(ray.y, 0.0);
	vec3 horizon = horizon_color();
	vec3 zenith = mix(vec3(0.10,0.34,0.64), vec3(0.095,0.13,0.32), twilight);
	vec3 backdrop = mix(horizon, zenith, pow(elevation, 0.52));
	vec3 sunlight = LIGHT0_DIRECTION;
	float sun_dot = max(dot(ray, sunlight), 0.0);
	vec3 warmth = mix(vec3(1.0,0.79,0.49), vec3(1.0,0.47,0.26), twilight);
	backdrop += warmth * (0.26*pow(sun_dot, 6.0) + 0.42*pow(sun_dot, 65.0) + 0.8*smoothstep(0.9995,0.9999,sun_dot));
	COLOR = backdrop;
	if (!AT_CUBEMAP_PASS && ray.y > 0.028) {
		// Shallow rays travel farther through each altitude band and need closer samples.
		int samples = int(mix(84.0, 36.0, smoothstep(0.08, 0.60, ray.y)));
		float stride = thickness / (float(samples) * ray.y);
		float start = (cloud_base - POSITION.y) / ray.y;
		// A long sightline through coastal haze softens distant banks near the horizon.
		float clarity = exp(-max(start, 0.0) / 15500.0);
		float transmission = 1.0;
		vec3 cloud = vec3(0.0);
		vec3 shade = mix(vec3(0.37,0.47,0.65), vec3(0.29,0.27,0.43), twilight);
		vec3 lit = mix(vec3(1.06,0.99,0.89), vec3(1.0,0.66,0.47), twilight);
		float scatter = pow(sun_dot, 9.0);
		for (int i=0; i<samples; i++) {
			float h = (float(i)+0.5)/float(samples);
			float dist = start + (float(i)+0.5)*stride;
			if (dist < 0.0) continue;
			vec3 p = POSITION + ray * dist;
			float mass = density(p,h);
			if (mass > 0.002) {
				float ahead = density(p + sunlight*360.0, h + sunlight.y*360.0/thickness);
				float deep = density(p + sunlight*950.0, h + sunlight.y*950.0/thickness);
				float lighting = clamp(0.24 + 0.73*exp(-1.8*ahead - 1.4*deep) + 0.22*h, 0.0, 1.0);
				float opacity = 1.0-exp(-mass*stride*0.0022);
				cloud += transmission*opacity*mix(shade,lit,lighting);
				transmission *= 1.0-opacity;
				if (transmission < 0.025) break;
			}
		}
		cloud += warmth * scatter * transmission * (1.0 - transmission) * 1.35;
		COLOR = mix(backdrop, cloud + transmission*backdrop, clarity * smoothstep(0.04,0.22,ray.y));
	}
}
