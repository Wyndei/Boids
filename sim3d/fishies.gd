
extends MultiMeshInstance3D
class_name BoidsMM

@export var paused : bool = false

@export var count : int = 100
@export var world_size : int = 200
@export var cell_width : int = 20

@export var frame_skip : int = 0
var curr_frame : int = 0


@export_range(0.0,100.0) var separation_dist : float = 2.0
@export_range(0.0,100.0) var alignment_dist : float = 4.0
@export_range(0.0,100.0)  var cohesion_dist : float = 16.0

@export_range(0.0,10.0) var separation_strength : float = 1.0
@export_range(0.0,10.0) var alignment_strength : float = 0.1
@export_range(0.0,10.0)  var cohesion_strength : float = 0.05

@export_range(0.0,100.0)  var avoid_dist : float = 20.0

@export var world_follow : Node3D
@export var avoid_list : Array[Node3D] 

@export var mesh : Mesh

var running : bool = false


func _ready() -> void:
	init_boids()


func init_boids():
	
	time_usec = Time.get_ticks_usec()
	
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.instance_count = count
	multimesh.mesh = mesh
	
	
	for i in range(count):
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	
	custom_aabb = AABB(Vector3(-500,-500,-500), Vector3(1000,1000,1000))
	
	
	rd = RenderingServer.get_rendering_device()
	
	var texture_format := RDTextureFormat.new()
	texture_format.width = 1028
	texture_format.height = 1028
	texture_format.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	texture_format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | 
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT |
		RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT |
		RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT |
		RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)
	
	
	var vectors : PackedVector4Array
	
	for n in count: #array of random position
		@warning_ignore("integer_division")
		positions.append(Vector3(randi_range(-world_size/2,world_size/2), \
								 randi_range(-world_size/2,world_size/2), \
								 randi_range(-world_size/2,world_size/2)))
		velocities.append(Vector3(randf_range(-1.0,1.0), randf_range(-1.0,1.0), randf_range(-1.0,1.0)))
		
		
		var type : int = randi_range(0,1)
		type = 0
		
		var size : float = 1.0
		var speed : float = 1.0
		var scalar : Vector3 = Vector3(1.0, 1.0, 1.0) # separation alignment cohesion
		
		if type == 0: # tuna
			size =  (((pow((randf()-0.5) * 2.0, 10.0) + 1.0)/2.0) * 3.0) + 1.0
			speed = randf_range(1.0, 2.0)
			scalar = Vector3(1.0, 1.0, 1.0)
		
		if type == 1: # tang
			size =  (((pow((randf()-0.5) * 2.0, 10.0) + 1.0)/2.0) * 3.0) + 1.0
			speed = randf_range(0.25, 0.5)
			scalar = Vector3(0.25, 0.25, 0.25)
		
		vectors.append(Vector4(positions[n].x,positions[n].y,positions[n].z, 0.0))
		vectors.append(Vector4(velocities[n].x,velocities[n].y,velocities[n].z, 0.0))
		vectors.append(Vector4(size, speed, 0.0, type)) # animation offset in z
		vectors.append(Vector4(scalar.x, scalar.y, scalar.z, 0.0)) # cell id in w
	
	data = vectors.to_byte_array()
	
	data_rid_a = rd.storage_buffer_create(data.size(), data)
	data_rid_b = rd.storage_buffer_create(data.size(), data)
	
	
	# multimesh data
	var stride : int = 16
	var init_data := PackedFloat32Array()
	init_data.resize(count * stride)
	multimesh.buffer = init_data
	
	mm_buffer_rid = RenderingServer.multimesh_get_buffer_rd_rid(multimesh.get_rid())
	
	var mm_uniform = RDUniform.new()
	mm_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	mm_uniform.binding = 0 
	mm_uniform.add_id(mm_buffer_rid)
	
	
	# avoidance
	var avoid_pos : PackedVector4Array
	
	for n in avoid_list:
		avoid_pos.append(Vector4(n.global_position.x, n.global_position.y, n.global_position.z, 0.0))
		
	avoid_data = avoid_pos.to_byte_array()
	avoid_rid = rd.storage_buffer_create(avoid_data.size(), avoid_data)
	
	var avoid_uniform : RDUniform = RDUniform.new()
	avoid_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	avoid_uniform.binding = 3
	avoid_uniform.add_id(avoid_rid)
	
	## partitioning
	
	var cell_count : PackedInt32Array
	cell_count.resize((cell_width * cell_width * cell_width) * 2)
	cell_count_data = cell_count.to_byte_array()
	cell_counts_rid = rd.storage_buffer_create(cell_count_data.size(), cell_count_data)
	
	var cell_counts_uniform: RDUniform = RDUniform.new()
	cell_counts_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	cell_counts_uniform.binding = 4
	cell_counts_uniform.add_id(cell_counts_rid)
	
	var ids_count : PackedInt32Array
	ids_count.resize(count)
	cell_ids_data = ids_count.to_byte_array()
	cell_ids_rid = rd.storage_buffer_create(cell_ids_data.size(), cell_ids_data)
	
	var cell_ids_uniform : RDUniform = RDUniform.new()
	cell_ids_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	cell_ids_uniform.binding = 5
	cell_ids_uniform.add_id(cell_ids_rid)
	
	
	# logic
	var logic := load("res://sim3d/compute/boid_logic_3d.glsl")
	var logic_spirv: RDShaderSPIRV = logic.get_spirv()
	logic_shader = rd.shader_create_from_spirv(logic_spirv)
	logic_pipeline = rd.compute_pipeline_create(logic_shader)
	
	# partition
	var part_count := load("res://sim3d/compute/count.glsl")
	var count_spirv: RDShaderSPIRV = part_count.get_spirv()
	count_shader = rd.shader_create_from_spirv(count_spirv)
	count_pipeline = rd.compute_pipeline_create(count_shader)
	
	var part_offset := load("res://sim3d/compute/offset.glsl")
	var offset_spirv: RDShaderSPIRV = part_offset.get_spirv()
	offset_shader = rd.shader_create_from_spirv(offset_spirv)
	offset_pipeline = rd.compute_pipeline_create(offset_shader)
	
	var part_ids := load("res://sim3d/compute/ids.glsl")
	var ids_spirv: RDShaderSPIRV = part_ids.get_spirv()
	ids_shader = rd.shader_create_from_spirv(ids_spirv)
	ids_pipeline = rd.compute_pipeline_create(ids_shader)
	
	# ping-pong uniforms
	var uniform_in_a : RDUniform = RDUniform.new()
	uniform_in_a.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform_in_a.binding = 1
	uniform_in_a.add_id(data_rid_a)
	
	var uniform_out_b : RDUniform = RDUniform.new()
	uniform_out_b.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform_out_b.binding = 2
	uniform_out_b.add_id(data_rid_b)
	
	logic_set_ping = rd.uniform_set_create([mm_uniform, 
											uniform_in_a, 
											uniform_out_b, 
											avoid_uniform,
											cell_counts_uniform,
											cell_ids_uniform
											], logic_shader, 0)
	
	count_set_ping = rd.uniform_set_create([uniform_in_a,
											cell_counts_uniform,
											cell_ids_uniform
											], count_shader, 0)
	offset_set_ping = rd.uniform_set_create([uniform_in_a,
											cell_counts_uniform,
											cell_ids_uniform
											], offset_shader, 0)
	ids_set_ping = rd.uniform_set_create([uniform_in_a,
											cell_counts_uniform,
											cell_ids_uniform
											], ids_shader, 0)
											
	
	var uniform_in_b : RDUniform = RDUniform.new()
	uniform_in_b.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform_in_b.binding = 1
	uniform_in_b.add_id(data_rid_b)
	
	var uniform_out_a : RDUniform = RDUniform.new()
	uniform_out_a.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform_out_a.binding = 2
	uniform_out_a.add_id(data_rid_a)
	
	logic_set_pong = rd.uniform_set_create([mm_uniform, 
											uniform_in_b, 
											uniform_out_a, 
											avoid_uniform,
											cell_counts_uniform,
											cell_ids_uniform
											], logic_shader, 0)
	
	count_set_pong = rd.uniform_set_create([uniform_in_b,
											cell_counts_uniform,
											cell_ids_uniform
											], count_shader, 0)
	offset_set_pong = rd.uniform_set_create([uniform_in_b,
											cell_counts_uniform,
											cell_ids_uniform
											], offset_shader, 0)
	ids_set_pong = rd.uniform_set_create([uniform_in_b,
											cell_counts_uniform,
											cell_ids_uniform
											], ids_shader, 0)
	running = true


func _physics_process(_delta: float) -> void:
	var aabb_pos = world_follow.global_position + Vector3(-500,-500,-500)
	custom_aabb = AABB(aabb_pos, Vector3(1000,1000,1000))
	
	if !running or paused:
		return
	
	
	#print(curr_frame)
	curr_frame = clamp(curr_frame, 0, frame_skip)
	if frame_skip != curr_frame:
		curr_frame += 1
		return
	curr_frame = 0
	
	var current_state : bool = ping_state
	ping_state = !ping_state
	
	
	RenderingServer.call_on_render_thread(func(): dispatch(current_state),)


# render thread 


var positions : Array[Vector3]
var velocities : Array[Vector3]

var rd: RenderingDevice

var logic_shader : RID
var logic_pipeline : RID

var count_shader : RID
var count_pipeline : RID
var offset_shader : RID
var offset_pipeline : RID
var ids_shader : RID
var ids_pipeline : RID

var mm_buffer_rid: RID
var data_rid_a : RID
var data_rid_b : RID
var avoid_rid : RID
var cell_counts_rid : RID
var cell_ids_rid : RID

var ping_state: bool = false

var data : PackedByteArray
var avoid_data : PackedByteArray
var cell_count_data : PackedByteArray
var cell_ids_data : PackedByteArray


var logic_set_ping : RID
var logic_set_pong : RID

var count_set_ping : RID
var count_set_pong : RID
var offset_set_ping : RID
var offset_set_pong : RID
var ids_set_ping : RID
var ids_set_pong : RID

var time_usec: int = 0


func dispatch(current_state : bool):
	
	# avoidance
	var avoid_pos : PackedVector4Array
	for n in avoid_list:
		avoid_pos.append(Vector4(n.global_position.x, n.global_position.y, n.global_position.z, 0.0))
		#print(Vector4(n.global_position.x, n.global_position.y, n.global_position.z, 0.0))
		
	avoid_data = avoid_pos.to_byte_array()
	rd.buffer_update(avoid_rid, 0, avoid_data.size(), avoid_data)
	rd.buffer_clear(cell_counts_rid, 0, cell_count_data.size()) # reset cell counts to 0 before dispach
	
	# push constants
	var delta : float = (Time.get_ticks_usec() - time_usec) / 1_000_000.0
	var push_constant: PackedFloat32Array = ([
		separation_strength,
		alignment_strength,
		cohesion_strength,
		delta,
		
		separation_dist,
		alignment_dist,
		cohesion_dist,
		world_size,
		
		world_follow.global_position.x, 
		world_follow.global_position.y, 
		world_follow.global_position.z,
		avoid_dist
	])
	time_usec = Time.get_ticks_usec() 
	
	var active_logic_set : RID = logic_set_ping if not current_state else logic_set_pong
	var active_count_set : RID = count_set_ping if not current_state else count_set_pong
	var active_offset_set : RID = offset_set_ping if not current_state else offset_set_pong
	var active_ids_set : RID = ids_set_ping if not current_state else ids_set_pong
	
	var compute_list := rd.compute_list_begin()
	#partition cells first
	rd.compute_list_bind_compute_pipeline(compute_list, count_pipeline)
	rd.compute_list_bind_uniform_set(compute_list, active_count_set, 0)
	rd.compute_list_dispatch(compute_list, 512,1,1)
	
	rd.compute_list_add_barrier(compute_list)
	
	rd.compute_list_bind_compute_pipeline(compute_list, offset_pipeline)
	rd.compute_list_bind_uniform_set(compute_list, active_offset_set, 0)
	rd.compute_list_dispatch(compute_list, 512,1,1)
	
	rd.compute_list_add_barrier(compute_list)
	
	rd.compute_list_bind_compute_pipeline(compute_list, ids_pipeline)
	rd.compute_list_bind_uniform_set(compute_list, active_ids_set, 0)
	rd.compute_list_dispatch(compute_list, 512,1,1)
	
	rd.compute_list_add_barrier(compute_list)
	
	# then move
	rd.compute_list_bind_compute_pipeline(compute_list, logic_pipeline)
	rd.compute_list_bind_uniform_set(compute_list, active_logic_set, 0)
	rd.compute_list_set_push_constant(compute_list, push_constant.to_byte_array(), push_constant.size() * 4)
	rd.compute_list_dispatch(compute_list, 512,1,1)
	
	rd.compute_list_end()
	
