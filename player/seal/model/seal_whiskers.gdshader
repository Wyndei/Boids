shader_type spatial;
render_mode unshaded;
render_mode cull_disabled;

uniform float discard_threshold : hint_range(0.0, 1.0, 0.01) = 0.01;

uniform sampler2D tex : source_color, filter_nearest;

void fragment() {
	
	vec3 color = texture(tex,UV).rgb;
	
	if (distance(color, vec3(0.0)) < discard_threshold){
		discard;
	}
	
	ALBEDO = color;
	
}
