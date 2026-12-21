extends Label


func _on_s_str_value_changed(value: float) -> void:
	text = str(int(value))
