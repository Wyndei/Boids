extends Label


func _on_a_str_value_changed(value: float) -> void:
	text = str(int(value))
