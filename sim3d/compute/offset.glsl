#[compute]
#version 450




layout(local_size_x = 1, local_size_y = 1, local_size_z = 1) in;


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

uint get_cell_offset(uint cell_id);


const uint cell_width = 20; // table is cell_width * cell_width * cell_width


void main(){
    if (gl_GlobalInvocationID.x != 0u) return;

    uint running_offset = 0u;
    uint total_cells = cell_width * cell_width * cell_width;

    for (uint i = 0u; i < total_cells; i++) {
        uint current_count = cell_counts.data[i].count;
        cell_counts.data[i].offset = running_offset;
        cell_counts.data[i].count = 0u; // Reset to 0 for ids pass
        running_offset += current_count;
    }
}

uint get_cell_offset(uint cell_id){
    uint cell_index = 0;
    for (uint i = 0; i < cell_id; i++){ // sum all cells up until target cell
        cell_index += cell_counts.data[i].count;
    }

    return cell_index;
}