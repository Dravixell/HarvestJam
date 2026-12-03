extends Area2D

signal defeated
signal phase_changed(new_phase: int)
signal health_changed(current: int, maximum: int)
@warning_ignore("unused_signal")
signal parried(pos: Vector2)

@export var ball_scene: PackedScene
@export var max_health: int = 8
@export var phase2_at_health: int = 4
@export var death_delay: float = 1.0
@export var debug_print: bool = false

@export_group("Animation Names")
@export var anim_idle: String = "normal"
@export var anim_swing: String = "swing"
@export var anim_hurt: String = "hurt"
@export var hurt_time: float = 0.3
@export var phase2_uses_hurt_look: bool = true

@export_group("Effect Sprite (AnimatedSprite2D2)")
@export var effect_only_while_shooting: bool = false
@export var effect_animation: String = ""

@export_group("Shots (two balls toward the side walls)")
@export var shot_interval: float = 2.0
@export var first_shot_delay: float = 1.8
@export var wall_angle_degrees: float = 35.0
@export var angle_jitter_degrees: float = 6.0
@export var warning_time: float = 0.4
@export var swing_hit_frame: int = 2
@export var racket_left_offset := Vector2(-87, -60)
@export var racket_right_offset := Vector2(87, -60)
@export var shoot_shake: float = 2.0

@export_group("Balls In Play")
@export var ball_lifetime: float = 14.0
@export var blink_time: float = 2.0
@export var max_balls_alive: int = 10

@export_group("Phase 2")
@export var phase2_interval_multiplier: float = 0.6
@export var phase2_warning_multiplier: float = 0.6
@export var phase2_ball_speed_multiplier: float = 1.25
@export var move_in_phase_2: bool = true
@export var move_range: float = 180.0
@export var move_speed: float = 110.0
@export var move_ramp_time: float = 1.5

@export_group("Look")
@export var bob_height: float = 6.0
@export var bob_speed: float = 2.0

var health: int
var phase := 1
var dead := false

var _balls: Array = []
var _timer := 0.0
var _busy := false
var _t := 0.0
var _anim_token := 0
var _base_scale := Vector2.ONE
var _look_tween: Tween
var _effect: AnimatedSprite2D
var _home_x := 0.0
var _moving := false
var _move_t := 0.0
var _move_amp := 0.0

@onready var sprite: AnimatedSprite2D = _find_sprite()

@onready var hit_5: AudioStreamPlayer = $Hit5
@onready var hurt_5: AudioStreamPlayer = $Hurt5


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
	if e != null and e != sprite:
		return e
	for c in get_children():
		if c is AnimatedSprite2D and c != sprite:
			return c
	return null


func _ready() -> void:
	health = max_health
	add_to_group("boss")
	add_to_group("boss_5")
	monitoring = true
	set_collision_mask_value(3, true)
	
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	
	_home_x = position.x
	
	if sprite == null:
		push_warning("Boss 5 has no AnimatedSprite2D child.")
	else:
		_base_scale = sprite.scale
		if _has(anim_swing):
			sprite.sprite_frames.set_animation_loop(anim_swing, false)
		for a in [anim_idle, anim_hurt]:
			if _has(a):
				sprite.sprite_frames.set_animation_loop(a, true)
		sprite.animation_finished.connect(_on_animation_finished)
		_play_idle()
	
	_effect = _find_effect()
	_setup_effect()
	_timer = first_shot_delay


func get_effect_position() -> Vector2:
	return sprite.global_position if sprite != null else global_position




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




func _has(anim: String) -> bool:
	return sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim)


func _play_idle() -> void:
	if sprite == null:
		return
	var a := anim_idle
	if phase == 2 and phase2_uses_hurt_look and _has(anim_hurt):
		a = anim_hurt
	if _has(a):
		sprite.play(a)


func _play_once(anim: String) -> void:
	if not _has(anim):
		return
	sprite.play(anim)
	sprite.frame = 0


func _on_animation_finished() -> void:
	if dead:
		return
	if String(sprite.animation) == anim_swing:
		_play_idle()


func _time_to_frame(anim: String, frame: int) -> float:
	if not _has(anim):
		return 0.0
	var frames := sprite.sprite_frames
	var fps := frames.get_animation_speed(anim)
	if fps <= 0.0:
		return 0.0
	var t := 0.0
	for i in mini(frame, frames.get_frame_count(anim)):
		t += frames.get_frame_duration(anim, i) / fps
	return t




func _process(delta: float) -> void:
	if dead:
		return
	
	_t += delta
	
	if sprite != null:
		sprite.offset.y = sin(_t * bob_speed) * bob_height
		if _effect != null:
			_effect.offset.y = sprite.offset.y
	
	_update_movement(delta)
	_clean_balls(delta)
	
	_timer -= delta
	if _timer <= 0.0 and not _busy:
		_timer = _interval()
		_shoot()
	

func _interval() -> float:
	return shot_interval * (phase2_interval_multiplier if phase == 2 else 1.0)


func _update_movement(delta: float) -> void:
	if not _moving:
		return
	_move_t += delta
	var w := move_speed / maxf(move_range, 1.0)
	position.x = _home_x + sin(_move_t * w) * move_range * _move_amp





func _clean_balls(delta: float) -> void:
	var alive: Array = []
	
	for b in _balls:
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
	
		var age: float = float(b.get_meta("age", 0.0))
	
		if b.get("returned") != true:
			age += delta
			b.set_meta("age", age)
	
		if ball_lifetime > 0.0:
			var left := ball_lifetime - age
			if left <= 0.0:
				_pop_ball(b)
				continue
			if left < blink_time:
				b.modulate.a = 0.35 if int(age * 10.0) % 2 == 0 else 1.0
	
		alive.append(b)
	
	while alive.size() > max_balls_alive:
		_pop_ball(alive.pop_front())
	
	_balls = alive


func _pop_ball(b) -> void:
	if not is_instance_valid(b):
		return
	_burst(b.global_position)
	b.queue_free()
	


func _racket_pos(left: bool) -> Vector2:
	var m := find_child("racket_left" if left else "racket_right", true, false) as Node2D
	if m != null:
		return m.global_position
	return to_global(racket_left_offset if left else racket_right_offset)
	

func _shoot() -> void:
	_busy = true
	var angry := phase == 2
	_set_effect(true)
	
	var warn := warning_time * (phase2_warning_multiplier if angry else 1.0)
	_look(Vector2(1.06, 0.94), Color(1.0, 0.95, 0.55), warn)
	
	await get_tree().create_timer(warn).timeout
	if dead or not is_inside_tree():
		return
	
	_look(Vector2.ONE, Color.WHITE, 0.15)
	_play_once(anim_swing)
	
	await get_tree().create_timer(_time_to_frame(anim_swing, swing_hit_frame)).timeout
	if dead or not is_inside_tree():
		return
	
	var speed_mult := phase2_ball_speed_multiplier if angry else 1.0
	
	
	hit_5.stop()
	hit_5.play()
	
	for left in [true, false]:
		var a := deg_to_rad(wall_angle_degrees + randf_range(-angle_jitter_degrees, angle_jitter_degrees))
		var dir := Vector2(-cos(a) if left else cos(a), sin(a))
		_spawn_ball(_racket_pos(left), dir, speed_mult)
		_puff(_racket_pos(left), dir)
	
	var level_root := get_tree().current_scene
	if shoot_shake > 0.0 and level_root != null and level_root.has_method("shake"):
		level_root.shake(shoot_shake)
	
	_set_effect(false)
	_busy = false
	

func _spawn_ball(pos: Vector2, dir: Vector2, speed_mult: float) -> void:
	if ball_scene == null:
		push_warning("Boss 5 has no Ball Scene.")
		return
	
	var b: Ball = ball_scene.instantiate()
	b.position = pos
	get_parent().add_child(b)
	b.velocity = dir * b.speed * speed_mult
	b.returned = false
	b.set_meta("age", 0.0)
	_balls.append(b)
	
	if debug_print:
		print("boss5: ball fired ", dir, " speed ", snappedf(b.velocity.length(), 1.0))
		b.tree_exiting.connect(func() -> void:
			if is_instance_valid(b):
				print("boss5: ball gone at ", b.global_position, " after ", snappedf(float(b.get_meta("age", 0.0)), 0.1), " s"))
	

func _look(target_scale: Vector2, color: Color, t: float) -> void:
	if sprite == null:
		return
	
	if _look_tween and _look_tween.is_valid():
		_look_tween.kill()
	
	_look_tween = create_tween().set_parallel(true)
	
	_look_tween.tween_property(sprite, "scale", _base_scale * target_scale, t) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	
	_look_tween.tween_property(sprite, "modulate", color, t)


func _puff(pos: Vector2, dir: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 6
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = 40.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 150.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.8))
	ramp.set_color(1, Color(0.8, 0.9, 0.9, 0.0))
	
	p.color_ramp = ramp
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)


func _burst(pos: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 8
	p.lifetime = 0.3
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 200.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 7.0
	
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 0.7, 1.0))
	ramp.set_color(1, Color(1.0, 0.7, 0.2, 0.0))
	
	p.color_ramp = ramp
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	
	get_tree().create_timer(p.lifetime + 0.2).timeout.connect(p.queue_free)




func _on_area_entered(area: Area2D) -> void:
	if dead:
		return
	if area.get("returned") != true:
		return
	area.queue_free()
	take_damage(1)
	

func take_damage(amount: int = 1) -> void:
	if dead:
		return
	
	health = max(health - amount, 0)
	health_changed.emit(health, max_health)
	
	
	hurt_5.stop()
	hurt_5.play()
	
	_flash()
	
	if health <= 0:
		_die()
		return
	
	if phase == 1 and health <= phase2_at_health:
		_start_phase_2()
	
	_play_hurt()


func _play_hurt() -> void:
	_anim_token += 1
	var token := _anim_token
	
	if _has(anim_hurt):
		sprite.play(anim_hurt)
		sprite.frame = 0
	
	await get_tree().create_timer(hurt_time).timeout
	
	if token != _anim_token or dead or not is_inside_tree():
		return
	
	if sprite != null and String(sprite.animation) == anim_swing:
		return
	
	_play_idle()


func _start_phase_2() -> void:
	phase = 2
	phase_changed.emit(phase)
	
	if sprite != null:
		sprite.scale = _base_scale * 1.2
		var t := create_tween()
		t.tween_property(sprite, "scale", _base_scale, 0.35) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	if move_in_phase_2:
		_moving = true
		_move_t = 0.0
		_move_amp = 0.0
	
		var ramp := create_tween()
		ramp.tween_method(func(v: float) -> void: _move_amp = v, 0.0, 1.0, move_ramp_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	var level_root := get_tree().current_scene
	if level_root != null and level_root.has_method("shake"):
		level_root.shake(8.0)


func _die() -> void:
	dead = true
	_moving = false
	_anim_token += 1
	
	set_deferred("monitoring", false)
	
	if _look_tween and _look_tween.is_valid():
		_look_tween.kill()
	
	for b in _balls:
		if is_instance_valid(b):
			b.queue_free()
	
	if _has(anim_hurt):
		sprite.play(anim_hurt)
	
	defeated.emit()
	
	await get_tree().create_timer(death_delay).timeout
	
	if is_inside_tree():
		queue_free()


func _flash() -> void:
	modulate = Color(1, 0.4, 0.4)
	
	await get_tree().create_timer(0.15).timeout
	
	if is_inside_tree():
		modulate = Color.WHITE
