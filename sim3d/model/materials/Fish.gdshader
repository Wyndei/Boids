shader_type spatial;
render_mode cull_disabled;
render_mode unshaded;

uniform uint fish_count = 2u; 

group_uniforms textures;
uniform sampler2D tuna_texture : filter_nearest_mipmap, source_color;
uniform sampler2D tang_texture : filter_nearest_mipmap, source_color;

group_uniforms thresholds;
uniform float tuna    = 0.0;
uniform float tang    = 1.0;
uniform float herring = 2.0;
uniform float salmon  = 3.0;

varying vec4 custom_data;
varying float vert_type;
varying vec3 vertex_color;

void vertex() {
	
	custom_data = INSTANCE_CUSTOM;
	vertex_color = COLOR.rgb;
	
	// select fish
	float fish_type = float(custom_data.z);
	vert_type = (vertex_color.r) * float(fish_count);
	
	float swim_speed = 1.0;
	float rotate_amount = 1.0;
	float tail_amount = 1.0;
	float tail_pivot = 1.0;
	float res = 1.0;
	
	if (distance(tuna, custom_data.z) < 0.1){
		tail_pivot = 0.5;
	}
	
	if (distance(tang, custom_data.z) < 0.1){
		tail_amount = 0.5;
		tail_pivot = 0.05;
		res = 2.0;
	}
	
	
	if (distance(fish_type, vert_type) < 0.1){ // only animate mesh of fish
		float t = custom_data.w * 10.0;
		
		vec3 pos = VERTEX;
		
		float angle = sin(VERTEX.z + t * 4.0 * swim_speed) * 0.25 * rotate_amount;
		//angle = 0.0;
		
		float sina = sin(angle);
		float cosa = cos(angle);
		
		VERTEX.x = (pos.x*cosa - pos.y*sina); // rotation
		VERTEX.y = (pos.x*sina + pos.y*cosa);
		
		VERTEX.x += sin((VERTEX.z * 0.5 + t) * 4.0 * res *  swim_speed) * 0.05 * ((-VERTEX.z + tail_pivot) * 5.0 * res * tail_amount);
		VERTEX.y += sin((VERTEX.x - (t * res)) * 0.25 * res) * 0.025;
		
		VERTEX *= custom_data.y;
	}
	else {VERTEX = vec3(0.0);} // reduce to degenerate tris
	

}

void fragment() {
	vec3 color = vec3(1.0);
	
	if (distance(tuna, custom_data.z) < 0.1){color = texture(tuna_texture,UV).rgb;}
	
	if (distance(tang, custom_data.z) < 0.1){color = texture(tang_texture,UV).rgb;}
	
	ALBEDO = color;
	
	
	//ALBEDO = vec3(vertex_color.r);
	// show fish around id 0
	//ALBEDO = mix(color, vec3(1.0,0.0,0.0), float(custom_data.x));
	//if (float(custom_data.x) == 2.0){
		//ALBEDO = vec3(1.0);
	//}
	
	//ALBEDO = vec3(float(custom_data.z) / 4.0); // show fish type
}
