extends Control

func _on_timer_timeout() -> void:
	SceneTransition.go_to("res://Scenes/mainMenu/main_menu.tscn")
