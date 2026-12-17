shader_type canvas_item;

uniform sampler2D foreground_mask : filter_nearest, repeat_disable;
uniform int background_pixel_size : hint_range(1,4) = 2;
uniform float dither_strength : hint_range(0.,1.) = 0.42;
uniform float color_steps = 32.;
uniform float coastal_grade : hint_range(0.,1.) = 0.8;
uniform float dusk_grade : hint_range(0.,1.) = 0.69;
// Speed cue, driven by flight.gd: 0 at cruise, 1 at the top of a ring's push.
uniform float speed_fx : hint_range(0.,1.) = 0.;
// How scenery moves on screen: flow.xy + (UV - 0.5) * flow.z.
uniform vec3 flow = vec3(0.,0.,1.);
uniform float edge_blur = 0.07;  // smear length at the corners at full speed
uniform float edge_shade = 0.15; // how far the corners dim toward shade_tint at full speed
uniform vec3 shade_tint = vec3(0.30,0.10,0.28);
// Hot air behind the nozzles, driven by flight.gd. Positions and sizes are in pixels of the
// view texture; shifts are in pixels of a 270-line view.
uniform float heat = 0.;              // 0 off, low at cruise, 1 on a dash
uniform float engine_glow = 0.;
uniform vec4 plume_near = vec4(0.);   // where the two plumes leave the nozzles: xy and zw
uniform vec4 plume_far = vec4(0.);    // where they fade out
uniform vec4 plume_width = vec4(0.);  // radius at the nozzle and at the far end, xy then zw
uniform float haze_shift = 5.0;       // most a plume moves the scenery behind it
const int pattern[16] = int[16](0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5);

// How far one plume of hot air shifts the view at p: ripples roll down it from the nozzle.
vec2 haze(vec2 p, vec2 a, vec2 b, vec2 width, float time) {
	vec2 ab = b - a;
	float len = length(ab);
	if (len < 0.5 || width.x <= 0.) return vec2(0.);
	vec2 axis = ab / len;
	vec2 side = vec2(-axis.y, axis.x);
	float t = dot(p - a, axis) / len;
	float r = max(mix(width.x, width.y, clamp(t, 0., 1.)), 1.);
	float across = dot(p - a, side) / r;
	float w = (1. - smoothstep(0.4, 1., abs(across))) * smoothstep(-0.1, 0.12, t) * (1. - smoothstep(0.55, 1., t));
	if (w <= 0.) return vec2(0.);
	float down = t * len / max(width.x, 1.);
	float wave = sin(down * 2.4 - time * 23. + across * 2.4) + 0.6 * sin(down * 4.3 - time * 37. - across * 3.3 + 1.7);
	float sway = sin(down * 1.5 - time * 15. + 0.8);
	return (side * wave + axis * 0.4 * sway) * (w * 0.62);
}

void fragment() {
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	// Sharp bilinear (the texture is filtered linearly): texels stay crisp, but at
	// a fractional window scale their edges blend over one screen pixel instead of
	// some texels being a pixel wider than others, which wobbles as the view moves.
	// At whole-number scales this samples exactly like nearest filtering.
	vec2 texel = UV / TEXTURE_PIXEL_SIZE - 0.5;
	vec2 edge = clamp((fract(texel) - 0.5) / max(fwidth(texel), vec2(1e-4)) + 0.5, 0., 1.);
	vec2 crisp = (floor(texel) + edge + 0.5) * TEXTURE_PIXEL_SIZE;
	float block = float(background_pixel_size);
	vec2 tile = floor(pixel / block);
	vec2 center = (tile * block + floor(block * 0.5) + 0.5) * TEXTURE_PIXEL_SIZE;
	// Protect the real silhouette and prevent a sampled wing pixel from
	// spreading into adjacent sky. Depth and transparent edges stay intact.
	float mask = max(texture(foreground_mask,UV).a,texture(foreground_mask,center).a);
	bool fine = mask > 0.01;
	// Faint tracer halos and smoke still need fine sampling, but applying
	// the full airframe grade to them leaves a visible disc at twilight.
	float coverage = smoothstep(0.01, 0.78, mask);
	vec2 sample_uv = background_pixel_size == 1 ? UV : (fine ? crisp : center);
	if (!fine && heat > 0.) {
		vec2 at = sample_uv / TEXTURE_PIXEL_SIZE;
		float unit = 1. / (TEXTURE_PIXEL_SIZE.y * 270.);
		vec2 shift = (haze(at, plume_near.xy, plume_far.xy, plume_width.xy, TIME) + haze(at, plume_near.zw, plume_far.zw, plume_width.zw, TIME + 3.1)) * heat * haze_shift;
		// The haze bends only the scenery: a shift that would pull the jet's own pixels out
		// past its outline is dropped.
		vec2 moved = sample_uv + shift * unit * TEXTURE_PIXEL_SIZE;
		if (texture(foreground_mask, moved).a <= 0.01) sample_uv = moved;
	}
	ivec2 bayer = ivec2(fine ? pixel : tile) % 4;
	float bias = ((float(pattern[bayer.y*4+bayer.x])+0.5)/16.0-0.5)*dither_strength;
	float steps = max(8.,color_steps*0.75);
	vec3 color = texture(TEXTURE,sample_uv).rgb;
	if (speed_fx > 0.) {
		vec2 off = sample_uv - 0.5;
		float aspect = TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x;
		// 0 in the middle of the screen, 1 in the corners. Only the outer band smears:
		// crisp detail streaming past is what reads as speed, so most of it stays sharp.
		float reach = length(off * vec2(aspect,1.)) / length(vec2(aspect,1.) * 0.5);
		float rim = smoothstep(0.55, 1.05, reach) * speed_fx;
		if (!fine && rim > 0.001) {
			// Average taps back along the scenery's path, so the edges streak while the
			// aircraft and the sight stay sharp. Taps start from the block's own center,
			// so the strong look keeps its chunky pixels.
			vec2 pull = (flow.xy + off * flow.z) * edge_blur * rim;
			float span = length(pull);
			if (span > 0.12) pull *= 0.12 / span;
			vec3 sum = vec3(0.);
			for (int i = 0; i < 8; i++) sum += texture(TEXTURE,sample_uv - pull * (float(i) / 7.)).rgb;
			color = sum / 8.;
		}
		float shade = smoothstep(0.36, 1.05, reach) * edge_shade * speed_fx;
		color = mix(color, color * 0.45 + shade_tint * 0.2, shade);
	}
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	// Keep the sky blue while warming neutral sunlit surfaces.
	float neutral = 1.0 - smoothstep(0.05, 0.48, max(color.b - color.r, 0.0));
	float light = smoothstep(0.34, 0.88, luma) * neutral;
	float shadow = 1.0 - smoothstep(0.04, 0.52, luma);
	vec3 graded = mix(vec3(luma), color, mix(0.91, 1.03, coverage));
	graded += vec3(0.018, 0.024, 0.050) * shadow;
	graded += vec3(0.074, 0.018, -0.055) * light;
	color = mix(color, graded, coastal_grade);
	// Lower midtones most, keeping deep aircraft detail and bright exhaust legible.
	float midtone = 4.0 * luma * (1.0 - luma);
	vec3 dusk_gain = vec3(1.0) - vec3(0.25, 0.22, 0.15) * midtone;
	color *= mix(vec3(1.0), dusk_gain, dusk_grade * mix(1.0, 0.65, coverage));
	// Reuse the projected nozzle centers. The two close exits of a single
	// engine share a highlight, and the falloff scales with camera distance.
	if (engine_glow > 0.0) {
		vec2 at = UV / TEXTURE_PIXEL_SIZE;
		vec2 left = (at - plume_near.xy) / max(plume_width.x, 1.0);
		vec2 right = (at - plume_near.zw) / max(plume_width.z, 1.0);
		float radius2 = min(dot(left, left), dot(right, right));
		float glow = 0.62 * exp(-1.5 * radius2) + 0.25 * exp(-0.25 * radius2);
		color += vec3(1.0, 0.41, 0.105) * glow * engine_glow;
	}
	// Cool the coast shadows while keeping aircraft markings readable in backlight.
	float value = dot(color, vec3(0.213, 0.715, 0.072));
	color = mix(vec3(value), color, mix(0.59, 0.96, coverage));
	color = (color - 0.43) * 1.18 + 0.377;
	color += vec3(-0.018, 0.025, 0.052) * (1.0 - smoothstep(0.1, 0.67, value));
	color += vec3(0.062, 0.03, -0.015) * smoothstep(0.57, 0.96, value);
	color *= 1.0 - 0.21 * smoothstep(0.29, 0.75, length(UV - 0.5));
	color += coverage * vec3(0.081, 0.071, 0.065) * (1.0 - smoothstep(0.2, 0.68, value));
	vec3 coarse = floor(color * steps + 0.5 + bias) / steps;
	vec3 detail = floor(color * color_steps + 0.5 + bias) / color_steps;
	COLOR = vec4(clamp(color_steps >= 255.0 ? color : mix(coarse, detail, coverage), 0., 1.), 1.);
}
