shader_type sky;

uniform sampler2D weather : repeat_enable, filter_linear;
uniform sampler3D billows : repeat_enable, filter_linear;

// A deep shelf and a ragged lower edge. Work in metres to keep the cloud
// banks in place as the player turns through the storm.
const float BASE = 3050.0;
const float HEIGHT = 2080.0;
const vec3 UNDER = vec3(0.07, 0.108, 0.185);
const vec3 LIGHT = vec3(0.80, 0.90, 1.10);

float bank_mass(vec3 p, float h) {
	vec2 uv = p.xz / 20300.0 + vec2(0.13, 0.34);
	float bank = textureLod(weather, uv, 0.0).r;
	vec3 q = p / vec3(5600.0, 5200.0, 5600.0);
	float dome = 1.0 - textureLod(billows, q, 0.0).r;
	float fringe = textureLod(billows, q * 3.7, 0.0).r;
	float body = bank + 0.74*(dome-0.5) - 0.30*(fringe-0.48);
	float foot = 0.40 - 0.36*dome + 0.21*fringe - 0.2*bank;
	float bottom = smoothstep(foot,foot+0.14,h);
	float summit = smoothstep(0.0,0.16,body-h);
	return bottom*summit*smoothstep(0.47,0.71,body);
}

void sky() {
	vec3 ray = EYEDIR;
	vec3 sun = LIGHT0_DIRECTION;
	float y = max(ray.y,0.0);
	float dot_sun = max(0.0,dot(ray,sun));
	float halo = pow(dot_sun,8.0);
	vec3 horizon = vec3(0.82,0.89,0.97);
	vec3 backdrop = mix(horizon,vec3(0.34,0.46,0.65),smoothstep(0.0,0.18,y));
	backdrop += vec3(0.25,0.28,0.32)*halo + 0.22*pow(dot_sun,140.0);
	COLOR = backdrop;
	if (!AT_CUBEMAP_PASS && y>0.012) {
		float start = min((BASE-POSITION.y)/y,12200.0);
		float reach = min(HEIGHT/y,12200.0-start);
		int steps = int(clamp(ceil(reach/88.0),1.0,74.0));
		// Sample by distance with a fine, stable interleave. Equal altitudes
		// across the entire view would etch horizontal lines in shallow rays.
		float phase = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(0.06711,0.005838))));
		float offset = (phase-0.5)/float(steps);
		float trans = 1.0;
		vec3 cloud = vec3(0.0);
		for (int i=0; i<steps; i++) {
			float u = (float(i)+0.5)/float(steps) + offset;
			float stride = reach*(0.72+0.56*u)/float(steps);
			float dist = start + reach*u*(0.72+0.28*u);
			float h = (dist-start)*y/HEIGHT;
			vec3 p = POSITION + dist*ray;
			float mass = bank_mass(p,h);
			if (mass>0.003) {
				float near_shadow = bank_mass(p+sun*145.0,h+sun.y*145.0/HEIGHT);
				float far_shadow = bank_mass(p+sun*490.0,h+sun.y*490.0/HEIGHT);
				float light = exp(-1.95*near_shadow-1.65*far_shadow);
				float illumination = 0.03 + h*0.32 + light*(0.56+0.42*halo);
				float opacity = 1.0-exp(-mass*stride*0.0026);
				cloud += trans*opacity*mix(UNDER,LIGHT,illumination);
				trans *= 1.0-opacity;
				if (trans<0.018) break;
			}
		}
		float clarity = exp(-max(start,0.0)/15700.0);
		vec3 overcast = cloud + trans*backdrop;
		overcast += (1.0-trans)*trans*halo*LIGHT*1.2;
		COLOR = mix(backdrop,overcast,clarity*smoothstep(0.014,0.105,y));
		// Wind-sheared rain shafts hang below the distant banks. The two
		// world-space samples soften the edges rather than filling the view.
		vec2 ground = POSITION.xz + ray.xz*5750.0;
		ground += vec2(820.0,-220.0)*y;
		float swath = textureLod(weather,ground/19300.0,0.0).r;
		float ribbons = textureLod(weather,ground/950.0,0.0).r;
		float rain = smoothstep(0.47,0.76,swath)*mix(0.38,1.0,ribbons);
		rain *= smoothstep(0.014,0.09,y)*(1.0-smoothstep(0.13,0.23,y));
		COLOR = mix(COLOR,vec3(0.27,0.38,0.54),rain*0.63);
	}
}
