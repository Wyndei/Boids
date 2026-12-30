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
    vec3 scalar;
    float cell_id; 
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

struct CellData {
    uint count;
    uint offset;
};

layout(set = 0, binding = 4, std430) readonly buffer CellCounts { // holds the amount of boids in each cell
    CellData data[]; // size = cell_width^3
} cell_counts;

layout(set = 0, binding = 5, std430) readonly buffer CellIndices { // holds ALL boid indices using CellCounts to offset to cell
    uint indices[]; // size = boid count
} cell_indices;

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
    float interact_dist;
} params;


void move_boids();
mat3 look_rot(vec3 forward, vec3 up);
vec3 clamp_pitch(vec3 vel, float max_pitch_rad);

uint[27] get_adjacent_cells(uint cell_id);

const float PI = 3.1415926535897932384626433832795;

const uint cell_width = 20; // table is cell_width * cell_width * cell_width

void main(){ 
    move_boids();
}

void move_boids() {

    uint id = gl_GlobalInvocationID.x;
    if (id >= in_buffer.data.length()) return; // Guard against out of bounds
    
    vec3 pos = in_buffer.data[id].pos.xyz;

    // world offset
    float half_size = params.world_size * 0.5;
    vec3 offset = pos - params.world_center;
    offset = mod(offset + half_size, params.world_size) - half_size; 

    pos = params.world_center + offset;


    // spatial hashing
    uint cell_size = uint(ceil(uint(params.world_size) / cell_width));
    uint cell_count = cell_width * cell_width * cell_width;

    vec3 min_bounds = params.world_center - vec3(params.world_size * 0.5);
    vec3 local_pos = pos - min_bounds;

    ivec3 cell_coord = ivec3(floor(local_pos / cell_size));
    cell_coord = clamp(cell_coord, ivec3(0), ivec3(cell_width-1));


    vec4 data = in_buffer.data[id].data.xyzw; 
    uint fish_type = uint(in_buffer.data[id].data.w);
    vec3 scalar = in_buffer.data[id].scalar.xyz;

    // movement
    vec3 vel = in_buffer.data[id].vel.xyz;
    vec3 prev_vel = vel;
    vec3 new_vel = vec3(0.0);

    int alignment_neighbors = 0;
    int cohesion_neighbors = 0;
    vec3 total_vel = vec3(0.0);
    vec3 total_pos = vec3(0.0);

    uint cell_id = uint(in_buffer.data[id].cell_id);
    uint[27] adj = get_adjacent_cells(cell_id);

    uint test = 0;

    for (uint i = 0; i < adj.length(); i++){ // iterate through adjacent cells
        uint curr_id = adj[i];  
        if (curr_id >= cell_count) {continue;} // continue if cell is out of bounds

        CellData cell_data = cell_counts.data[curr_id]; // count, offset


        uint boids_checked = 0;
        for (uint j = 0; j < cell_data.count; j++) { // iterate through boids in cell
            uint other_id = cell_indices.indices[cell_data.offset + j];
            
            if (boids_checked > 6){break;}
            if (other_id == 0){test = 1;}
            
            vec3 other_pos = in_buffer.data[other_id].pos.xyz;

            vec3 other_offset = other_pos - params.world_center;
            other_offset = mod(other_offset + half_size, params.world_size) - half_size; 

            other_pos = params.world_center + other_offset;

            vec3 other_vel = in_buffer.data[other_id].vel.xyz;

            vec3 diff = pos - other_pos;

            if (diff == vec3(0.0)) {continue;}

            float dist = length(diff);

            
            uint other_fish_type = uint(in_buffer.data[other_id].data.w);
            float separation_dist = params.separation_dist * scalar.x;

            

            if (fish_type != other_fish_type){separation_dist *= 2.0;}

            if (dist < separation_dist && dist > 0.001) { // separation
                vec3 direction = normalize(diff);
                new_vel += (direction * ((separation_dist) / dist));
            }

            
            if (fish_type != other_fish_type){continue;}

            if (dist < params.alignment_dist * scalar.y && dist > 0.001) { // alignment
                total_vel += other_vel;
                alignment_neighbors++;
            }
            if (dist < params.cohesion_dist * scalar.z && dist > 0.001) { // cohesion
                total_pos += other_pos;
                cohesion_neighbors++;
            }

            boids_checked++;
        }
    }

    if (id == 0){test = 2;}

    // avoidance
    for (uint i = 0; i < avoid.positions.length(); i++){

        vec3 other_pos = avoid.positions[i].xyz;

        vec3 other_offset = other_pos - params.world_center;
        other_offset = mod(other_offset + half_size, params.world_size) - half_size; 

        other_offset = params.world_center + other_offset;

        vec3 diff = pos - other_pos;
        if (diff == vec3(0.0)) {
            continue; 
        }

        float dist = length(diff);

        if (dist < params.interact_dist && dist > 0.001) { // avoidance
            vec3 direction = normalize(diff);
            new_vel += (direction * ((params.interact_dist * 2.0) / dist)) * 10.0;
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

    vel = clamp_pitch(vel, 7*PI/16);

    vel *= 0.6; // damping

    if (length(vel) < 10.0) { // speed cap
        vel = normalize(vel) * 10.0;
    }

    // move
    pos += vel * params.delta * 2.0 * data.y;  
    
    offset = pos - params.world_center;
    offset = mod(offset + half_size, params.world_size) - half_size; 

    pos = params.world_center + offset;


    local_pos = pos - min_bounds;
    ivec3 c = clamp(ivec3(floor(local_pos / float(cell_size))), ivec3(0), ivec3(int(cell_width) - 1));
    uint new_cell_id = uint(c.x + c.y * int(cell_width) + c.z * int(cell_width * cell_width));

    // pass to boid out buffer
    float anim_offset = mod(data.z + (params.delta * length(clamp(vel - prev_vel,0.0, 10.0)) + (length(vel) * 0.0001)), 100.0); // animation offset for the shader speeds up by accel
    out_buffer.data[id] = BoidData(vec4(pos, 0.0), vec4(vel, 0.0), vec4(data.x, data.y, anim_offset, float(fish_type)), scalar, new_cell_id);


    // send to multimesh
    vec3 dir = length(vel) > 0.0001 ? normalize(vel) : vec3(0.0, 0.0, -1.0);
    mat3 rot = look_rot(dir, vec3(0.0, 1.0, 0.0));

    uint base = id * 4;

    // populate mm transform matrix + custom data
    mm_buffer.data[base + 0] = vec4(rot[0].x, rot[1].x, rot[2].x, pos.x);
    mm_buffer.data[base + 1] = vec4(rot[0].y, rot[1].y, rot[2].y, pos.y);
    mm_buffer.data[base + 2] = vec4(rot[0].z, rot[1].z, rot[2].z, pos.z);
    mm_buffer.data[base + 3] = vec4(test, data.x, float(fish_type), anim_offset); // custom data
    // (test (int), size, fish_type, anim_offset)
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

vec3 clamp_pitch(vec3 vel, float max_pitch_rad) {
    float horiz_speed = length(vel.xz);
    
    if (horiz_speed < 0.0001) {
        return vec3(0.0, 0.0, 1.0) * length(vel);
    }

    float max_y = horiz_speed * tan(max_pitch_rad);
    
    if (abs(vel.y) > max_y) {
        float speed = length(vel);
        vel.y = sign(vel.y) * max_y;
        vel = normalize(vel) * speed;
    }
    
    return vel;
}

uint[27] get_adjacent_cells(uint cell_id){
    uint[27] adjacent; 

    ivec3 base_coord = ivec3(
        int(cell_id % cell_width),
        int((cell_id / cell_width) % cell_width),
        int(cell_id / (cell_width * cell_width))
    );

    int idx = 0;
    for (int dz = -1; dz <= 1; dz++) {
        for (int dy = -1; dy <= 1; dy++) {
            for (int dx = -1; dx <= 1; dx++) {
                ivec3 n_coord = (base_coord + ivec3(dx, dy, dz) + int(cell_width)) % int(cell_width);
                adjacent[idx++] = uint(n_coord.x + n_coord.y * int(cell_width) + n_coord.z * int(cell_width * cell_width));
            }
        }
    }

    return adjacent;
}