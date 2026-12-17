shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// The dark body behind the lines, so that the far side of the model does not show through.
uniform vec4 tint : source_color = vec4(0.63,0.90,1.0,1.0);
uniform float reveal : hint_range(0.0,1.0) = 1.0;
varying float along;

void vertex() {
	along = VERTEX.z;
}

void fragment() {
	if (along > mix(-0.56,0.56,reveal)) discard;
	vec3 face = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	ALBEDO = vec3(0.012,0.04,0.075)+tint.rgb*(0.03+0.11*pow(abs(face.y),1.5));
}
