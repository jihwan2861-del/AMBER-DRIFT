shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// A projected shell: hexagon cells, slow scan lines, brightest where it is seen edge-on.
uniform vec4 tint : source_color = vec4(1.0,0.16,0.12,1.0);
uniform vec3 size = vec3(1.0);       // scales the mesh to metres, so the cells stay even
uniform float cell = 4.2;            // metres across a cell; 0 leaves the cells out
uniform float strength : hint_range(0.0,1.5) = 1.0;
uniform float reveal : hint_range(0.0,1.0) = 1.0; // how much of it stands, from the nose back
uniform float body : hint_range(0.0,1.0) = 0.16;  // alpha of the plain fill
uniform float struck : hint_range(0.0,1.0) = 0.0; // brightens where shots are stopped
varying vec3 at;

void vertex() {
	at = VERTEX*size;
}

float hex_edge(vec2 p) {
	const vec2 s = vec2(1.0,1.7320508);
	vec2 a = mod(p,s)-s*0.5;
	vec2 b = mod(p-s*0.5,s)-s*0.5;
	vec2 g = dot(a,a) < dot(b,b) ? a : b;
	g = abs(g);
	return 0.5-max(dot(g,normalize(s)),g.x);
}

void fragment() {
	float rim = pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),2.2);
	float scan = 0.5+0.5*sin(at.y*3.2-TIME*2.6);
	float lines = 0.0;
	if (cell > 0.0) lines = 1.0-smoothstep(0.02,0.075,hex_edge(at.xz/cell));
	float front = mix(-1.15,1.15,reveal)*size.z;
	float up = 1.0-smoothstep(front-1.5,front,at.z);
	float lip = up*smoothstep(front-5.0,front-1.0,at.z)*(1.0-smoothstep(0.9,1.0,reveal));
	float near = smoothstep(9.0,30.0,-VERTEX.z);
	ALBEDO = mix(tint.rgb,vec3(1.0,0.72,0.62),clamp(rim*0.45+lip*0.5+struck*0.35,0.0,1.0));
	ALPHA = clamp((body*(0.65+0.35*scan)+rim*0.62+lines*0.34+lip*0.5+struck*0.2)*strength*up,0.0,0.92)*near;
}
