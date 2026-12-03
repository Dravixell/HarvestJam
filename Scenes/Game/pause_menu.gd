extends CanvasLayer



var _level: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_level = get_parent()
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if get_tree().paused:
		_resume()
	elif _can_pause():
		_pause()



func _can_pause() -> bool:
	if _level == null:
		return true
	if _level.get("won") == true or _level.get("dead") == true:
		return false
	return true


func _pause() -> void:
	get_tree().paused = true
	show()


func _resume() -> void:
	get_tree().paused = false
	hide()



func _exit_tree() -> void:
	get_tree().paused = false
