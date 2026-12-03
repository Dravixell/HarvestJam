extends CharacterBody2D
class_name Player

signal lives_changed(current: int)
signal died
signal ball_hit(pos: Vector2)
signal swung(origin: Vector2, direction: Vector2)

enum State { IDLE, WALK, SWING, HURT, DEAD }

const ANIM_IDLE := &"idle"
const ANIM_WALK_LEFT := &"walk_left"
const ANIM_WALK_RIGHT := &"walk_right"
const ANIM_SWING := &"swing"
const ANIM_HURT := &"hurt"

@export var max_speed: float = 380.0
@export var acceleration: float = 2600.0
@export var friction: float = 3200.0
@export var swing_dur: float = 0.35
@export var max_lives: int = 3
@export var blink_count: int = 3
@export var blink_time: float = 0.12

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var swing_coli: CollisionShape2D = $Swing_area/Swing_coli
@onready var swing_timer: Timer = $Swing_timer

@onready var ball_hit_player: AudioStreamPlayer = $BallHitPlayer
@onready var player_death: AudioStreamPlayer = $PlayerDeath
@onready var player_hurt: AudioStreamPlayer = $PlayerHurt
@onready var swing_player: AudioStreamPlayer = $SwingPlayer

var state := State.IDLE
var walk_right := true
var can_swing := true
var lives: int
var invincible := false
var input_dir := Vector2.ZERO


func _ready() -> void:
	lives = max_lives
	sprite.flip_h = false
	sprite.flip_v = false
	
	for anim in [ANIM_SWING, ANIM_HURT]:
		if _has(anim):
			sprite.sprite_frames.set_animation_loop(anim, false)
	
	for anim in [ANIM_IDLE, ANIM_WALK_LEFT, ANIM_WALK_RIGHT]:
		if _has(anim):
			sprite.sprite_frames.set_animation_loop(anim, true)
	
	sprite.animation_finished.connect(_on_animation_finished)
	_play(ANIM_IDLE)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	
	input_dir = Input.get_vector("left", "right", "up", "down")
	
	if input_dir != Vector2.ZERO:
		velocity = velocity.move_toward(input_dir * max_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	
	if Input.is_action_just_pressed("swing") and can_swing and state != State.HURT:
		swing()
	
	move_and_slide()
	_update_state()




func _has(anim: StringName) -> bool:
	return sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim)


func _play(anim: StringName) -> void:
	if not _has(anim):
		return
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)


func _play_once(anim: StringName) -> void:
	if not _has(anim):
		return
	sprite.play(anim)
	sprite.frame = 0


func _update_state() -> void:
	if state == State.SWING or state == State.HURT:
		return
	
	if input_dir.x != 0.0:
		walk_right = input_dir.x > 0.0
	
	if input_dir != Vector2.ZERO:
		state = State.WALK
		_play(ANIM_WALK_RIGHT if walk_right else ANIM_WALK_LEFT)
	else:
		state = State.IDLE
		_play(ANIM_IDLE)


func _on_animation_finished() -> void:
	if state == State.SWING or state == State.HURT:
		state = State.IDLE




func swing() -> void:
	state = State.SWING
	can_swing = false
	swing_timer.start()
	
	swung.emit(global_position, (get_global_mouse_position() - global_position).normalized())
	
	swing_player.play()
	_play_once(ANIM_SWING)
	
	swing_coli.set_deferred("disabled", false)
	await get_tree().create_timer(swing_dur).timeout
	
	if is_inside_tree():
		swing_coli.set_deferred("disabled", true)


func _on_swing_timer_timeout() -> void:
	can_swing = true


func _on_swing_area_area_entered(area: Area2D) -> void:
	if area.has_method("hit") and area.get("returned") == false:
		area.hit(get_global_mouse_position())
		ball_hit_player.play()
		ball_hit.emit(area.global_position)




func take_damage(amount: int = 1) -> void:
	if invincible or state == State.DEAD:
		return
	
	lives = max(lives - amount, 0)
	lives_changed.emit(lives)
	
	state = State.HURT
	_play_once(ANIM_HURT)
	
	swing_coli.set_deferred("disabled", true)
	
	if lives <= 0:
		state = State.DEAD
		player_death.play()
		died.emit()
		return
	
	player_hurt.play()
	invincible = true
	_blink()


func _blink() -> void:
	var tween := create_tween()
	
	for i in blink_count:
		tween.tween_property(sprite, "modulate:a", 0.2, blink_time)
		tween.tween_property(sprite, "modulate:a", 1.0, blink_time)
	
	await tween.finished
	
	invincible = false
	sprite.modulate.a = 1.0
	
