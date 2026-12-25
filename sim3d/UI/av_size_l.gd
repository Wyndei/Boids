extends Label


func _on_a_size_value_changed(value: float) -> void:
	text = str(int(value))
