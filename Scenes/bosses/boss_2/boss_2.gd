extends Area2D
class_name Boss_2

signal defeated
signal health_changed(current: int, maximum: int)
signal parried(pos: Vector2)

@export var ball_scene: PackedScene
@export var max_health: int = 8
@export_range(0.0, 1.0) var parry_chance: float = 0.4
@export var guaranteed_parries: int = 5
@export var streak_at_health: int = 5
@export var streak_parries: int = 4
@export var finisher_at_health: int = 1
@export var serve_delay: float = 1.0
@export var death_delay: float = 0.8
@export var debug_print: bool = false

@export_group("Animation Names")
@export var anim_idle: String = "idle"
@export var anim_walk_left: String = "walk_left"
@export var anim_walk_right: String = "walk_right"
@export var anim_hurt: String = "hurt"
@export var anim_swing: String = "swing"
@export var anim_windup: String = "preHeavyAttack"
@export var anim_heavy: String = "heavyAttack"

@export_group("Movement")
@export var move_speed: float = 170.0
@export_enum("Both", "Side to side only", "Up and down only") var move_axis: int = 1
@export var move_min_x: float = 400.0
@export var move_max_x: float = 1085.0
@export var move_min_y: float = 150.0
@export var move_max_y: float = 420.0
@export_range(0.0, 1.0) var chase_chance: float = 0.35
@export_range(0.0, 1.0) var idle_chance: float = 0.4
@export var retarget_min: float = 1.5
@export var retarget_max: float = 3.0

@export_group("Normal Swing")
@export var swing_delay: float = 0.1
@export var swing_hit_frame: int = 1

@export_group("Heavy Swing")
@export_range(0.0, 1.0) var heavy_chance: float = 0.4
@export var heavy_min_gap: int = 2
@export var windup_time: float = 0.4
@export var heavy_hit_frame: int = 1
@export var windup_tint: bool = true
@export var heavy_speed: float = 1050.0
@export var curve_degrees: float = 35.0

@onready var hard_hit: AudioStreamPlayer = $HardHit
@onready var normal_hit: AudioStreamPlayer = $normalHit
@onready var hurt_2: AudioStreamPlayer = $Hurt2
@onready var charging_heavy_attack: AudioStreamPlayer = $ChargingHeavyAttack
@onready var sprite: AnimatedSprite2D = _find_sprite()

var health: int
var ball_active := false
var dead := false

var _home := Vector2.ZERO
var _ball: Ball
var _target := Vector2.ZERO
var _retarget := 0.0
var _busy := false
var _anim_lock := false
var _facing_right := true
var _normal_count := 0
var _balls_received := 0
var _streak_left := 0
var _must_parry := false
var _ignored: Array = []
var _tell_tween: Tween


func _find_sprite() -> AnimatedSprite2D:
	var found := find_children("*", "AnimatedSprite2D", true, false)
	return found[0] as AnimatedSprite2D if not found.is_empty() else null


func _ready() -> void:
	add_to_group("boss_2")
	health = max_health
	_home = global_position
	monitoring = true
	set_collision_mask_value(3, true)
	
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	if not area_exited.is_connected(_on_area_exited):
		area_exited.connect(_on_area_exited)
	
	if sprite == null:
		push_warning("Boss_2 has no AnimatedSprite2D child.")
	else:
		for anim in [anim_swing, anim_windup, anim_heavy, anim_hurt]:
			if _has(anim):
				sprite.sprite_frames.set_animation_loop(anim, false)
		for anim in [anim_idle, anim_walk_left, anim_walk_right]:
			if _has(anim):
				sprite.sprite_frames.set_animation_loop(anim, true)
		sprite.animation_finished.connect(_on_animation_finished)
		_play_loop(anim_idle)
	
	_pick_target()
	
	await get_tree().create_timer(serve_delay).timeout
	if not is_inside_tree() or dead:
		return
	serve()


func _has(anim: String) -> bool:
	return sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim)


func _play_loop(anim: String) -> void:
	if not _has(anim):
		return
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)


func _play_once(anim: String) -> void:
	if not _has(anim):
		return
	sprite.play(anim)
	sprite.frame = 0


func _stand() -> void:
	if not _anim_lock:
		_play_loop(anim_idle)


func _anim_length(anim: String) -> float:
	return _time_to_frame(anim, sprite.sprite_frames.get_frame_count(anim)) if _has(anim) else 0.0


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


func _on_animation_finished() -> void:
	if dead:
		return
	var a := String(sprite.animation)
	if a == anim_heavy or a == anim_swing or a == anim_hurt:
		_anim_lock = false


func _swing_and_wait() -> void:
	_stand()
	if _has(anim_swing):
		_anim_lock = true
		_play_once(anim_swing)
		await get_tree().create_timer(_time_to_frame(anim_swing, swing_hit_frame)).timeout
	else:
		await get_tree().create_timer(swing_delay).timeout


func _ignore(ball: Ball) -> void:
	_ignored = _ignored.filter(func(b) -> bool: return is_instance_valid(b))
	if not _ignored.has(ball):
		_ignored.append(ball)


func _on_area_exited(area: Area2D) -> void:
	_ignored.erase(area)


func _process(delta: float) -> void:
	if dead or _busy:
		return
	
	_retarget -= delta
	if _retarget <= 0.0:
		_pick_target()
	
	var before := global_position
	var to := _target - global_position
	if to.length() > 4.0:
		global_position += to.normalized() * minf(move_speed * delta, to.length())
		if absf(to.x) > 1.0:
			_facing_right = to.x > 0.0
	global_position = _limit(global_position)
	var moving := global_position.distance_to(before) > 0.5
	
	if not _anim_lock:
		if moving:
			_play_loop(anim_walk_right if _facing_right else anim_walk_left)
		else:
			_play_loop(anim_idle)


func _pick_target() -> void:
	_retarget = randf_range(retarget_min, retarget_max)
	
	if randf() < idle_chance:
		_target = global_position
		return
	
	if is_instance_valid(_ball) and _ball.returned and randf() < chase_chance:
		_target = _limit(_ball.global_position)
	else:
		_target = _limit(Vector2(
			randf_range(move_min_x, move_max_x),
			randf_range(move_min_y, move_max_y)
		))


func _limit(p: Vector2) -> Vector2:
	match move_axis:
		1:
			p.x = clampf(p.x, move_min_x, move_max_x)
			p.y = _home.y
		2:
			p.x = _home.x
			p.y = clampf(p.y, move_min_y, move_max_y)
		_:
			p.x = clampf(p.x, move_min_x, move_max_x)
			p.y = clampf(p.y, move_min_y, move_max_y)
	return p


func serve() -> void:
	if ball_active or dead:
		return
	ball_active = true
	_busy = true
	await _swing_and_wait()
	_busy = false
	if not is_inside_tree() or dead:
		return
	
	normal_hit.play()
	
	var ball: Ball = ball_scene.instantiate()
	ball.position = global_position
	get_parent().add_child(ball)
	_ignore(ball)
	_ball = ball
	ball.tree_exited.connect(_on_ball_gone)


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
	if debug_print:
		print("boss2: ball touched, returned = ", area.returned)
	
	if not area.returned:
		var coming_at_me: bool = area.velocity.dot(global_position - area.global_position) > 0.0
		if coming_at_me and not _ignored.has(area):
			_normal_return(area)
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
	
	if not cooldown and not forced and randf() >= parry_chance:
		area.queue_free()
		take_damage(1)
		return
	
	_must_parry = false
	if _normal_count >= heavy_min_gap and randf() < heavy_chance:
		_normal_count = 0
		_heavy_return(area)
	else:
		_normal_count += 1
		_normal_return(area)
	

func _normal_return(ball: Ball) -> void:
	_ignore(ball)
	_busy = true
	ball.velocity = Vector2.ZERO
	await _swing_and_wait()
	_busy = false
	if not is_instance_valid(ball) or dead or not is_inside_tree():
		return
	
	normal_hit.play()
	parried.emit(global_position)
	ball.speed_up()
	
	var player := get_tree().get_first_node_in_group("player")
	if player:
		ball.send_to(player.global_position)
	

func _heavy_return(ball: Ball) -> void:
	_ignore(ball)
	_busy = true
	_stand()
	_anim_lock = true
	ball.velocity = Vector2.ZERO
	
	charging_heavy_attack.play()
	
	if _has(anim_windup):
		var length := _anim_length(anim_windup)
		sprite.speed_scale = length / windup_time if length > 0.0 and windup_time > 0.0 else 1.0
		_play_once(anim_windup)
	
	if windup_tint:
		if _tell_tween and _tell_tween.is_valid():
			_tell_tween.kill()
		_tell_tween = create_tween()
		_tell_tween.tween_property(self, "modulate", Color(1.0, 0.6, 0.5), windup_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	await get_tree().create_timer(windup_time).timeout
	if not _still_valid(ball):
		charging_heavy_attack.stop()
		return
	
	if sprite != null:
		sprite.speed_scale = 1.0
	_play_once(anim_heavy)
	await get_tree().create_timer(_time_to_frame(anim_heavy, heavy_hit_frame)).timeout
	if not _still_valid(ball):
		charging_heavy_attack.stop()
		return
	
	_busy = false
	_clear_tint()
	if not _has(anim_heavy):
		_anim_lock = false
	
	charging_heavy_attack.stop()
	hard_hit.play()
	parried.emit(global_position)
	
	var player := get_tree().get_first_node_in_group("player")
	if player:
		var side := 1.0 if randf() < 0.5 else -1.0
		ball.send_curved(player.global_position, curve_degrees * side, heavy_speed)
	

func _still_valid(ball: Ball) -> bool:
	if is_instance_valid(ball) and not dead and is_inside_tree():
		return true
	_busy = false
	_anim_lock = false
	_clear_tint()
	if sprite != null:
		sprite.speed_scale = 1.0
	return false
	

func _clear_tint() -> void:
	if _tell_tween and _tell_tween.is_valid():
		_tell_tween.kill()
	modulate = Color.WHITE
	

func take_damage(amount: int) -> void:
	if dead:
		return
	var before := health
	health = max(health - amount, 0)
	health_changed.emit(health, max_health)
	
	hurt_2.play()
	if sprite != null:
		sprite.speed_scale = 1.0
	if _has(anim_hurt):
		_anim_lock = true
		_play_once(anim_hurt)
	_flash()
	
	if health > 0:
		_must_parry = true
	
	if before > streak_at_health and health <= streak_at_health and health > finisher_at_health:
		_streak_left = streak_parries
	
	if health <= 0:
		_die()


func _die() -> void:
	dead = true
	_busy = false
	if not _has(anim_hurt):
		_play_loop(anim_idle)
	set_deferred("monitoring", false)
	defeated.emit()
	await get_tree().create_timer(death_delay).timeout
	if is_inside_tree():
		queue_free()


func _flash() -> void:
	modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.15).timeout
	if is_inside_tree() and not _busy:
		modulate = Color.WHITE
