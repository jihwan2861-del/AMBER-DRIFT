shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled;
uniform float phase = 0.0;
varying vec3 nozzle;
varying vec3 axis;
varying float radius;

void vertex() {
	// pilot.gd scales the cone independently along its length and across the nozzle.
	nozzle = (MODELVIEW_MATRIX * vec4(0.0, -0.5, 0.0, 1.0)).xyz;
	axis = MODELVIEW_MATRIX[1].xyz;
	radius = length(MODELVIEW_MATRIX[0].xyz) * 0.49;
	// Give the feathered edge room to move inside the mesh.
	float along = VERTEX.y + 0.5;
	VERTEX.xz *= 1.65 + 1.2 * along;
}

void fragment() {
	// Closest point on the plume axis to this view ray. This also gives the
	// flame a round hot center when looking almost straight into the engine.
	vec3 start = nozzle - VIEW * dot(nozzle, VIEW);
	vec3 span = axis - VIEW * dot(axis, VIEW);
	float along = clamp(-dot(start, span) / max(dot(span, span), radius * radius), 0.0, 1.0);
	vec3 offset = (start + span * along) / radius;
	float flow = along * 16.0 - TIME * 15.0 + phase;
	vec3 across = cross(VIEW, normalize(axis));
	offset += across * along * (0.28 * sin(flow) + 0.13 * sin(flow * 1.65));
	float ripple = sin(flow + 2.4 * dot(offset, across));
	float width = (1.0 - along) * (1.06 + 0.34 * along + 0.12 * ripple);
	float edge = length(offset) / max(width, 0.05);
	float heat = 1.0 - along * 0.80 - edge * 0.67 + 0.055 * ripple;
	vec3 color = mix(vec3(0.95, 0.14, 0.035), vec3(1.0, 0.53, 0.07), smoothstep(0.06, 0.45, heat));
	color = mix(color, vec3(1.0, 0.96, 0.73), smoothstep(0.46, 0.78, heat));
	ALBEDO = color;
	ALPHA = (1.0 - smoothstep(0.34, 1.20, edge)) * (1.0 - smoothstep(0.42, 0.98, along));
}
