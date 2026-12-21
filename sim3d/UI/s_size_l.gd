extends Label


func _on_s_size_value_changed(value: float) -> void:
	text = str(int(value))
