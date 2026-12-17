shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, cull_disabled, fog_disabled;
// Coast terrain: flat grid chunks lifted by the baked height map, faceted and lit by the baked sun.
// Below sea level the surface sits on the water line and draws the sea itself, so the coast
// never flickers against a separate water plane.
#include "res://maps/coast/coast_common.gdshaderinc"

uniform sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D canyon_face : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 dock_frame; // XZ origin and X axis of the M01 hangar portal
uniform sampler2D shade_map : filter_linear, repeat_disable; // sun, relief, wet, silt
uniform sampler2D cover_map : filter_linear, repeat_disable; // forest, fields, sandstone, river
uniform sampler2D tree_map : filter_nearest, repeat_disable; // per height sample: kind, x, z, scale/3 of what stands there
uniform vec4 town = vec4(-600.0, -500.0, 340.0, 0.5); // x, z, radius, street angle
uniform vec4 airbase = vec4(1150.0, -1030.0, -0.2, -40.0); // x, z, runway angle, runway offset
uniform vec4 airfield = vec4(1150.0, 260.0, 900.0, 34.0); // pad length, width; runway length, width

varying vec3 world;
varying float ground;
varying float facet;
varying vec3 soft; // the ground's normal smoothed across the facets, from the height samples

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ivec2 t = clamp(ivec2(round((w.xz + MAP_HALF) / MAP_CELL)), ivec2(0), ivec2(int(MAP_SAMPLES) - 1));
	float h = texelFetch(heights, t, 0).r;
	if (occupation_dawn) {
		// Recess only the hidden vertices under the solid dock. No fragment discard:
		// keep early depth rejection over the rest of the island.
		vec2 rel = w.xz-dock_frame.xy;
		float x = dot(rel,dock_frame.zw);
		float z = dot(rel,vec2(-dock_frame.w,dock_frame.z));
		if (abs(x) < 37.0 && z >= -27.0 && z < 9.0) h = min(h,77.5);
	}
	ground = h;
	ivec2 last = ivec2(int(MAP_SAMPLES) - 1);
	float west = max(texelFetch(heights, clamp(t - ivec2(1, 0), ivec2(0), last), 0).r, 0.0);
	float east = max(texelFetch(heights, clamp(t + ivec2(1, 0), ivec2(0), last), 0).r, 0.0);
	float north = max(texelFetch(heights, clamp(t - ivec2(0, 1), ivec2(0), last), 0).r, 0.0);
	float south = max(texelFetch(heights, clamp(t + ivec2(0, 1), ivec2(0), last), 0).r, 0.0);
	soft = normalize(vec3(west - east, 2.0 * MAP_CELL, north - south));
	facet = UV.y;
	// Skirt vertices (UV.x = 1) hang below the chunk edge to hide cracks between detail levels.
	VERTEX.y = max(h, 0.0) - UV.x * (10.0 + 2.0 * UV.y);
	world = vec3(w.x, VERTEX.y, w.z);
}

// One random number per triangle of the grid, matching the mesh's alternating diagonals.
float facet_hash(vec2 xz, float size) {
	vec2 g = (xz + MAP_HALF) / size;
	vec2 cell = floor(g);
	vec2 f = g - cell;
	float upper = mod(cell.x + cell.y, 2.0) < 0.5 ? step(f.x, f.y) : step(1.0, f.x + f.y);
	return coast_hash(cell * vec2(1.0, 2.0) + vec2(0.0, upper) + 0.37);
}

// What casts a shadow, by the kind in the caster map's r, in the caster's own size: a column
// from its foot (top height, radius at the foot and at the top) and a crown (middle height,
// radius, shape: 1 round, 2 a fir's that tapers to a point, 3 a flat cap rock).
void caster(float kind, out vec3 column, out float narrow, out vec3 crown) {
	if (kind < 0.31) { column = vec3(1.2, 1.55, 1.3); crown = vec3(0.0); } // boulder or tor
	else if (kind < 0.44) { column = vec3(1.5, 2.1, 1.6); crown = vec3(0.0); } // ledge
	else if (kind < 0.63) { column = vec3(3.4, 0.22, 0.22); crown = vec3(5.4, 2.8, 1.0); } // broadleaf
	else if (kind < 0.82) { column = vec3(8.2, 1.25, 0.65); crown = vec3(8.65, 1.5, 3.0); } // tall hoodoo
	else if (kind < 0.94) { column = vec3(5.8, 1.7, 0.8); crown = vec3(6.3, 1.6, 3.0); } // stocky hoodoo
	else { column = vec3(1.6, 0.22, 0.22); crown = vec3(4.6, 2.2, 2.0); } // fir
	narrow = column.z;
}

// How much of the sun the trees and rocks nearby take from this point: each column's shadow
// is a strip cast along the sun from its foot, each crown's an ellipse (a fir's tapers, a cap
// rock's keeps its round shape).
float tree_shadow(vec2 xz) {
	vec3 sun = normalize(sun_direction);
	vec2 away = -sun.xz / max(sun.y, 0.25); // ground shift per meter of height
	float reach = length(away);
	vec2 along = away / reach;
	vec2 across = vec2(-along.y, along.x);
	// Casters that can shade this point stand on it or up to about 25 m toward the sun.
	vec2 here = (xz + MAP_HALF) / MAP_CELL;
	ivec2 middle = ivec2(round(here - along * 1.2));
	float shadow = 0.0;
	for (int dj = -2; dj <= 2; dj++) {
		for (int di = -2; di <= 2; di++) {
			ivec2 c = middle + ivec2(di, dj);
			vec2 rel = vec2(c) - here;
			float back = -dot(rel, along);
			if (back < -1.3 || back > 3.7 || abs(dot(rel, across)) > 1.25) continue;
			vec4 t = texelFetch(tree_map, clamp(c, ivec2(0), ivec2(int(MAP_SAMPLES) - 1)), 0);
			if (t.r < 0.15) continue;
			vec3 column;
			float narrow;
			vec3 crown;
			caster(t.r, column, narrow, crown);
			float scale = t.a * 3.0;
			vec2 foot = (vec2(c) + t.gb - 0.5) * MAP_CELL - MAP_HALF;
			vec2 d = xz - foot;
			float top = reach * column.x * scale;
			float u = clamp(dot(d, along) / top, 0.0, 1.0);
			shadow = max(shadow, step(length(d - along * top * u), mix(column.y, narrow, u) * scale));
			if (crown.z < 0.5) continue;
			vec2 e = d - away * crown.x * scale;
			float r = crown.y * scale;
			if (crown.z > 2.5) {
				shadow = max(shadow, step(length(e), r));
				continue;
			}
			e = vec2(dot(e, along) * sun.y, dot(e, across));
			r *= 1.0 + 0.09 * sin(atan(e.y, e.x) * 5.0 + t.g * 40.0);
			if (crown.z > 1.5) r *= clamp(1.0 - e.x / (crown.y * scale * 2.4), 0.25, 1.2);
			shadow = max(shadow, step(length(e), r));
		}
	}
	return shadow;
}

// One layer of canyon sandstone, by its number: pale, rusty or plain.
vec3 stratum(float layer, vec3 base) {
	float pick = coast_hash(vec2(layer * 1.7 + 5.0, 9.1));
	return pick < 0.22 ? mix(base, vec3(0.92, 0.76, 0.54), 0.55)
		: (pick < 0.42 ? mix(base, vec3(0.55, 0.28, 0.18), 0.5) : base * (pick < 0.55 ? 0.93 : 1.0));
}

// Canyon and mountain walls. Sandstone carries the canyon's strata, the same at the same height
// all over the map: the broad bands, thinner layers of pale, rusty and plain rock between them,
// hard layers jutting as light lips over a dark seam, and dark streaks running down from them.
// Grey rock breaks into blocks instead. Each layer's edge is blended over the pixel it falls
// in, and what grows thinner than a pixel or two fades out, so the walls do not shimmer.
vec3 cliff(vec3 at, float h, float grain, float far, float red) {
	float sway = 0.6 * sin(at.x * 0.013 + at.z * 0.004) + 0.5 * sin(at.z * 0.011 - at.x * 0.006);
	float broad = fract((h + sway) / 9.0 + grain * 0.12);
	vec3 base = mix(vec3(0.7, 0.39, 0.24), vec3(0.82, 0.52, 0.31), step(0.55, broad));
	float u = (h + sway) / 3.4 + 0.3 * sin(h * 0.37);
	float w = max(fwidth(u), 1e-4); // layers per pixel
	float layer = floor(u);
	float f = u - layer;
	vec3 strata = mix(stratum(layer, base), stratum(layer + 1.0, base), smoothstep(1.0 - w, 1.0, f));
	float lips = 1.0 - smoothstep(0.05, 0.12, w);
	float hard = step(0.72, coast_hash(vec2(layer * 2.3 + 1.0, 4.7)));
	strata = mix(strata, mix(base, vec3(0.95, 0.8, 0.6), 0.6), hard * smoothstep(0.86 - w, 0.86, f) * lips);
	strata *= 1.0 - 0.12 * (1.0 - smoothstep(0.07, 0.07 + w, f)) * lips;
	float streak = step(0.7, coast_hash(floor(at.xz / 2.5) + layer * 3.1)) * (1.0 - f);
	strata *= 1.0 - 0.16 * streak * (1.0 - smoothstep(60.0, 150.0, far));
	vec3 sandstone = mix(base, strata, 1.0 - smoothstep(0.2, 0.45, w));
	vec3 grey = mix(vec3(0.52, 0.5, 0.46), vec3(0.58, 0.56, 0.5), step(0.5, fract(h / 9.0 + grain * 0.12)));
	vec2 block = floor(vec2(at.x + at.z, h * 1.6) / 4.0);
	grey *= 1.0 + (coast_hash(block + 0.5) - 0.5) * 0.12 * (1.0 - smoothstep(140.0, 380.0, far));
	return mix(grey, sandstone, red);
}

vec2 turn(vec2 d, float angle) {
	return mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle))) * d;
}

// How much of a painted line `half_width` meters wide a pixel sees, `d` meters from its middle.
// Once the line is thinner than a pixel it fades instead of crawling as the view moves.
float stripe(float d, float half_width, float pixel) {
	return (1.0 - smoothstep(half_width - pixel * 0.5, half_width + pixel * 0.5, d)) * clamp(2.0 * half_width / pixel, 0.0, 1.0);
}

// Energy fields: solar arrays, round irrigated crops and long glasshouses on one grid of
// service roads. Returns the ground color; `glow` gets the light the plots give off.
vec3 field_color(vec2 xz, float pixel, out vec3 glow) {
	glow = vec3(0.0);
	vec2 p = turn(xz, 0.35);
	vec2 size = vec2(128.0, 84.0);
	vec2 q = p / size;
	vec2 id = floor(q);
	vec2 f = (q - id) * size; // meters into the plot
	vec2 rim = min(f, size - f);
	float edge = min(rim.x, rim.y);
	float r = coast_hash(id + 11.0);
	vec3 meadow = mix(vec3(0.36, 0.58, 0.30), vec3(0.44, 0.63, 0.34), coast_hash(id + 3.0));
	vec3 color = meadow;
	float inside = smoothstep(7.0, 7.0 + max(pixel, 0.3), edge);
	if (r < 0.40) {
		// Solar: dark blue rows, each split into panels, over pale gravel.
		float row = abs(fract(f.y / 7.0) - 0.5) * 7.0;
		float cell = abs(fract(f.x / 12.0) - 0.5) * 12.0;
		float panel = mix((1.0 - smoothstep(2.3 - pixel * 0.5, 2.3 + pixel * 0.5, row)) * smoothstep(0.0, 0.35 + pixel * 0.5, 6.0 - cell), 0.63, smoothstep(2.5, 7.0, pixel));
		color = mix(color, mix(vec3(0.50, 0.55, 0.55), vec3(0.07, 0.15, 0.30), panel), inside);
	} else if (r < 0.74) {
		// Round crops turned by a watering arm.
		vec2 c = vec2(f.x - (f.x < 64.0 ? 32.0 : 96.0), f.y - 42.0);
		float d = length(c);
		float pick = coast_hash(id + vec2(step(64.0, f.x) * 7.0, 5.0));
		vec3 crop = pick < 0.4 ? vec3(0.24, 0.52, 0.32) : pick < 0.75 ? vec3(0.50, 0.68, 0.34) : vec3(0.74, 0.72, 0.40);
		crop *= 0.96 + 0.06 * cos(d * 1.3) * (1.0 - smoothstep(1.2, 3.0, pixel));
		color = mix(color, crop, 1.0 - smoothstep(28.0, 28.0 + max(pixel, 0.5), d));
		color = mix(color, vec3(0.80, 0.84, 0.84), stripe(abs(d - 29.0), 0.7, pixel));
	} else {
		// Glasshouses: pale ribbed roofs, lit from within along the ridge.
		float bay = abs(fract(f.y / 14.0) - 0.5) * 14.0;
		float roof = mix(1.0 - smoothstep(5.2 - pixel * 0.5, 5.2 + pixel * 0.5, bay), 0.74, smoothstep(5.0, 14.0, pixel));
		vec3 glass = vec3(0.44, 0.60, 0.61) * (1.0 - 0.10 * step(0.92, fract(f.x / 8.0)) * (1.0 - smoothstep(0.4, 1.2, pixel)));
		color = mix(color, glass, roof * inside);
		color = mix(color, color * vec3(0.80, 0.86, 0.84), 1.0 - inside);
		glow = vec3(0.30, 0.18, 0.28) * stripe(bay, 0.6, pixel) * inside;
	}
	// Service roads with a lit line down the middle.
	color = mix(color, vec3(0.47, 0.51, 0.54), stripe(edge, 3.2, pixel));
	glow += vec3(0.10, 0.50, 0.56) * stripe(edge, 0.5, pixel);
	return color;
}

vec3 town_ground(vec2 xz, vec3 color, float steep, float h, float pixel, inout vec3 glow) {
	vec2 d = xz - town.xy;
	float r = length(d);
	if (r > town.z * 1.1) return color;
	vec2 q = turn(d, town.w);
	vec2 g = abs(q - round(q / 46.0) * 46.0);
	float inside = 1.0 - smoothstep(town.z * 0.85, town.z * 1.05, r);
	color = mix(color, vec3(0.55, 0.63, 0.55), inside * 0.5);
	float flat_ground = inside * (1.0 - smoothstep(0.08, 0.16, steep)) * smoothstep(2.2, 3.4, h); // none on the beach
	float road = min(g.x, g.y);
	color = mix(color, vec3(0.70, 0.73, 0.74), stripe(road, 4.4, pixel) * flat_ground); // pavement
	color = mix(color, vec3(0.20, 0.24, 0.29), stripe(road, 3.2, pixel) * flat_ground);
	glow = mix(glow, vec3(0.0), inside);
	glow += vec3(0.95, 0.52, 0.16) * stripe(abs(road - 3.4), 0.28, pixel) * flat_ground * 0.8;
	return color;
}

// Runway, taxiway and apron painted onto the flattened airbase ground.
vec3 airfield_ground(vec2 xz, vec3 color) {
	vec2 q = turn(xz - airbase.xy, airbase.z);
	vec2 pad = airfield.xy * 0.5;
	if (abs(q.x) > pad.x || abs(q.y) > pad.y) return color;
	float mown = step(0.5, fract(q.x / 24.0));
	float edge = smoothstep(pad.x - 70.0, pad.x, abs(q.x)) + smoothstep(pad.y - 40.0, pad.y, abs(q.y));
	color = mix(mix(vec3(0.46, 0.68, 0.3), vec3(0.52, 0.73, 0.33), mown), color, clamp(edge, 0.0, 1.0));
	vec3 asphalt = vec3(0.27, 0.29, 0.31);
	vec3 paint = vec3(0.92, 0.93, 0.9);
	float half_length = airfield.z * 0.5;
	float v = q.y - airbase.w;
	if (abs(q.x) < half_length && abs(v) < airfield.w * 0.5) {
		color = asphalt;
		float side = step(airfield.w * 0.5 - 1.2, abs(v));
		float center = step(abs(v), 0.8) * step(fract(q.x / 36.0), 0.5);
		float threshold = step(half_length - 28.0, abs(q.x)) * step(abs(v), airfield.w * 0.5 - 3.0) * step(fract(v / 3.2), 0.5);
		float touchdown = step(abs(abs(q.x) - (half_length - 110.0)), 22.0) * step(abs(abs(v) - 7.0), 2.0);
		color = mix(color, paint, clamp(side + center + threshold + touchdown, 0.0, 1.0));
	}
	float taxi = step(abs(q.y - 16.0), 6.0) * step(abs(q.x), half_length - 10.0);
	for (int k = -1; k <= 1; k++) {
		taxi = max(taxi, step(abs(q.x - float(k) * (half_length - 20.0)), 6.0) * step(q.y, 16.0) * step(airbase.w, q.y));
	}
	if (taxi > 0.5) {
		color = mix(asphalt, vec3(0.88, 0.75, 0.3), step(abs(q.y - 16.0), 0.45) * step(abs(q.x), half_length - 30.0));
	}
	if (q.y > 22.0 && q.y < 92.0 && q.x > -330.0 && q.x < 150.0) {
		vec2 slab = abs(fract(q / 12.0) - 0.5);
		color = mix(vec3(0.6, 0.61, 0.58), vec3(0.53, 0.54, 0.52), step(0.47, max(slab.x, slab.y)));
	}
	return color;
}

varying float river_light;

void fragment() {
	vec2 uv = coast_uv(world.xz);
	vec4 shade = texture(shade_map, uv);
	shade.r *= cloud_sun(world);
	vec4 cover = texture(cover_map, uv);
	vec3 normal = normalize(cross(dFdx(world), dFdy(world)));
	normal *= sign(normal.y + 1e-4);
	float far = distance(world, CAMERA_POSITION_WORLD);
	float grain = facet_hash(world.xz, facet) - 0.5;
	float h = ground;
	river_light = occupation_dawn && h < 0.0 ? mix(0.63,1.0,shade.r) : -1.0;
	vec3 color;
	vec3 glow = vec3(0.0); // lit lines on roads and fields, kept out of the sunlight
	float pixel = max(length(dFdx(world.xz)), length(dFdy(world.xz))); // meters of ground under one pixel
	if (h < 0.0) {
		color = coast_sea(world.xz, -h, shade.r, TIME, far, CAMERA_POSITION_WORLD - world);
	} else {
		// The smoothed slope picks out rock on hillsides, so patches do not come out as triangles;
		// a facet much steeper than that, like a canyon wall, stays rock.
		float steep = max(1.0 - normalize(soft).y, 0.92 - normal.y);
		color = mix(vec3(0.42, 0.68, 0.27), vec3(0.56, 0.64, 0.33), smoothstep(40.0, 170.0, h));
		color = mix(color, vec3(0.3, 0.6, 0.25), shade.b * 0.7); // damp gullies run greener
		color = mix(color, vec3(0.64, 0.7, 0.4), shade.a * 0.45); // fans of washed-down silt
		float farm = smoothstep(0.3, 0.6, cover.g);
		if (farm > 0.0) {
			vec3 lines;
			color = mix(color, field_color(world.xz, pixel, lines), farm);
			glow = lines * farm * (1.0 - smoothstep(0.2, 0.5, cover.r)) * (1.0 - smoothstep(0.16, 0.28, steep));
		}
		color = mix(color, vec3(0.21, 0.44, 0.22), smoothstep(0.2, 0.65, cover.r)); // forest floor
		color = mix(color, vec3(0.76, 0.6, 0.38), cover.b * smoothstep(5.0, 14.0, h)); // scrub on the sandstone
		// Steep facets are bare rock: canyon sandstone on the plateau, grey stone elsewhere.
		float red = step(0.45, cover.b);
		vec3 rock;
		if (occupation_dawn) {
			// Project bedding along the cliff instead of stretching the top-down map.
			// Two scales offset one another so seams don't ring the whole canyon.
			vec3 p = world;
			p.y = -p.y+2.2*sin(p.x*0.031+p.z*0.016)+1.8*sin(p.z*0.038);
			vec3 side = pow(abs(normalize(soft)),vec3(4.0));
			side /= max(0.001,side.x+side.y+side.z);
			vec3 walls = texture(canyon_face,p.zy/vec2(78.0,54.0)).rgb*side.x
				+ texture(canyon_face,p.xy/vec2(83.0,58.0)).rgb*side.z;
			vec3 ground_tex = texture(canyon_face,p.xz/122.0).rgb;
			walls += ground_tex * side.y;
			vec3 grain_tex = texture(canyon_face,vec2(p.x+p.z*0.73,p.y*1.34)/29.0).rgb;
			rock = walls*0.9+grain_tex*0.28;
			rock = mix(vec3(dot(rock,vec3(0.32,0.5,0.18)))*vec3(0.88,0.92,1.06),rock,0.16+0.75*red);
			rock *= mix(vec3(0.55,0.65,0.84),vec3(1.0),smoothstep(1.0,80.0,h));
			color *= (0.77+ground_tex.r*0.38)*vec3(0.9,0.80,0.97);
		} else {
			rock = cliff(world, h, grain, far, red);
		}
		color = mix(color, rock, smoothstep(0.27, 0.36, steep + grain * 0.03));
		float snowline = 252.0 + grain * 14.0;
		color = mix(color, vec3(0.95, 0.97, 0.98), smoothstep(snowline, snowline + 8.0, h) * (1.0 - smoothstep(0.42, 0.55, steep)));
		float beach = (1.0 - smoothstep(1.1, 2.4, h)) * (1.0 - smoothstep(0.2, 0.35, steep)) * (1.0 - cover.b * 0.5);
		color = mix(color, vec3(0.9, 0.84, 0.62), beach);
		color = town_ground(world.xz, color, steep, h, pixel, glow);
		color = airfield_ground(world.xz, color);
		// Tree and rock shadows, near enough to tell apart; farther off the ground colors stand in.
		float sunlit = shade.r;
		if (far < 420.0) {
			float contact = occupation_dawn ? 1.0-smoothstep(0.20,0.43,steep) : 1.0;
			sunlit *= 1.0 - 0.78 * tree_shadow(world.xz) * (1.0 - smoothstep(260.0,420.0,far))*contact;
		}
		// Lit mostly by the smoothed normal, so slopes shade softly instead of facet by facet.
		vec3 lit = normalize(mix(normal, normalize(soft), 0.85));
		color *= coast_light(lit, sunlit, shade.g) * (1.0 + grain * 0.025);
		color += glow;
		if (occupation_dawn) {
			color += vec3(0.045,0.038,0.072)+vec3(0.21,0.071,0.024)*smoothstep(43.0,108.0,h)*max(0.0,dot(lit,sun_direction));
		}
		if (cover.a > 0.45) {
			color = mix(color, coast_sea(world.xz, 3.0, shade.r, TIME, far, CAMERA_POSITION_WORLD - world), smoothstep(0.45, 0.6, cover.a));
		}
	}
	ALBEDO = coast_air(color, world, CAMERA_POSITION_WORLD - world);
	EMISSION = ring_spill(world) * (0.35 + color);
}

// Nearby buildings and moving aircraft cast into the baked landscape.
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float light_factor = river_light < 0.0 ? ATTENUATION : river_light;
		DIFFUSE_LIGHT += mix(vec3(0.43, 0.55, 0.73), vec3(1.0), light_factor);
	}
}
