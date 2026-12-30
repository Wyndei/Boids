extends Node3D

@export var cam_pivot : Node3D

@export var look_neck : LookAtModifier3D
@export var look_head : LookAtModifier3D


#func _process(_delta: float) -> void:
	#if abs(cam_pivot.rotation.y) < PI / 2.0:
		#look_neck.target_node = self.get_path()
		#look_head.target_node = self.get_path()
		#return
	#
	#if look_neck.target_node == self.get_path():
		#look_neck.target_node = ^""
	#if look_head.target_node == self.get_path():
		#look_head.target_node = ^""
	#
