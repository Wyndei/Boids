#[compute]
#version 450




layout(local_size_x = 512, local_size_y = 1, local_size_z = 1) in;


struct BoidData {
    vec4 pos;
    vec4 vel;
    vec4 data;
    vec3 a; // padding
    float cell_id; 
};

layout(set = 0, binding = 1, std430) readonly buffer InputDataBuffer {
    BoidData data[];
} in_buffer;

struct CellData {
    uint count;
    uint offset;
};

layout(set = 0, binding = 4, std430) buffer CellCounts { // holds the amount of boids in each cell
    CellData data[]; // size = cell_width^3
} cell_counts;

layout(set = 0, binding = 5, std430) writeonly buffer CellIndices { // holds ALL boid indices using CellCounts to offset to cell
    uint indices[]; // size = boid count
} cell_indices;



void main(){

    uint id = gl_GlobalInvocationID.x;
    if (id >= in_buffer.data.length()) return; // Guard against out of bounds

    uint cell_id = uint(in_buffer.data[id].cell_id);

    uint local_offset = atomicAdd(cell_counts.data[cell_id].count, 1u);          
    uint final_id = cell_counts.data[cell_id].offset + local_offset;

    cell_indices.indices[final_id] = id; // set position in array to boid id
}
