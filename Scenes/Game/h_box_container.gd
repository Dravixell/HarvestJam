extends HBoxContainer

@export var player: Player

@export_group("Look")
@export var full_color: Color = Color.WHITE
@export var empty_color: Color = Color(0.45, 0.45, 0.45, 0.35)
@export var hit_color: Color = Color(1.0, 0.3, 0.3)

@export_group("Animation")
@export var intro_stagger: float = 0.12
@export var pop_scale: float = 1.7
@export var lose_time: float = 0.45
@export var low_life_pulse: bool = true
@export var pulse_scale: float = 1.2

var _last := 0
var _tweens: Dictionary = {}
var _pulse_tween: Tween
var _pulse_icon: Control


func _ready() -> void:
	if player == null:
		push_warning("lives display: player is not assigned.")
		return
	_last = player.lives
	player.lives_changed.connect(_update)
	_intro()




func _intro() -> void:
	
	await get_tree().process_frame
	for i in get_child_count():
		var icon := _icon(i)
		if icon == null:
			continue
		_center_pivot(icon)
		if i < _last:
			icon.modulate = full_color
			icon.scale = Vector2.ZERO
			var t := _new_tween(icon)
			t.tween_interval(i * intro_stagger)
			t.tween_property(icon, "scale", Vector2.ONE, 0.35) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			icon.modulate = empty_color
			icon.scale = Vector2.ONE
	_start_pulse()




func _update(current: int) -> void:
	_stop_pulse()
	if current < _last:
		for i in range(current, mini(_last, get_child_count())):
			_lose(i)
	elif current > _last:
		for i in range(_last, mini(current, get_child_count())):
			_gain(i)
	_last = current
	_start_pulse()
	
	

func _lose(i: int) -> void:
	var icon := _icon(i)
	if icon == null:
		return
	_center_pivot(icon)
	var t := _new_tween(icon)
	t.set_parallel(true)
	
	
	
	t.tween_property(icon, "scale", Vector2.ONE * pop_scale, 0.08) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(icon, "modulate", hit_color, 0.08)
	t.tween_property(icon, "rotation_degrees", randf_range(-35.0, 35.0), 0.08)
	
	
	t.chain().tween_property(icon, "scale", Vector2.ONE, lose_time) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.tween_property(icon, "modulate", empty_color, lose_time)
	t.tween_property(icon, "rotation_degrees", 0.0, lose_time)


func _gain(i: int) -> void:
	var icon := _icon(i)
	if icon == null:
		return
	_center_pivot(icon)
	icon.scale = Vector2.ONE * 0.3
	var t := _new_tween(icon)
	t.set_parallel(true)
	t.tween_property(icon, "scale", Vector2.ONE, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(icon, "modulate", full_color, 0.2)
	



func _start_pulse() -> void:
	if not low_life_pulse or _last != 1:
		return
	var icon := _icon(0)
	if icon == null:
		return
	_center_pivot(icon)
	_pulse_icon = icon
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(icon, "scale", Vector2.ONE * pulse_scale, 0.35) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse_tween.tween_property(icon, "scale", Vector2.ONE, 0.35) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	

func _stop_pulse() -> void:
	if _pulse_tween and _pulse_tween.is_valid():
		_pulse_tween.kill()
	if is_instance_valid(_pulse_icon):
		_pulse_icon.scale = Vector2.ONE
	_pulse_icon = null
	



func _icon(i: int) -> Control:
	return get_child(i) as Control if i >= 0 and i < get_child_count() else null


func _center_pivot(icon: Control) -> void:
	icon.pivot_offset = icon.size / 2.0



func _new_tween(icon: Control) -> Tween:
	if _tweens.has(icon) and _tweens[icon] and _tweens[icon].is_valid():
		_tweens[icon].kill()
	var t := create_tween()
	_tweens[icon] = t
	return t
	
