// Positions are in world metres. The underside at dawn catches more warm
// scattered light than the deep cloud body. All passes sample the same wind.
uniform sampler3D storm : repeat_enable, filter_linear;
uniform sampler3D lobes : repeat_enable, filter_linear;
uniform vec3 sunrise;
uniform float seconds = 0.0;

float swell(vec3 pos) {
	return textureLod(storm,pos,0.0).r;
}

float billow(vec3 pos) {
	return 1.0 - textureLod(lobes,pos,0.0).r;
}

float ceiling_mass(vec3 p) {
	vec3 q = p / vec3(12500.0,8860.0,13200.0);
	float h = (p.y-1350.0)/1840.0;
	// Different winds at the base and crown shear the cloud towers.
	q += seconds * vec3(-0.00078,0.0,0.00031) + vec3(h*0.042,0.0,0.0);
	float large = swell(q+vec3(0.513,0.0,0.207));
	float regional = swell(vec3(q.x*0.40,0.475,q.z*0.36));
	float rim = billow(q*vec3(2.51,3.85,2.68));
	float detail = swell(q*6.08-vec3(seconds*0.00096,0.0,0.0));
	float fringe = swell(q.yzx*14.12+vec3(0.035,0.02,0.08));
	float body = 1.10*(large-0.5)+0.45+0.61*(regional-0.48)+0.52*(rim-0.51)+0.204*(detail-0.5)+0.088*(fringe-0.5);
	float base = 0.363 - 0.52*(body-0.32) + 0.06*(detail-0.35);
	float crown = 0.54 + (body-0.38)*0.92;
	return smoothstep(0.456,0.66,body)*smoothstep(base-0.055,base+0.074,h)
		*(1.0-smoothstep(crown-0.08,crown+0.14,h))*smoothstep(0.0,0.095,h)*(1.0-smoothstep(0.83,1.0,h));
}

// Detached banks crossing the fleet at the lower edge of the weather system.
float scud_mass(vec3 p) {
	float outside = smoothstep(3200.0,5100.0,length(p.xz-vec2(-1150.0,-440.0)));
	vec3 q = p/vec3(6060.0,4480.0,5840.0)+vec3(0.17,0.2,0.47);
	q += seconds*vec3(-0.00194,0.000083,0.00082);
	float region = swell(vec3(q.x*0.45,0.47,q.z*0.51));
	float roll = billow(q*1.64);
	float body = 0.47 + 0.8*(swell(q)-0.47) + 0.70*(roll-0.5) + 0.28*(swell(q*4.9)-0.52);
	body += (region-0.49)*0.71;
	float base = mix(598.0,398.0,outside) + 255.0*(region-0.50) - 147.0*(roll-0.5);
	float peak = base + mix(270.0,795.0,outside)*clamp((body-0.33)*2.15,0.0,1.25);
	float envelope = smoothstep(base-93.0,base+93.0,p.y)*(1.0-smoothstep(peak-109.0,peak+94.0,p.y));
	return smoothstep(0.446,0.68,body)*envelope*mix(0.28,1.1,outside)*smoothstep(320.0,480.0,p.y);
}
