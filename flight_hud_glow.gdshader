shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 glow_color : source_color = vec4(1.0, 0.96, 0.84, 1.0);
uniform float glow_strength : hint_range(0.0, 1.0) = 0.34;
uniform float glow_radius : hint_range(0.0, 8.0) = 4.0;
varying vec4 stamp_color;

void vertex() {
	stamp_color = COLOR;
}

void fragment() {
	vec2 span = TEXTURE_PIXEL_SIZE * glow_radius;
	float center = texture(TEXTURE, UV).a;
	float blurred = center * 0.16;
	for (int i = 0; i < 8; i++) {
		float angle = 0.78539816 * float(i);
		vec2 direction = vec2(cos(angle), sin(angle));
		blurred += texture(TEXTURE, UV + direction * span * 0.45).a * 0.07;
		blurred += texture(TEXTURE, UV + direction * span).a * 0.035;
	}
	float halo = blurred * (1.0 - center);
	COLOR = vec4(glow_color.rgb * stamp_color.rgb, halo * glow_strength * stamp_color.a * glow_color.a);
}
