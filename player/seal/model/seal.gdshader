shader_type spatial;
render_mode unshaded;
//render_mode depth_prepass_alpha;

uniform float fade_dist : hint_range(0.0, 10.0, 0.01) = 2.0;
uniform float fade_intensity : hint_range(0.0, 10.0, 0.01) = 2.0;

uniform sampler2D tex : source_color, filter_nearest;

const mat4 bayerIndex = mat4(
	vec4(00.0/16.0, 12.0/16.0, 03.0/16.0, 15.0/16.0),
	vec4(08.0/16.0, 04.0/16.0, 11.0/16.0, 07.0/16.0),
	vec4(02.0/16.0, 14.0/16.0, 01.0/16.0, 13.0/16.0),
	vec4(10.0/16.0, 06.0/16.0, 09.0/16.0, 05.0/16.0));



void fragment() {
	
	float bayerValue = bayerIndex[int(FRAGCOORD.x) % 4][int(FRAGCOORD.y) % 4];
	vec3 color = texture(tex,UV).rgb;
	
	
	float dist_to_camera = length(VERTEX);
	
	float fade_value = (fade_dist - dist_to_camera) * fade_intensity;
	fade_value = clamp(fade_value,0.0,1.0);
	
	ALBEDO = vec3(color);
	//ALBEDO = vec3(fade_value);
	
	if (bayerValue <= fade_value && !(fade_value < 0.001)){
		discard;
	}
}