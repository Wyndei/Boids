shader_type spatial;
render_mode cull_disabled;
render_mode unshaded;

group_uniforms textures;
uniform sampler2D image_texture : filter_nearest_mipmap, source_color;

group_uniforms swim;
uniform float swim_speed : hint_range(0.0, 10.0, 0.01) = 1.0;
uniform float rotate_amount : hint_range(0.0, 10.0, 0.01) = 1.0;
uniform float tail_amount : hint_range(0.0, 10.0, 0.01) = 1.0;
uniform float tail_pivot : hint_range(0.0, 10.0, 0.01) = 0.5;

varying vec4 custom_data;

void vertex() {
	
	custom_data = INSTANCE_CUSTOM;
	
	float t = custom_data.w * 10.0;
	
	vec3 pos = VERTEX;
	
	float angle = sin(VERTEX.z + t * 4.0 * swim_speed) * 0.25 * rotate_amount;
	//angle = 0.0;
	
	float sina = sin(angle);
	float cosa = cos(angle);
	
	VERTEX.x = (pos.x*cosa - pos.y*sina); // rotation
	VERTEX.y = (pos.x*sina + pos.y*cosa);
	
	VERTEX.x += sin((VERTEX.z * 0.5 + t) * 4.0 * swim_speed) * 0.05 * ((-VERTEX.z + tail_pivot) * 5.0 * tail_amount);
	VERTEX.y += sin((VERTEX.x - t) * 0.25 * swim_speed) * 0.025;
	
	VERTEX *= custom_data.y;

}

void fragment() {
	vec3 color = texture(image_texture,UV).rgb;
	ALBEDO = color;
	
	
	ALBEDO = mix(color, vec3(1.0,0.0,0.0), float(custom_data.x));
	if (float(custom_data.x) == 2.0){
		ALBEDO = vec3(1.0);
	}
	
	ALBEDO = vec3(float(custom_data.z) / 4.0);
}
