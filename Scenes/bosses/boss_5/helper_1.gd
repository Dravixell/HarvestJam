extends Area2D

@export var spiky_scene: PackedScene

@export_group("Animation Names")
@export var anim_calm: String = "normal"

@export_group("Effect Sprite (AnimatedSprite2D2)")
@export var effect_only_while_shooting: bool = false
@export var effect_animation: String = ""

@export_group("Arena (where the helper can fly)")
@export var area_min := Vector2(380, 230)
@export var area_max := Vector2(1100, 560)
@export var muzzle_offset := Vector2(0, 20)

@export_group("Phase 1: wandering")
@export var move_speed: float = 170.0
@export var pause_min: float = 0.3
@export var pause_max: float = 1.0
@export var shoot_interval := Vector2(2.8, 4.5)
@export var first_shot_delay: float = 2.0
@export var warning_time: float = 0.4
@export var spiky_speed: float = 300.0
@export var aim_at_player: bool = true
@export var aim_jitter_degrees: float = 5.0

@export_group("Phase 2: zigzag")
@export var zigzag_speed: float = 300.0
@export var start_direction: int = 1
@export var zigzag_y: float = -1.0
@export var zigzag_shot_interval: float = 0.45
@export var zigzag_spiky_speed: float = 620.0
@export var zigzag_angle_degrees: float = 14.0

@export_group("Look")
@export var bob_height: float = 3.0
@export var lean_degrees: float = 10.0

var _phase := 1
var _dead := false
var _warning := false
var _target := Vector2.ZERO
var _wait := 0.0
var _shoot_timer := 0.0
var _dir := 1.0
var _zig_y := 0.0
var _zig_flip := false
var _t := 0.0
var _seed := 0.0
var _base_scale := Vector2.ONE
var _sprite: AnimatedSprite2D
var _effect: AnimatedSprite2D


func _ready() -> void:
	monitoring = false
	monitorable = false
	_sprite = _find_sprite()
	_effect = _find_effect()
	_base_scale = scale
	_seed = randf() * TAU
	_target = _random_point()
	_shoot_timer = first_shot_delay + randf() * 1.0
	
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(anim_calm):
		_sprite.sprite_frames.set_animation_loop(anim_calm, true)
		_sprite.play(anim_calm)
	_setup_effect()
	
	await get_tree().process_frame
	_connect_boss()



func _find_sprite() -> AnimatedSprite2D:
	var s := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if s != null:
		return s
	for c in get_children():
		if c is AnimatedSprite2D:
			return c
	return null
	

func _find_effect() -> AnimatedSprite2D:
	var e := get_node_or_null("AnimatedSprite2D2") as AnimatedSprite2D
	if e != null and e != _sprite:
		return e
	for c in get_children():
		if c is AnimatedSprite2D and c != _sprite:
			return c
	return null


func _connect_boss() -> void:
	var boss := get_tree().get_first_node_in_group("boss")
	if boss == null:
		push_warning("Helper: no boss found in the group 'boss'.")
		return
	if boss.has_signal("phase_changed"):
		boss.phase_changed.connect(_on_phase_changed)
	if boss.has_signal("defeated"):
		boss.defeated.connect(_on_boss_defeated)




func _setup_effect() -> void:
	if _effect == null or _effect.sprite_frames == null:
		return
	var names := _effect.sprite_frames.get_animation_names()
	if names.is_empty():
		return
	var a := effect_animation
	if a == "" or not _effect.sprite_frames.has_animation(a):
		a = String(names[0])
	_effect.sprite_frames.set_animation_loop(a, true)
	_effect.play(a)
	_effect.visible = not effect_only_while_shooting


func _set_effect(on: bool) -> void:
	if _effect != null and effect_only_while_shooting:
		_effect.visible = on


func _random_point() -> Vector2:
	return Vector2(randf_range(area_min.x, area_max.x), randf_range(area_min.y, area_max.y))




func _on_phase_changed(new_phase: int) -> void:
	if new_phase != 2 or _dead:
		return
	_phase = 2
	_dir = 1.0 if start_direction >= 0 else -1.0
	_zig_y = zigzag_y if zigzag_y >= 0.0 else clampf(global_position.y, area_min.y, area_max.y)
	_shoot_timer = 0.6
	_warning = false
	_set_effect(true)
	scale = _base_scale * 1.25
	var t := create_tween()
	t.tween_property(self, "scale", _base_scale, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_boss_defeated() -> void:
	_dead = true
	var t := create_tween().set_parallel(true)
	t.tween_property(self, "scale", Vector2.ZERO, 0.4) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_property(self, "modulate:a", 0.0, 0.4)
	t.chain().tween_callback(queue_free)




func _process(delta: float) -> void:
	if _dead:
		return
	_t += delta
	if _phase == 1:
		_wander(delta)
	else:
		_zigzag(delta)
	_update_look(delta)
	
	_shoot_timer -= delta
	if _shoot_timer <= 0.0 and not _warning:
		_shoot()



func _wander(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		return
	var to := _target - global_position
	if to.length() < 6.0:
		_wait = randf_range(pause_min, pause_max)
		_target = _random_point()
		return
	global_position += to.normalized() * minf(move_speed * delta, to.length())



func _zigzag(delta: float) -> void:
	var p := global_position
	p.x += _dir * zigzag_speed * delta
	if p.x >= area_max.x:
		p.x = area_max.x
		_dir = -1.0
	elif p.x <= area_min.x:
		p.x = area_min.x
		_dir = 1.0
	p.y = move_toward(p.y, _zig_y, 260.0 * delta)
	global_position = p


func _update_look(delta: float) -> void:
	var bob := sin(_t * 3.0 + _seed) * bob_height
	if _sprite != null:
		_sprite.offset.y = bob
	if _effect != null:
		_effect.offset.y = bob
	var lean := deg_to_rad(lean_degrees) * _dir if _phase == 2 else 0.0
	rotation = lerpf(rotation, lean, clampf(delta * 10.0, 0.0, 1.0))





func _shoot() -> void:
	if _phase == 1:
		
		_warning = true
		_set_effect(true)
		scale = _base_scale * 1.12
		modulate = Color(1.0, 0.55, 0.5)
		var pop := create_tween().set_parallel(true)
		pop.tween_property(self, "scale", _base_scale, warning_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		pop.tween_property(self, "modulate", Color.WHITE, warning_time)
		await get_tree().create_timer(warning_time).timeout
		_warning = false
		if _dead or not is_inside_tree():
			return
	
		var dir := Vector2.DOWN
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if aim_at_player and player != null:
			dir = (player.global_position - (global_position + muzzle_offset)).normalized()
		dir = dir.rotated(deg_to_rad(randf_range(-aim_jitter_degrees, aim_jitter_degrees)))
		_fire(dir, spiky_speed)
		if _phase == 1:
			_set_effect(false)
		_shoot_timer = randf_range(shoot_interval.x, shoot_interval.y)
	else:
		
		var side := 1.0 if _zig_flip else -1.0
		_zig_flip = not _zig_flip
		var dir := Vector2.DOWN.rotated(deg_to_rad(zigzag_angle_degrees) * side)
		_fire(dir, zigzag_spiky_speed)
		_shoot_timer = zigzag_shot_interval


func _fire(dir: Vector2, spd: float) -> void:
	if spiky_scene == null:
		push_warning("Helper has no Spiky Scene.")
		return
	var root := get_tree().current_scene
	if root == null:
		root = get_parent()
	var s := spiky_scene.instantiate()
	root.add_child(s)
	s.global_position = global_position + muzzle_offset
	if s.has_method("launch"):
		s.launch(dir, spd)
