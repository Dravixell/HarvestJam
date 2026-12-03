extends HSlider

func _ready() -> void:
	min_value = 0
	max_value = 100
	step = 1
	value = 30

	_on_volume_changed(value)
	value_changed.connect(_on_volume_changed)


func _on_volume_changed(new_value: float) -> void:
	var volume = new_value / 100.0

	if volume <= 0.0:
		AudioServer.set_bus_mute(0, true)
	else:
		AudioServer.set_bus_mute(0, false)
		AudioServer.set_bus_volume_db(0, linear_to_db(volume))
