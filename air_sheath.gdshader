shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Wind wrapping the jet on a dash: soft streaks of air peel off around the nose and slide
// straight back past it, alike on every side, fading as they pass it. The air bends the
// scenery seen through it, most inside the streaks, in ripples that run back with them.
// Both are strongest where the sheath is seen edge-on, so from above they outline the jet
// rather than cover it.
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float strength = 0.0;  // 0 hidden, 0.7 while a dash holds, up to 1 as it kicks in
uniform float flow = 0.0;      // how far the streaks have slid back, in sheath lengths
uniform float kick = 0.0;      // 1 as a dash kicks in, easing to 0: every lane gusts at once
uniform float opacity = 0.22;   // how solid the brightest streak is while a dash holds
uniform float bend = 2.2;      // most the air shifts the scenery, in pixels of a 270-line view
uniform float lanes = 24.0;    // streak lanes around the sheath
uniform float width = 0.5;     // share of its lane a streak spreads over

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

// How far the scenery at a point of the screen is from the camera, along the view.
float scene_distance(vec2 uv, mat4 inv_projection) {
	float depth = texture(scene_depth, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 at = inv_projection * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 at = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
#endif
	return -at.z / at.w;
}

void fragment() {
	float around = UV.x * lanes + 0.38 * sin(UV.x * TAU * 3.0 + UV.y * 5.0 - flow * 0.8);
	float lane = mod(floor(around), lanes);
	float seed = hash(lane);
	// Soft across, at least a screen pixel. Where the lanes crowd together, as on a side of
	// the sheath seen edge-on, they blend into an even film instead of shimmering.
	float blur = max(fwidth(around), 1e-4);
	float crowd = smoothstep(0.12, 0.3, blur);
	float across = abs(fract(around) - 0.5) * 2.0;  // 0 down the middle of a lane, 1 at its edges
	float line = mix(1.0 - smoothstep(max(0.0, width * 0.3 - blur), width + blur, across), width * 0.8, crowd);
	// One streak at a time down each lane, each lane at its own pace; a few pass by unlit,
	// except as a dash kicks in.
	float t = UV.y * 0.8 - flow * (0.8 + 0.4 * seed) + seed * 7.0;
	float run = fract(t);
	float gust = hash(floor(t) * 1.7 + lane * 0.31);
	float streak = smoothstep(0.0, 0.35, run) * (1.0 - smoothstep(0.45, 0.55, run)) * smoothstep(0.12, 0.25, gust + 0.3 * kick);
	streak *= 1.0 - 0.85 * crowd;
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Hidden ahead of the wings, where the jet covers the sheath and the lanes crowd.
	float ends = smoothstep(0.3, 0.55, UV.y) * (1.0 - smoothstep(0.82, 1.0, UV.y));
	float near = smoothstep(3.0, 6.0, -VERTEX.z);  // never right in front of the camera
	float cover = ends * near * strength * (1.0 - smoothstep(0.72, 0.99, rim));
	float wisp = line * streak;

	// Ripples run back down the lanes with the streaks, and sway them sideways a little.
	vec2 down = vec2(dFdx(UV.y), dFdy(UV.y));
	down /= max(length(down), 1e-6);
	vec2 side = vec2(-down.y, down.x);
	float phase = UV.y * 45.0 - flow * 25.0;
	vec2 shift = (down * sin(phase) + side * 0.6 * sin(phase * 0.6 + UV.x * TAU * 8.0)) * bend * cover * wisp;
	vec2 bent = SCREEN_UV + shift / 270.0 * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0);
	// Only the scenery beyond the sheath bends: never pull in the jet in front of it.
	if (scene_distance(bent, INV_PROJECTION_MATRIX) < -VERTEX.z) bent = SCREEN_UV;
	float glow = opacity * clamp(wisp * (0.65 + 0.35 * gust) * cover * 1.7, 0.0, 1.0);
	ALBEDO = mix(texture(scene, bent).rgb, vec3(0.88, 0.96, 1.0), glow);
	// Composite only the moving wisps. The screen copy already includes atmospheric fog. 
	ALPHA = cover * smoothstep(0.02, 0.55, wisp);
}
