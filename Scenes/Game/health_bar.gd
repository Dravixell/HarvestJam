extends TextureProgressBar

@export var current_boss: Node

@export_group("Smooth")
@export var drain_time: float = 0.35

@export_group("Hit Feedback")
@export var shake_strength: float = 6.0
@export var shake_time: float = 0.25
@export var flash_color: Color = Color(1.8, 1.8, 1.8)
@export var flash_time: float = 0.2

var _value_tween: Tween
var _shake_tween: Tween
var _flash_tween: Tween
var _base_position: Vector2


func _ready() -> void:
	_base_position = position
	if current_boss == null:
		current_boss = _find_boss()
	if current_boss == null:
		push_warning("health bar: no boss found. Add the boss to the group 'boss'.")
		return
	max_value = current_boss.max_health
	value = max_value
	current_boss.health_changed.connect(_on_boss_health_changed)
	

func _find_boss() -> Node:
	var b := get_tree().get_first_node_in_group("boss")
	if b:
		return b
	var level := get_tree().current_scene
	if level:
		for child in level.get_children():
			if child.has_signal("health_changed"):
				return child
	return null
	

func _on_boss_health_changed(current: int, maximum: int) -> void:
	max_value = maximum
	var lost := current < value
	
	
	if _value_tween and _value_tween.is_valid():
		_value_tween.kill()
	_value_tween = create_tween()
	_value_tween.tween_property(self, "value", float(current), drain_time) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	
	if lost:
		_flash()
		_shake()


func _flash() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	self_modulate = flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "self_modulate", Color.WHITE, flash_time)


func _shake() -> void:
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	position = _base_position
	_shake_tween = create_tween()
	var steps := 5
	for i in steps:
		var fade := 1.0 - float(i) / steps
		var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake_strength * fade
		_shake_tween.tween_property(self, "position", _base_position + offset, shake_time / steps)
	_shake_tween.tween_property(self, "position", _base_position, 0.03)
