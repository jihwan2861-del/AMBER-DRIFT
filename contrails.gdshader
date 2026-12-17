shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

// Vapour off the wingtips, one instance to a short piece of a trail. contrails.gd says what each
// instance carries; everything that happens to the vapour after it was left is worked out here.
uniform float now = 0.0;
uniform vec3 lit : source_color = vec3(1.0,0.97,0.93);
uniform vec3 shade : source_color = vec3(0.66,0.72,0.83);
varying float across;
varying float left_at;  // when this point was left: fixed to the air, so the wisps do not swim
varying float age;
varying float strength;
varying float lane;
varying float visible_by;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1.0,0.0)),f.x),mix(hash(i+vec2(0.0,1.0)),hash(i+vec2(1.0,1.0)),f.x),f.y);
}

void vertex() {
	vec3 from = MODEL_MATRIX[0].xyz;
	vec3 to = MODEL_MATRIX[1].xyz;
	vec3 times = MODEL_MATRIX[2].xyz;
	lane = MODEL_MATRIX[3].x;
	float t = UV.y;
	float span = times.y-times.x;
	left_at = mix(times.x,times.y,t);
	age = now-left_at;
	strength = mix(COLOR.a,INSTANCE_CUSTOM.a,t);
	float life = mix(2.4,5.5,strength);
	if (span <= 0.0 || now-times.y > life) {
		POSITION = vec4(2.0,2.0,2.0,1.0);
	} else {
		// The path between the two ends, leaving and arriving the way the wingtip did.
		vec3 a = COLOR.xyz*span;
		vec3 b = INSTANCE_CUSTOM.xyz*span;
		float t2 = t*t;
		float t3 = t2*t;
		vec3 p = (2.0*t3-3.0*t2+1.0)*from+(t3-2.0*t2+t)*a+(3.0*t2-2.0*t3)*to+(t3-t2)*b;
		vec3 way = (6.0*t2-6.0*t)*(from-to)+(3.0*t2-4.0*t+1.0)*a+(3.0*t2-2.0*t)*b;
		// It sinks, and loses its straight line as it does.
		float loose = age*age/(1.0+age*0.6);
		float q = left_at*5.1+lane*17.0;
		p.y -= 0.42*age;
		p += vec3(sin(q),0.8*sin(q*1.31+1.7),cos(q*0.83+0.6))*0.1*loose;
		vec3 eye = (VIEW_MATRIX*vec4(p,1.0)).xyz;
		vec3 along = mat3(VIEW_MATRIX)*way;
		float away = length(eye);
		vec3 side = cross(normalize(along),eye/away);
		float turned = length(side); // 0 looking straight down the trail
		side = turned > 0.0001 ? side/turned : vec3(1.0,0.0,0.0);
		float wide = times.z*(0.32+0.9*sqrt(age)+0.42*age);
		// Far off it stays wide enough to draw smoothly, and pales instead.
		float least = away*0.0011;
		float drawn = max(wide,least);
		across = UV.x;
		visible_by = min(1.0,0.25+0.75*wide/drawn)*smoothstep(1.5,6.5,away)*mix(0.3,1.0,smoothstep(0.02,0.22,turned));
		// Beyond reach of the eye: no need for it, and the haze takes it anyway.
		visible_by *= 1.0-smoothstep(650.0,900.0,away);
		VERTEX = eye+side*UV.x*drawn;
		POSITION = PROJECTION_MATRIX*vec4(VERTEX,1.0);
	}
}

void fragment() {
	float life = mix(2.4,5.5,strength);
	float old = clamp(age/life,0.0,1.0);
	// Torn edges that eat inward as it disperses.
	vec2 at = vec2(left_at*6.5+lane*31.0,across*1.1+lane*7.0);
	float wisp = 0.62*noise(at)+0.38*noise(at*vec2(2.7,2.3)+9.1);
	float bend = (wisp-0.5)*1.1*smoothstep(0.05,0.6,old);
	float r = abs(across+bend);
	float body = exp(-r*r*5.0)*(1.0-smoothstep(0.72,1.0,abs(across)));
	float torn = smoothstep(old*1.15-0.26,old*1.15+0.08,wisp);
	// Condenses just behind the tip, thickest at once, then thins as it spreads.
	float density = smoothstep(0.0,0.02,age)*(0.35*exp(-age*2.2)+0.65*pow(1.0-old,1.35));
	ALBEDO = mix(shade,lit,clamp(0.45+0.5*body-0.35*old+0.3*(wisp-0.5),0.0,1.0));
	ALPHA = clamp(body*torn*density*strength*visible_by*0.95,0.0,1.0);
}
