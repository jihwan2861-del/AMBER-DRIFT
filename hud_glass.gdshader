shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;

// Project the complete drawing (including glyph corners and radar contacts)
// onto a virtual pane, around a fixed point in the 960 x 540 HUD layout.
uniform vec2 center_px;
uniform float unit = 1.0;
uniform float side = 1.0;
uniform bool lower = false;
uniform bool upper = false;

void vertex() {
	vec2 pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 p = (pos - center_px) / unit;
	float tilt = lower ? 0.16 : 0.24;
	float slope = lower ? 0.085 : 0.095;
	float depth = 1.0 - side * p.x * (lower ? 0.0009 : 0.0017) - p.y * 0.0006;
	// The upper pane converges towards the horizon from above. Keep the
	// long objective lines less foreshortened than the short SPD/ALT labels.
	if (upper) {
		tilt = -0.14;
		slope = -0.073;
		depth = 1.0 - side * p.x * 0.00065 + p.y * 0.0004;
	}
	vec2 plane = vec2(p.x - side * p.y * tilt, p.y + side * p.x * slope);
	if (lower) plane.y *= 0.89;
	VERTEX = center_px + plane * unit / max(depth, 0.6);
}
