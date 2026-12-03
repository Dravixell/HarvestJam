extends Area2D
class_name Boss

signal defeated
signal phase_changed(new_phase: int)
signal health_changed(current: int, maximum: int)
signal parried(pos: Vector2)

@export var ball_scene: PackedScene
@export var max_health: int = 6
@export var phase2_at_health: int = 3
@export_range(0.0, 1.0) var parry_chance: float = 0.5
@export var guaranteed_parries: int = 5
@export var streak_at_health: int = 5
@export var streak_parries: int = 4
@export var finisher_at_health: int = 1
@export var serve_delay: float = 1.2
@export var serve_swing_delay: float = -1.0
@export var death_delay: float = 0.8
@export var throw_min := Vector2(150, 600)
@export var throw_max := Vector2(1335, 1000)

@export_group("Hit Part")
@export var hit_frame_start: int = 1
@export var hit_frame_end: int = -1
@export var frame_offsets: Array[Vector2] = []
@export var pop_scale: float = 1.25
@export var pop_time: float = 0.07
@export var fade_time: float = 0.12
@export var tilt_degrees: float = 8.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_part: Node2D = $hit_part
@onready var hit: AudioStreamPlayer = $Hit
@onready var hurt_1: AudioStreamPlayer = $Hurt1

var health: int
var phase := 1
var ball_active := false
var dead := false

var _balls_received := 0
var _streak_left := 0
var _must_parry := false
var _ignored: Array = []
var _was_hitting := false
var _hit_tween: Tween
var _base_pos: Vector2
var _base_scale: Vector2
var _base_rot: float


func _ready() -> void:
	add_to_group("boss_1")
	health = max_health
	_base_pos = hit_part.position
	_base_scale = hit_part.scale
	_base_rot = hit_part.rotation
	hit_part.hide()
	
	if not area_exited.is_connected(_on_area_exited):
		area_exited.connect(_on_area_exited)
	
	for anim in ["swing", "hurt"]:
		if sprite.sprite_frames.has_animation(anim):
			sprite.sprite_frames.set_animation_loop(anim, false)
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.play("idle")
	
	await get_tree().create_timer(serve_delay).timeout
	if not is_inside_tree() or dead:
		return
	serve()


func _process(_delta: float) -> void:
	var now := _is_hitting()
	if now and not _was_hitting:
		_show_hit_part()
	elif not now and _was_hitting:
		_hide_hit_part()
	if now:
		_apply_frame_offset()
	_was_hitting = now


func _is_hitting() -> bool:
	if dead or sprite.animation != &"swing" or not sprite.is_playing():
		return false
	var last := sprite.sprite_frames.get_frame_count("swing") - 1
	var end_frame := last if hit_frame_end < 0 else hit_frame_end
	return sprite.frame >= hit_frame_start and sprite.frame <= end_frame


func _show_hit_part() -> void:
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()
	hit_part.show()
	hit_part.modulate.a = 1.0
	hit_part.rotation = _base_rot + deg_to_rad(randf_range(-tilt_degrees, tilt_degrees))
	hit_part.scale = _base_scale * 0.6
	
	_hit_tween = create_tween()
	_hit_tween.tween_property(hit_part, "scale", _base_scale * pop_scale, pop_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hit_tween.tween_property(hit_part, "scale", _base_scale, pop_time)


func _hide_hit_part() -> void:
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()
	if dead:
		hit_part.hide()
		return
	_hit_tween = create_tween()
	_hit_tween.tween_property(hit_part, "modulate:a", 0.0, fade_time)
	_hit_tween.tween_callback(hit_part.hide)


func _apply_frame_offset() -> void:
	var f := sprite.frame
	hit_part.position = _base_pos + (frame_offsets[f] if f < frame_offsets.size() else Vector2.ZERO)


func _time_to_frame(anim: StringName, frame: int) -> float:
	var frames := sprite.sprite_frames
	var fps := frames.get_animation_speed(anim) * absf(sprite.speed_scale)
	if fps <= 0.0:
		return 0.0
	var t := 0.0
	for i in frame:
		t += frames.get_frame_duration(anim, i) / fps
	return t


func _impact_delay() -> float:
	if serve_swing_delay >= 0.0:
		return serve_swing_delay
	return _time_to_frame("swing", hit_frame_start)


func _on_animation_finished() -> void:
	if not dead:
		sprite.play("idle")


func _play_once(anim: StringName) -> void:
	sprite.play(anim)
	sprite.frame = 0


func _ignore(ball: Ball) -> void:
	_ignored = _ignored.filter(func(b) -> bool: return is_instance_valid(b))
	if not _ignored.has(ball):
		_ignored.append(ball)


func _on_area_exited(area: Area2D) -> void:
	_ignored.erase(area)


func serve() -> void:
	if ball_active or dead:
		return
	ball_active = true
	
	_play_once("swing")
	await get_tree().create_timer(_impact_delay()).timeout
	if not is_inside_tree() or dead:
		return
	
	hit.play()
	
	var ball: Ball = ball_scene.instantiate()
	ball.position = global_position
	get_parent().add_child(ball)
	_ignore(ball)
	ball.tree_exited.connect(_on_ball_gone)
	if phase == 2:
		ball.send_to(_random_point())


func _on_ball_gone() -> void:
	ball_active = false
	if dead or not is_inside_tree():
		return
	await get_tree().create_timer(serve_delay).timeout
	if not is_inside_tree() or dead:
		return
	serve()


func _on_area_entered(area: Area2D) -> void:
	if dead or not (area is Ball):
		return
	
	if not area.returned:
		var coming_at_me: bool = area.velocity.dot(global_position - area.global_position) > 0.0
		if coming_at_me and not _ignored.has(area):
			_parry(area)
		return
	
	_balls_received += 1
	
	var forced := _balls_received <= guaranteed_parries
	if _streak_left > 0:
		forced = true
		_streak_left -= 1
	var cooldown := _must_parry
	
	if health <= finisher_at_health and not cooldown:
		_streak_left = 0
		area.queue_free()
		take_damage(1)
		return

	if cooldown or forced or randf() < parry_chance:
		_must_parry = false
		_parry(area)
	else:
		area.queue_free()
		take_damage(1)


func _parry(ball: Ball) -> void:
	_ignore(ball)
	_play_once("swing")
	ball.velocity = Vector2.ZERO
	await get_tree().create_timer(_impact_delay()).timeout
	if not is_instance_valid(ball) or dead or not is_inside_tree():
		return
	
	hit.play()
	parried.emit(global_position)
	ball.speed_up()
	
	if phase == 1:
		var player := get_tree().get_first_node_in_group("player")
		if player:
			ball.send_to(player.global_position)
	else:
		ball.send_to(_random_point())


func take_damage(amount: int) -> void:
	if dead:
		return
	var before := health
	health = max(health - amount, 0)
	health_changed.emit(health, max_health)
	
	hurt_1.play()
	_play_once("hurt")
	_flash()
	
	if health > 0:
		_must_parry = true
	
	if before > streak_at_health and health <= streak_at_health and health > finisher_at_health:
		_streak_left = streak_parries
	
	if health <= 0:
		_die()
	elif phase == 1 and health <= phase2_at_health:
		phase = 2
		phase_changed.emit(phase)


func _die() -> void:
	dead = true
	hit_part.hide()
	set_deferred("monitoring", false)
	defeated.emit()
	await get_tree().create_timer(death_delay).timeout
	if is_inside_tree():
		queue_free()


func _random_point() -> Vector2:
	return Vector2(
		randf_range(throw_min.x, throw_max.x),
		randf_range(throw_min.y, throw_max.y)
	)


func _flash() -> void:
	sprite.modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.15).timeout
	if is_inside_tree():
		sprite.modulate = Color.WHITE
