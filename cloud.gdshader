shader_type spatial;
render_mode unshaded;
varying vec3 local_normal;
void vertex() { local_normal = NORMAL; }
void fragment() {
	float light = dot(normalize(local_normal), normalize(vec3(-0.4, 0.85, -0.32)));
	ALBEDO = mix(vec3(0.66,0.78,0.88), vec3(0.98,0.99,1.0), smoothstep(-0.2,0.7,floor(light * 3.0) / 3.0));
}
