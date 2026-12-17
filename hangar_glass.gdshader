shader_type canvas_item;
render_mode unshaded;

// A single piece of smoked glass around the preview. The turntable and
// lighting remain visible at full strength through the central opening.
void fragment() {
	vec2 p = UV * vec2(960.0,540.0);
	float bend = abs(p.y-275.0)*0.08;
	float left = 1.0-smoothstep(282.0,332.0+bend,p.x);
	float upper = 1.0-smoothstep(24.0,110.0,p.y);
	float lower = smoothstep(360.0,462.0,p.y);
	float edge = max(max(left,upper),lower);
	vec3 ink = vec3(0.0157,0.0471,0.098);
	float halo = 1.0-smoothstep(0.0,330.0,length(p-vec2(260.0,212.0)));
	ink += vec3(0.01,0.061,0.081)*halo;
	COLOR = vec4(ink,edge);
}
