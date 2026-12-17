shader_type canvas_item;
render_mode unshaded;

// The flight height image contains signed elevations in metres, not normalized greys.
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 axis_x;
uniform vec2 axis_y;
uniform vec2 extent;
uniform float span;
uniform float relief = 1.0;
uniform float expand = 0.0;
uniform vec2 principal;
uniform float perspective = 0.0;

float line_at(float value) {
	float d = abs(fract(value + 0.5) - 0.5);
	return 1.0 - smoothstep(0.0, max(fwidth(value), 0.0001), d);
}

void fragment() {
	vec2 delta_px = UV * extent - principal;
	vec2 point = principal + delta_px / (1.0 + delta_px.y * perspective);
	vec2 world = origin + axis_x * point.x + axis_y * point.y;
	vec2 grid = world / 512.0;
	float grid_ink = max(line_at(grid.x), line_at(grid.y));
	float cross_ink = min(line_at(grid.x), line_at(grid.y));
	vec2 p = UV * 2.0 - 1.0;
	float fade = 1.0 - smoothstep(0.66, 1.03, max(abs(p.x),abs(p.y)));
	vec3 ink = vec3(0.018, 0.065, 0.125) + vec3(0.0,0.025,0.066) * (1.0 - dot(p,p));
	vec3 blue = vec3(0.12,0.48,0.83);
	ink += blue * (0.16 * grid_ink + 0.8 * cross_ink);
	float sweep = 1.0 - smoothstep(0.0, 0.12, abs(UV.x - mod(TIME * 0.12, 1.5) + 0.2));
	// Stack horizontal sections, lifting each contour above the projection plane.
	for (int i=0; i<10; i++) {
		float level = float(i);
		float h = (level <= 1.0) ? (level - 1.0) * 9.0 : 4.0 + 4.5 * (level - 2.0) * level;
		vec2 uv = (world + axis_y * (level - 1.0) * 4.0 * relief) / span + 0.5;
		float delta = texture(heights,uv).r - h;
		float width = max(fwidth(delta),0.35);
		float edge = 1.0 - smoothstep(0.0, 1.2 * width, abs(delta));
		float inside = smoothstep(-0.5 * width, 0.5 * width, delta);
		vec3 band = mix(vec3(0.02,0.14,0.32),vec3(0.13,0.52,0.77),level * 0.105);
		vec3 stroke = mix(vec3(0.12,0.51,0.98),vec3(0.70,0.97,1.0),level * 0.11);
		if (i==1) {
			stroke = vec3(1.0,0.65,0.24);
			band = vec3(0.20,0.19,0.22);
		}
		ink = mix(ink, band, inside * 0.74);
		ink = mix(ink, stroke, edge * 0.86);
	}
	ink += blue * (0.06 * grid_ink + sweep * 0.14);
	// Leave the flight instruments and the subtitle band on dark glass.
	// Keep grid lines in the water visible even at the closest zoom.
	float rim = smoothstep(0.47, 1.0, abs(p.x));
	float header = 1.0 - smoothstep(0.07, 0.34, UV.y);
	float footer = smoothstep(0.59, 0.76, UV.y);
	float glass = max(footer, max(header * (0.65 + 0.3 * rim), 0.89 * rim));
	float light = 1.0 - smoothstep(0.15, 0.95, length(p + vec2(0.0, 0.14)));
	ink = mix(ink, ink * vec3(0.78, 0.85, 0.86) + vec3(0.01,0.060,0.075) * light, expand);
	fade = mix(fade, 1.0 - glass, expand);
	COLOR = vec4(ink,fade);
}
