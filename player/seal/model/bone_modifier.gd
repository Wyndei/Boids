@tool
extends SkeletonModifier3D
class_name SealChain

@export_tool_button("RESET") var reset = reset_chain 
@export var bones_ready : bool = false

@export var head_bone : int
@export var neck_bone : int
@export var torso_bone : int

@export var turn_speed : float = 5.0
@export var chain_speed : float = 5.0

@export var skeleton : Skeleton3D
@export var root_bone : int

@export var chain : Array[int]


var velocity : float = 0.0
@export var global_rots_buffer : Array[Quaternion]

@export var look_at_node : Node3D

var torso_target : Vector3 = Vector3.ZERO
var torso_rot : Basis = Basis.IDENTITY

func _ready():
	init_chain()


func init_chain():
	chain.clear()
	global_rots_buffer.clear()
	
	root_bone = skeleton.find_bone("Root")
	
	
	var curr_bone : int = root_bone
	while !skeleton.get_bone_children(curr_bone).is_empty():
		
		curr_bone = skeleton.get_bone_children(curr_bone)[0]
		chain.append(curr_bone)
		global_rots_buffer.append(skeleton.get_bone_global_pose(curr_bone).basis.get_rotation_quaternion().normalized())
	
	bones_ready = true


func reset_chain():
	skeleton.set_bone_pose(root_bone, skeleton.get_bone_rest(root_bone))
	
	for b in chain:
		skeleton.set_bone_pose(b, skeleton.get_bone_rest(b))


func _process_modification() -> void:
	if !bones_ready:
		return
	
	var delta: float = get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
	
	# torso
	rotate_torso(delta)
	tail_chain(delta)


func set_torso_target(new_dir : Vector3):
	torso_target = new_dir

func set_vel(new_vel : Vector3):
	velocity = new_vel.length()

func rotate_torso(delta : float):
	var curr_pose : Transform3D = skeleton.get_bone_global_pose(torso_bone)
	var curr_scale: Vector3 = curr_pose.basis.get_scale()
	
	if torso_rot == Basis.IDENTITY:
		torso_rot = curr_pose.basis.orthonormalized()
	
	var local_dir: Vector3 = (skeleton.global_basis.inverse() * torso_target).normalized()
	if local_dir.is_zero_approx():
		return
	
	var bone_rest  : Basis = skeleton.get_bone_global_rest(torso_bone).basis.orthonormalized()
	
	var look_basis : Basis = Basis.looking_at(local_dir, Vector3.UP)
	var target_rot : Basis = (look_basis * (bone_rest)).orthonormalized()
	torso_rot = torso_rot.slerp(target_rot, turn_speed * delta).orthonormalized()
	
	
	var new_basis : Basis = torso_rot.scaled(curr_scale)
	
	
	skeleton.set_bone_global_pose(torso_bone, Transform3D(new_basis, curr_pose.origin))


func tail_chain(delta : float):
	for i in chain.size():
		var b := chain[i]
		var p = skeleton.get_bone_parent(b)
		
		var p_pose: Transform3D = skeleton.get_bone_global_pose(p)
		var p_rot: Quaternion = p_pose.basis.get_rotation_quaternion().normalized()
		
		var curr_pose : Transform3D = skeleton.get_bone_global_pose(b)
		
		var parent_rest := skeleton.get_bone_global_rest(p).basis.get_rotation_quaternion().normalized()
		var bone_rest := skeleton.get_bone_global_rest(b).basis.get_rotation_quaternion().normalized()
		var rest_offset := (parent_rest.inverse() * bone_rest).normalized()
		
		var speed_damp := 1.0
		if i != 0:
			speed_damp = 1.0/i
		
		var target_rot := (p_rot * rest_offset).normalized()
		var new_rot := global_rots_buffer[i].slerp(target_rot, chain_speed * speed_damp * (velocity*0.25) * delta)
		global_rots_buffer[i] = new_rot
		
		var curr_scale: Vector3 = curr_pose.basis.get_scale()
		var new_basis: Basis = Basis(new_rot).scaled(curr_scale)
		
		skeleton.set_bone_global_pose(b, Transform3D(new_basis, curr_pose.origin))
