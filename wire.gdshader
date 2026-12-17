shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// The edges of a baked model (tools/bake_wire.gd), each a strip kept at an even width on screen.
// The briefing looks at it with a flat camera, one unit to a pixel of the 960 x 540 board.
uniform vec4 tint : source_color = vec4(0.63,0.90,1.0,1.0);
uniform float width = 1.0;
uniform float density = 2.0;  // screen pixels to a board pixel
uniform float depth = 60.0;   // half the model's size: its far side is drawn dimmer
uniform float middle = 0.0;
uniform float reveal : hint_range(0.0,1.0) = 1.0; // drawn from the nose back
// Small markers: edges shorter than this go behind the whole model, where only its outline shows.
uniform float plain = 0.0;
varying float along;
varying float near;

void vertex() {
	along = VERTEX.z;
	vec3 here = (MODELVIEW_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 there = (MODELVIEW_MATRIX*vec4(CUSTOM0.xyz,1.0)).xyz;
	vec2 way = there.xy-here.xy;
	way = dot(way,way) > 0.000001 ? normalize(way) : vec2(1.0,0.0);
	near = clamp((here.z-middle)/depth*0.5+0.5,0.0,1.0);
	here.xy += vec2(-way.y,way.x)*UV.x*width*(UV.y < plain ? 1.0 : 0.5);
	// Clear of the skin it lies on.
	here.z += UV.y < plain ? -2.2*depth : 0.012*depth+0.2;
	if (UV.y < plain) near = 1.0;
	POSITION = PROJECTION_MATRIX*vec4(here,1.0);
}

void fragment() {
	float front = mix(-0.56,0.56,reveal);
	if (along > front) discard;
	float lip = (1.0-smoothstep(0.0,0.07,front-along))*(1.0-smoothstep(0.92,1.0,reveal));
	ALBEDO = mix(tint.rgb*mix(0.34,1.0,near),vec3(1.0),lip*0.8);
}
