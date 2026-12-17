shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://flight_sun.gdshaderinc"
uniform bool continental = false;
varying vec3 world;
varying vec3 normal_world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;normal_world=normalize(MODEL_NORMAL_MATRIX*NORMAL); VERTEX.y=max(VERTEX.y,0.15);}
void fragment(){
	vec2 p=world.xz;
	float grain=(textureLod(weather,p/83.,0.).r-.5)*4.+(textureLod(weather,p/24.,0.).r-.5)*1.4;
	float h=world.y+grain*.23;
	if(h < -1.7)discard;
	float sunlit = cloud_sun(world);
	if(h<0.65){
		vec3 base=vec3(.065,.245,.35)*mix(sky_fill,vec3(1.),.3+.6*sunlit*sun_color.g);
		vec3 sea=sea_reflection(base,p,CAMERA_POSITION_WORLD-world,sunlit,TIME);
		sea=mix(sea,vec3(.12,.52,.54)*sunlit,smoothstep(-1.7,.2,h)*.83);
		float wash=sin(TIME*1.25+p.x*.12+p.y*.09+grain)*.19;
		float fringe=textureLod(weather,p/34.+vec2(.012,-.02)*TIME,0.).r;
		ALBEDO=mix(sea,vec3(.83,.91,.90)*sunlit,smoothstep(-.57,.12,h-wash)*(.45+.5*fringe));
	}else{
	vec3 c=mix(vec3(.76,.70,.52),vec3(.31,.46,.23),smoothstep(.9,2.4,h));
	c=mix(c,vec3(.19,.37,.19),smoothstep(2.,6.,h));
	c=mix(c,vec3(.32,.43,.24),smoothstep(12.,18.,h));
	if(h>22. || (h>10. && normal_world.y<.74))c=vec3(.48,.50,.48);
	if(h>29.)c=vec3(.64,.65,.60);
	if(continental && h>3.9){
		float band=h+grain*1.6;
		c=vec3(.34,.62,.24);
		if(band>12.)c=vec3(.22,.52,.23);
		if(band>23.)c=vec3(.17,.43,.22);
		if(band>36.)c=vec3(.36,.51,.28);
		if(band>48. || normal_world.y<.57)c=vec3(.48,.48,.42);
		if(band>62.)c=vec3(.76,.78,.74);
	}
	float light=clamp(dot(normalize(normal_world),sun_direction),0.,1.);
	ALBEDO=c*(sky_fill+sun_color*light*.85*sunlit+grain*.08);
	}
}
