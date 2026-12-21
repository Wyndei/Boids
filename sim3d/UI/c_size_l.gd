extends Label


func _on_c_size_value_changed(value: float) -> void:
	text = str(int(value))
