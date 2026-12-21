#[compute]
#version 450




layout(local_size_x = 512, local_size_y = 1, local_size_z = 1) in;



layout(set = 0, binding = 0, std430) restrict buffer MultiMeshBuffer {
    vec4 data[];
} mm_buffer;


struct BoidData {
    vec4 pos;
    vec4 vel;
    vec4 data;
    vec4 a;
};

layout(set = 0, binding = 1, std430) readonly buffer InputDataBuffer {
    BoidData data[];
} in_buffer;

layout(set = 0, binding = 2, std430) writeonly buffer OutputDataBuffer {
    BoidData data[];
} out_buffer;

layout(set = 0, binding = 3, std430) readonly buffer AvoidDataBuffer {
    vec4 positions[];
} avoid;


layout(push_constant, std430) uniform Params {
    float separation_strength;
    float alignment_strength;
    float cohesion_strength;
    float delta;

    float separation_dist;
    float alignment_dist;
    float cohesion_dist;
    float world_size;

    vec3  world_center;
    float pad_b;
} params;


void move_boids();
float random(vec3 st);
mat3 look_rot(vec3 forward, vec3 up);


const float PI = 3.1415926535897932384626433832795;
// const ivec3 world_size = ivec3(100);
const float interaction_scale = 1.0;

void main(){ 
    move_boids();
}

void move_boids() {

    uint id = gl_GlobalInvocationID.x;
    if (id >= in_buffer.data.length()) return; // Guard against out of bounds


    vec3 pos = in_buffer.data[id].pos.xyz;

    float half_size = params.world_size * 0.5;
    vec3 offset = pos - params.world_center;
    offset = mod(offset + half_size, params.world_size) - half_size; 

    pos = params.world_center + offset;

    
    vec3 data = in_buffer.data[id].data.xyz; 

    vec3 vel = in_buffer.data[id].vel.xyz;
    vec3 prev_vel = vel;
    vec3 new_vel = vec3(0.0);

    int alignment_neighbors = 0;
    int cohesion_neighbors = 0;
    vec3 total_vel = vec3(0.0);
    vec3 total_pos = vec3(0.0);

    for (uint i = 0; i < in_buffer.data.length(); i++) {

        vec3 other_pos = in_buffer.data[i].pos.xyz;

        vec3 other_offset = other_pos - params.world_center;
        other_offset = mod(other_offset + half_size, params.world_size) - half_size; 

        other_pos = params.world_center + other_offset;

        vec3 other_vel = in_buffer.data[i].vel.xyz;

        vec3 diff = pos - other_pos;

        if (diff == vec3(0.0)) {continue;}

        float dist = length(diff);

        if (dist < 2.0 && dist > 0.001) { // separation
            vec3 direction = normalize(diff);
            new_vel += (direction / dist);
        }
        if (dist < params.alignment_dist && dist > 0.001) { // alignment
            total_vel += other_vel;
            alignment_neighbors++;
        }
        if (dist < params.cohesion_dist && dist > 0.001) { // cohesion
            total_pos += other_pos;
            cohesion_neighbors++;
        }
    }

    // avoidance
    for (uint i = 0; i < avoid.positions.length(); i++){

        vec3 other_pos = avoid.positions[i].xyz;

        vec3 other_offset = other_pos - params.world_center;
        offset = mod(other_offset + half_size, params.world_size) - half_size; 

        other_offset = params.world_center + offset;

        vec3 diff = pos - other_pos;
        if (diff == vec3(0.0)) {
            continue; 
        }

        float dist = length(diff);

        if (dist < 20.0 * interaction_scale && dist > 0.001) { // separation with larger radius
            vec3 direction = normalize(diff);
            new_vel += (direction * (50.0 / dist)) * 10.0;
            // vel = vec3(0.0,1000.0,0.0);
        }
    }

    if (alignment_neighbors > 0) { // apply alignment
        vec3 average_vel = total_vel / alignment_neighbors;
        new_vel += (average_vel - vel) * 0.1;
    }

    if (cohesion_neighbors > 0) { // apply cohesion
        vec3 average_pos = total_pos / cohesion_neighbors;
        vec3 to_center = average_pos - pos;
        if (length(to_center) > 0.0001) {
            new_vel += normalize(to_center) * 0.05;
        }
    }

    
    // rotation
    vec3  old_dir   = normalize(vel);
    vec3  new_dir   = vec3(0.0);
    vec3 desire_dir = length(new_vel) > 0.0001 ? normalize(new_vel) : old_dir;

    float dot_dir = clamp(dot(old_dir, desire_dir), -1.0, 1.0);
    float angle = acos(dot_dir);

    float max_angle = (PI/2.0) * params.delta;

    vec3 raw_axis = cross(old_dir, desire_dir);
    if (angle > max_angle && length(raw_axis) > 0.0001) {
        vec3 axis = normalize(raw_axis);
        float c = cos(max_angle);
        float s = sin(max_angle);
        
        new_dir = old_dir * c + cross(axis, old_dir) * s + axis * dot(axis, old_dir) * (1.0 - c);
    }
    else {
        new_dir = desire_dir;
    }

    float new_speed  = length(mix(vel, new_vel, 0.5)); 
    vel = new_dir * new_speed;

    vel *= 0.6; // damping

    if (length(vel) < 10.0) { // speed cap
        vel = normalize(vel) * 10.0;
    }

    // move
    pos += vel * params.delta * 2.0 * data.y;  
    
    offset = pos - params.world_center;
    offset = mod(offset + half_size, params.world_size) - half_size; 

    pos = params.world_center + offset;


    // pass to out buffer
    float anim_offset = mod(data.z + (params.delta * length(clamp(vel - prev_vel,0.0, 10.0)) + (length(vel) * 0.0001)), 100.0); // animation offset for the shader speeds up by accel
    out_buffer.data[id] = BoidData(vec4(pos, 0.0), vec4(vel, 0.0), vec4(data.x, data.y, anim_offset, 0.0), vec4(0.0));


    // send to multimesh
    vec3 dir = length(vel) > 0.0001 ? normalize(vel) : vec3(0.0, 0.0, -1.0);
    mat3 rot = look_rot(dir, vec3(0.0, 1.0, 0.0));

    uint base = id * 4;

    // populate mm transform matrix + custom data
    mm_buffer.data[base + 0] = vec4(rot[0].x, rot[1].x, rot[2].x, pos.x);
    mm_buffer.data[base + 1] = vec4(rot[0].y, rot[1].y, rot[2].y, pos.y);
    mm_buffer.data[base + 2] = vec4(rot[0].z, rot[1].z, rot[2].z, pos.z);
    mm_buffer.data[base + 3] = vec4(data.y, data.x, distance(pos, avoid.positions[0].xyz), anim_offset); // custom data (speed, size, vel, anim_offset) 

}


float random(vec3 st) {
    return fract(sin(dot(st.xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453123);
}


mat3 look_rot(vec3 forward, vec3 up){
    vec3 z = normalize(forward);
    if (abs(dot(z, up)) > 0.999) {
        up = vec3(0.0, 0.0, 1.0);
    }
    vec3 x = normalize(cross(up, z));
    vec3 y = cross(z, x);
    return mat3(x, y, z);
}