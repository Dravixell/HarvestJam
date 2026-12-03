extends Node2D

var follow_strength: float = 0.03
var smoothness: float = 3.0
var start_position: Vector2

var button_follow_strength: float = 0.015
var button_smoothness: float = 2.0
var button_start_position: Vector2

@onready var starts_button: Control = %startsButton
@onready var click: AudioStreamPlayer = $click
@onready var hover: AudioStreamPlayer = $hover



var tween: Tween
var original_scale: Vector2


func _ready() -> void:
	start_position = position
	button_start_position = starts_button.position
	
	original_scale = starts_button.scale
	starts_button.pivot_offset = starts_button.size / 2
	

func _process(delta: float) -> void:
	var mouse_offset = get_viewport().get_mouse_position() - get_viewport_rect().size / 2
	
	var target_position = start_position + mouse_offset * follow_strength
	position = position.lerp(target_position, smoothness * delta)
	
	var button_target = button_start_position + mouse_offset * button_follow_strength
	
	starts_button.position = starts_button.position.lerp(
		button_target,
		button_smoothness * delta
	)
	

func _on_texture_button_mouse_entered() -> void:
	if tween:
		tween.kill()
	
	click.play()
	
	tween = create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	
	tween.tween_property(starts_button, "scale", original_scale * 1.12, 0.2)


func _on_texture_button_mouse_exited() -> void:
	if tween:
		tween.kill()
	
	tween = create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	
	tween.tween_property(starts_button, "scale", original_scale, 0.2)


func _on_texture_button_pressed() -> void:
	SceneTransition.go_to("res://Scenes/dialogue/diagloue_system.tscn")
	hover.play()
