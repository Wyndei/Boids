#[compute]
#version 450




layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;



layout(set = 0, binding = 0, std430) restrict buffer MultiMeshBuffer {
    vec4 data[];
} mm_buffer;

struct BoidData {
    vec4 pos;
    vec4 vel;
};

layout(set = 0, binding = 1, std430) readonly buffer InputDataBuffer {
    BoidData data[];
} in_buffer;

layout(set = 0, binding = 2, std430) writeonly buffer OutputDataBuffer {
    BoidData data[];
} out_buffer;

layout(push_constant, std430) uniform Params {
    float separation;
    float alignment;
    float cohesion;
    float delta;
} params;


void move_boids();
float random(vec3 st);
mat3 look_rot(vec3 forward, vec3 up);


const float PI = 3.1415926535897932384626433832795;
const ivec3 world_size = ivec3(100);
const float interaction_scale = 0.25;

void main(){ 
    move_boids();
}

void move_boids() {

    uint id = gl_GlobalInvocationID.x;
    if (id >= in_buffer.data.length()) return; // Guard against out of bounds


    vec3 world_offset = world_size/2;

    vec3 pos = in_buffer.data[id].pos.xyz;
    pos = mod(pos + world_size, world_size) - world_offset;

    vec3 vel = in_buffer.data[id].vel.xyz;


    int alignment_neighbors = 0;
    int cohesion_neighbors = 0;
    vec3 total_vel = vec3(0.0);
    vec3 total_pos = vec3(0.0);

    for (uint i = 0; i < in_buffer.data.length(); i++) {

        vec3 other_pos = in_buffer.data[i].pos.xyz;
        other_pos = mod(other_pos + world_size, world_size) - world_offset;

        vec3 other_vel = in_buffer.data[i].vel.xyz;
        vec3 diff = pos - other_pos;

        if (diff == vec3(0.0)) {
            continue; 
        }

        float dist = length(diff);

        if (dist < 5.0 * interaction_scale && dist > 0.001) { // separation
            vec3 direction = normalize(diff);
            vel += (direction / dist);
        }

        if (dist < 10.0 * interaction_scale && dist > 0.001) { // alignment
            total_vel += other_vel;
            alignment_neighbors++;
        }

        if (dist < 20.0 * interaction_scale && dist > 0.001) { // cohesion
            total_pos += other_pos;
            cohesion_neighbors++;
        }
    }


    if (alignment_neighbors > 0) { // apply alignment
        vec3 average_vel = total_vel / alignment_neighbors;
        vel += (average_vel - vel) * 0.1;
    }

    if (cohesion_neighbors > 0) { // apply cohesion
        vec3 average_pos = total_pos / cohesion_neighbors;
        vec3 direction = normalize(average_pos - pos);
        vel += direction * 0.01;
    }

    if (length(vel) < 3.0) {
        vel = normalize(vel) * 3.0;
    }

    // randomize velocity slightly
    // float angle = random(pos + vel) * 2.0 * PI;
    // vel += vec3(cos(angle), sin(angle)) * 0.1;


    vel *= 0.99; // damping

    // move
    pos += vel * params.delta * 2.0;
    pos = mod(pos  + world_size, world_size) - world_offset;      

    out_buffer.data[id] = BoidData(vec4(pos,0.0), vec4(vel,0.0));


    // send to multimesh

    vec3 dir = length(vel) > 0.0001 ? normalize(vel) : vec3(0.0, 0.0, -1.0);
    mat3 rot = look_rot(dir, vec3(0.0, 1.0, 0.0));

    uint base = id * 12;

    // populate matrix
    mm_buffer.data[base + 0 ] = vec4(rot[0].x, rot[1].x, rot[2].x, pos.x);
    mm_buffer.data[base + 1 ] = vec4(rot[0].y, rot[1].y, rot[2].y, pos.y);
    mm_buffer.data[base + 2 ] = vec4(rot[0].z, rot[1].z, rot[2].z, pos.z);

}


float random(vec3 st) {
    return fract(sin(dot(st.xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453123);
}


mat3 look_rot(vec3 forward, vec3 up){
    vec3 z = normalize(forward);
    vec3 x = normalize(cross(up, z));
    vec3 y = cross(z, x);
    return mat3(x, y, z);
}