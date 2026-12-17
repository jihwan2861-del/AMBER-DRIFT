shader_type canvas_item;
render_mode unshaded;

uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec4 atlas_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float detail : hint_range(0.0, 1.0) = 0.0;
uniform vec3 focus = vec3(0.0);

void fragment() {
	vec2 uv = (UV - atlas_rect.xy) / atlas_rect.zw;
	vec3 navy = vec3(0.007, 0.027, 0.066);
	vec3 map = texture(atlas, uv).rgb;
	// Fade into the same navy when the tactical map is inset for submenus.
	float fade = clamp((1.0 - atlas_rect.w) * 22.0, 0.0, 1.0);
	float edge = mix(1.0, smoothstep(0.0, 0.14, min(uv.y, 1.0 - uv.y)), fade);
	float left = mix(0.0, 0.40, detail);
	float shade = smoothstep(left, left + 0.17, UV.x);
	map *= 0.95 + 0.045 * cos(uv.y * 6.0 - TIME * 0.52);
	map = mix(navy, map, edge * shade);
	if (focus.z > 0.0) {
		vec2 p = (UV / SCREEN_PIXEL_SIZE - focus.xy) / focus.z;
		float line = exp(-abs(p.y) * 0.37) * exp(-pow(abs(p.x - 84.0) / 98.0, 2.0));
		map += vec3(0.16, 0.54, 0.89) * line * smoothstep(0.0, 20.0, p.x);
		map += vec3(0.27, 0.15, 0.02) * exp(-length(p * vec2(1.0, 0.54)) * 0.12);
	}
	COLOR = vec4(map, 1.0);
}
