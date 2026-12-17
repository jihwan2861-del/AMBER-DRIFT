shader_type canvas_item;

// A broken signal for a moment: strips of the picture slip sideways and its colours part.
// Only displacement, at a few steps a second. Nothing flashes and the picture keeps its brightness.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount : hint_range(0.0,1.0) = 0.0;
uniform float clock = 0.0;

float noise(vec2 p) {
	return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);
}

void fragment() {
	float beat = floor(clock*8.0);
	float row = floor(SCREEN_UV.y*26.0+noise(vec2(beat,3.0))*4.0);
	float pick = noise(vec2(row,beat));
	float slip = step(0.62,pick)*(noise(vec2(beat,row+9.0))-0.5)*0.11*amount;
	// One wide tear rolls down the picture.
	float tear = SCREEN_UV.y-fract(clock*0.75);
	slip += exp(-tear*tear*900.0)*0.035*amount;
	vec2 uv = vec2(SCREEN_UV.x+slip,SCREEN_UV.y);
	float part = (0.0022+abs(slip)*0.14)*amount;
	vec3 color = vec3(texture(screen,uv+vec2(part,0.0)).r,texture(screen,uv).g,texture(screen,uv-vec2(part,0.0)).b);
	// Slipped strips pick up the hologram's red.
	float block = step(0.9,noise(vec2(floor(SCREEN_UV.x*14.0)+row*3.0,beat+5.0)))*step(0.62,pick);
	color = mix(color,color*vec3(1.12,0.72,0.7)+vec3(0.06,0.0,0.0),(0.3+0.5*block)*step(0.62,pick)*amount);
	color *= 1.0-0.05*amount*step(0.5,fract(SCREEN_UV.y*270.0));
	COLOR = vec4(color,1.0);
}
