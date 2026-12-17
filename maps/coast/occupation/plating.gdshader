shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D plating : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D trims : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 sunrise;
varying vec3 at;
varying vec3 n_world;

void vertex() {
	at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	n_world = (MODEL_NORMAL_MATRIX*NORMAL);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD-at;
	float dist = length(eye);
	eye /= max(0.001,dist);
	vec3 n = normalize(n_world);
	if (dot(n,eye) < 0.0) n = -n;
	float finish = round(UV2.x);
	// The painted strips live at irregular heights in the atlas. Leave a small
	// gutter for filtering along both edges of each of the four bands.
	vec2 band = vec2(0.009,0.245);
	if (finish == 2.0) band = vec2(0.257,0.497);
	if (finish == 3.0) band = vec2(0.519,0.719);
	if (finish == 4.0) band = vec2(0.76,0.993);
	vec2 st = vec2(UV.x,mix(band.x,band.y,clamp(UV.y,0.0,1.0)));
	vec3 plates = texture(plating,UV).rgb;
	vec3 trim = texture(trims,st).rgb;
	float wear = pow(smoothstep(0.53,0.82,plates.r),1.4);
	vec3 base = COLOR.rgb * (0.24 + plates * 1.75);
	base = mix(base,vec3(0.84,0.81,0.77),wear*0.48);
	if (finish >= 1.0 && finish <= 4.0) base = trim * (0.52 + COLOR.rgb*0.85);
	// Rim and horizon reflections follow the viewing direction on beams and pipes.
	vec3 reflected = reflect(-eye,n);
	float edge = pow(1.0-max(0.0,dot(n,eye)),3.2);
	vec3 key = sunrise;
	float sun = max(0.0,dot(key,n));
	float sky = n.y*0.5 + 0.5;
	vec3 fill = mix(vec3(0.37,0.29,0.33),vec3(0.64,0.67,0.9),sky);
	float spec = pow(max(0.0,dot(reflected,key)),25.0);
	float glint = exp(-abs(reflected.y-0.055)*16.0);
	vec3 lit = base*(fill + vec3(0.85,0.46,0.29)*sun);
	lit += vec3(0.065,0.039,0.037)+vec3(0.27,0.095,0.009)*max(0.0,COLOR.r-COLOR.g);
	lit += vec3(0.82,0.43,0.25)*(spec*0.34+glint*0.13)*(0.35+plates.r);
	lit += vec3(0.10,0.12,0.19)*edge*sky;
	lit *= 0.93 + 0.07*smoothstep(0.01,0.055,min(UV2.y,1.0-UV2.y));
	if (finish == 5.0) lit = COLOR.rgb;
	if (finish == 6.0) {
		float hot = smoothstep(0.15,0.94,UV.y);
		lit = (0.4+plates.r*0.75) * mix(vec3(0.38,0.155,0.067),vec3(1.7,0.92,0.21),hot);
	}
	if (finish == 7.0) {
		float x = UV.x*3.7;
		float bar = smoothstep(0.075,0.16,abs(fract(x)-0.5));
		float dim = 0.5 + 0.5*fract(sin(floor(x)*41.7)*413.56);
		lit = COLOR.rgb * (0.04+bar*dim*1.4);
	}
	float depth = 1.0 - exp(-max(0.0,dist-110.0)*0.00039);
	vec3 mist = mix(vec3(0.39,0.29,0.376),vec3(0.218,0.232,0.35),smoothstep(60.0,340.0,at.y));
	if (finish >= 5.0) depth *= 0.60;
	ALBEDO = mix(lit,mist,depth);
}
