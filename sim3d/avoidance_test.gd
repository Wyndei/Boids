extends MeshInstance3D

@export var speed : float = 20.0

func _physics_process(delta: float) -> void:
	global_position.z -= delta * speed
