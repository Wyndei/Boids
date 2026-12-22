extends CanvasLayer
class_name FishUI

@export var boids : BoidsMM


func _unhandled_input(_event: InputEvent) -> void:
	if Input.is_action_just_pressed("Hide"):
		visible = !visible

func _on_s_size_value_changed(value: float) -> void:
	boids.separation_dist = value


func _on_s_str_value_changed(value: float) -> void:
	boids.separation_strength = value / 100.0


func _on_a_size_value_changed(value: float) -> void:
	boids.alignment_dist = value


func _on_a_str_value_changed(value: float) -> void:
	boids.alignment_strength = value / 100.0


func _on_c_size_value_changed(value: float) -> void:
	boids.cohesion_dist = value


func _on_c_str_value_changed(value: float) -> void:
	boids.cohesion_strength = value / 100.0


func _on_av_size_value_changed(value: float) -> void:
	boids.avoid_dist = value
