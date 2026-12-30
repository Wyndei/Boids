extends CharacterBody3D
class_name SealController

@export var cam_pivot: Node3D
@export var cam_arm_pivot: Node3D
@export var cam_arm: SpringArm3D 
@export var cam_offset: Node3D 
@export var camera: Camera3D

@export_category("Movement")
@export var cruise_speed : float = 7.0
@export var burst_speed : float = 15.0
@export var cruise_accel : float = 0.5
@export var burst_accel : float = 1.0
var speed : float = 0.0
var bursting : bool = false

@export var turn_rate : float = 2.5
@export var max_turn_angle : float = 5.0 * PI / 16.0
@export var slow_rate : float = 2.0

@export_category("Camera")
@export var camera_rotate_speed : float = 0.1
@export var mouse_sensitivity : float = 0.01
@export var controller_sensitivity : float = 5.0
var mouse_visible : bool = false

@export_category("Zoom")

@export var mouse_zoom_step = 2.0
@export var keyboard_zoom_step = 1.0
@export var controller_zoom_step = 1.0

@export var zoom_speed : float = 5.0
@export var zoom_amount : float = 6.0
@export var zoom_bounds : Vector2 = Vector2(1.0,15.0)


@export_category("Procedural Animation")

@export var seal_chain : SealChain

func _unhandled_input(event: InputEvent) -> void:
	if Input.is_action_just_pressed("Quit"):
		get_tree().quit()
	
	if Input.is_action_just_released("ScrollUp"):
		zoom(-1, mouse_zoom_step)
	if Input.is_action_just_released("ScrollDown"):
		zoom(1, mouse_zoom_step)
	
	if event is not InputEventMouseMotion or mouse_visible:
		return
	
	
	cam_pivot.rotate_y(deg_to_rad(-event.relative.x*mouse_sensitivity))
	cam_arm_pivot.rotate_x(deg_to_rad(-event.relative.y*mouse_sensitivity))
	
	cam_arm_pivot.rotation.x = clamp(cam_arm_pivot.rotation.x,-PI/2.0,PI/2.0)


func zoom(amount : int = 0, step : float = 1.0):
	zoom_amount += amount * step
	zoom_amount = clamp(zoom_amount,zoom_bounds.x,zoom_bounds.y) 


func _process(delta):
	if Input.is_action_just_pressed("ShowMouse"):
		mouse_visible = !mouse_visible
	
	if !mouse_visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	cam_arm.spring_length = lerpf(cam_arm.spring_length, zoom_amount, zoom_speed * delta)
	camera.fov = lerp(camera.fov, lerp(60, 50, zoom_amount/zoom_bounds.y), zoom_speed * delta)
	

var dir : Vector3 = Vector3.FORWARD
var wish_dir : Vector3 = Vector3.ZERO
func _physics_process(delta: float) -> void:
	#print(dir)
	
	
	var curr_speed : float = cruise_speed
	var curr_accel : float = cruise_accel
	if bursting:
		curr_speed = burst_speed
		curr_accel = burst_accel
	
	var input_dir := Input.get_vector("Left", "Right", "Forward", "Back")
	var cam_basis := camera.global_transform.basis
	wish_dir = (cam_basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	if wish_dir != Vector3.ZERO:
		dir = dir.slerp(wish_dir, clampf(turn_rate * delta, 0.0, 1.0)).normalized()
				
		speed = lerp(speed, curr_speed, clampf(curr_accel * delta, 0.0, 1.0))
		
	else:
		speed = lerp(speed, 0.0, clampf(slow_rate * delta, 0.0, 1.0))
		
		if velocity.length_squared() < 0.01:
			velocity = Vector3.ZERO
	
	if dir:
		velocity = dir * speed
	
	
	if Input.is_action_pressed("Run") and input_dir:
		bursting = true
	if !input_dir:
		bursting = false
	
	move_and_slide()
	
	if dir:
		seal_chain.set_torso_target(dir)
	
	seal_chain.set_vel(velocity)
