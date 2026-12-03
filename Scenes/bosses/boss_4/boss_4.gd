extends Area2D

signal defeated
signal health_changed(current: int, maximum: int)
signal level_changed(new_level: int)
@warning_ignore("unused_signal")
signal parried(pos: Vector2)

const LEVELS := 5

@export var ball_scene: PackedScene
@export var hits_per_level: int = 3
@export var death_delay: float = 1.0
@export var debug_print: bool = false

@export_group("Animation Names")
@export var anim_hurt: String = "hurt"
@export var anim_level_prefix: String = "lvl_"
@export var hurt_time: float = 0.3

@export_group("Difficulty (one value for each level, 1 to 5)")
@export var ball_speeds: Array[float] = [300.0, 400.0, 520.0, 680.0, 900.0]
@export var charge_times: Array[float] = [1.1, 0.95, 0.8, 0.65, 0.5]
@export var shot_delays: Array[float] = [1.2, 1.05, 0.9, 0.75, 0.6]
@export var first_shot_delay: float = 1.5
@export var level_up_pause: float = 1.0
@export var max_ball_time: float = 10.0

@export_group("Movement (between the max_left and max_right markers)")
@export var move_from_level: int = 3
@export var move_speeds: Array[float] = [0.0, 0.0, 140.0, 210.0, 300.0]
@export var stop_while_charging: bool = true
@export var move_ease_time: float = 0.35
@export var lean_degrees: float = 5.0
@export var waddle_degrees: float = 3.0
@export var waddle_speed: float = 14.0

@export_group("Muzzle")
@export var muzzle_offset := Vector2(0, 80)
@export var shoot_shake: float = 3.0

@export_group("Charge And Shoot Look")
@export var charge_shake: float = 2.5
@export var charge_color := Color(1.0, 0.62, 0.45)
@export var glow_color := Color(1.0, 0.85, 0.4)
@export var glow_size: float = 1.0
@export var recoil_pixels: float = 14.0

@onready var hit_3: AudioStreamPlayer = $Hit3
@onready var hurt_3: AudioStreamPlayer = $Hurt3
@onready var charge: AudioStreamPlayer = $Charge

var health: int = LEVELS * 3
var max_health: int:
	get:
		return LEVELS * hits_per_level
var dead := false

var _hits := 0
var _level := 1
var _ball: Node
var _pause_extra := 0.0
var _anim_token := 0
var _charge_t := -1.0
var _charge_len := 1.0
var _charge_tween: Tween
var _base_pos := Vector2.ZERO
var _base_scale := Vector2.ONE
var _glow: Sprite2D
var _muzzle: Node2D

var _left_x := 0.0
var _right_x := 0.0
var _has_limits := false
var _move_dir := 1.0
var _move_factor := 0.0
var _wobble_t := 0.0

@onready var sprite: AnimatedSprite2D = _find_sprite()


func _find_sprite() -> AnimatedSprite2D:
	var found := find_children("*", "AnimatedSprite2D", true, false)
	return found[0] as AnimatedSprite2D if not found.is_empty() else null


func _ready() -> void:
	health = max_health
	add_to_group("boss")
	add_to_group("boss_4")
	monitoring = true
	set_collision_mask_value(3, true)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	
	_muzzle = get_node_or_null("muzzle") as Node2D
	_find_limits()
	
	if sprite == null:
		push_warning("Boss 4 has no AnimatedSprite2D child.")
	else:
		_base_pos = sprite.position
		_base_scale = sprite.scale
		for i in range(1, LEVELS + 1):
			var a := anim_level_prefix + str(i)
			if _has(a):
				sprite.sprite_frames.set_animation_loop(a, true)
		if _has(anim_hurt):
			sprite.sprite_frames.set_animation_loop(anim_hurt, false)
		_show_level_anim()
	
	_make_glow()
	_shot_loop()


func _find_limits() -> void:
	var l := find_child("max_left", true, false) as Node2D
	var r := find_child("max_right", true, false) as Node2D
	if l == null or r == null:
		push_warning("Boss 4 needs two Marker2D children named 'max_left' and 'max_right' to move.")
		return
	_left_x = minf(l.global_position.x, r.global_position.x)
	_right_x = maxf(l.global_position.x, r.global_position.x)
	_has_limits = _right_x > _left_x




func _has(anim: String) -> bool:
	return sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim)


func _pick(arr: Array, level: int, fallback: float) -> float:
	if arr.is_empty():
		return fallback
	return float(arr[clampi(level - 1, 0, arr.size() - 1)])


func _muzzle_global() -> Vector2:
	if _muzzle != null:
		return _muzzle.global_position
	return to_global(muzzle_offset)


func get_effect_position() -> Vector2:
	return sprite.global_position if sprite != null else global_position


func _show_level_anim() -> void:
	var a := anim_level_prefix + str(_level)
	if _has(a):
		sprite.play(a)




func _shot_loop() -> void:
	await get_tree().create_timer(first_shot_delay).timeout
	while is_inside_tree() and not dead:
		await _fire_one()
		if dead or not is_inside_tree():
			return
	
		var age := 0.0
		while is_instance_valid(_ball) and not _ball.is_queued_for_deletion():
			await get_tree().process_frame
			if dead or not is_inside_tree():
				return
			age += get_process_delta_time()
			if age > max_ball_time:
				_ball.queue_free()
	
		var wait := _pick(shot_delays, _level, 1.0) + _pause_extra
		_pause_extra = 0.0
		await get_tree().create_timer(wait).timeout


func _fire_one() -> void:
	var charge_time := _pick(charge_times, _level, 0.8)
	
	charge.play()
	_start_charge(charge_time)
	
	await get_tree().create_timer(charge_time).timeout
	
	charge.stop()
	_end_charge()
	
	if dead or not is_inside_tree():
		return
	
	_shoot()
	



func _process(delta: float) -> void:
	if _charge_t >= 0.0 and sprite != null:
		_charge_t += delta
		var k := clampf(_charge_t / maxf(_charge_len, 0.05), 0.0, 1.0)
		sprite.position = _base_pos + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * charge_shake * k
	_update_movement(delta)
	

func _update_movement(delta: float) -> void:
	if sprite == null:
		return
	
	var speed := 0.0
	if _level >= move_from_level and _has_limits and not dead:
		speed = _pick(move_speeds, _level, 0.0)
	
	var want := 1.0 if speed > 0.0 else 0.0
	if stop_while_charging and _charge_t >= 0.0:
		want = 0.0
	_move_factor = move_toward(_move_factor, want, delta / maxf(move_ease_time, 0.01))
	
	if _move_factor > 0.001:
		var x := global_position.x + _move_dir * speed * _move_factor * delta
		if x >= _right_x:
			x = _right_x
			_move_dir = -1.0
		elif x <= _left_x:
			x = _left_x
			_move_dir = 1.0
		global_position.x = x
	
	_wobble_t += delta * waddle_speed * _move_factor
	sprite.rotation = _move_dir * deg_to_rad(lean_degrees) * _move_factor \
		+ sin(_wobble_t) * deg_to_rad(waddle_degrees) * _move_factor




func _start_charge(t: float) -> void:
	if sprite == null:
		return
	_charge_t = 0.0
	_charge_len = t
	if _charge_tween and _charge_tween.is_valid():
		_charge_tween.kill()
	
	_glow.global_position = _muzzle_global()
	_glow.visible = true
	_glow.scale = Vector2.ONE * glow_size * 0.2
	_glow.modulate.a = 0.0
	
	_charge_tween = create_tween().set_parallel(true)
	_charge_tween.tween_property(sprite, "scale", _base_scale * Vector2(1.05, 0.94), t) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_charge_tween.tween_property(sprite, "modulate", charge_color, t)
	_charge_tween.tween_property(_glow, "scale", Vector2.ONE * glow_size, t)
	_charge_tween.tween_property(_glow, "modulate:a", 0.95, t)


func _end_charge() -> void:
	_charge_t = -1.0
	if _charge_tween and _charge_tween.is_valid():
		_charge_tween.kill()
	if sprite != null:
		sprite.position = _base_pos
		sprite.scale = _base_scale
		sprite.modulate = Color.WHITE




func _shoot() -> void:
	if ball_scene == null:
		push_warning("Boss 4 has no Ball Scene.")
		return
	
	var origin := _muzzle_global()
	var dir := Vector2.DOWN
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null:
		dir = (player.global_position - origin).normalized()
	
	var b := ball_scene.instantiate()
	get_parent().add_child(b)
	b.global_position = origin
	if b.has_method("launch"):
		b.launch(dir, _pick(ball_speeds, _level, 300.0))
	_ball = b
	
	hit_3.play()
	
	if debug_print:
		print("boss4: level ", _level, " shot, speed ", _pick(ball_speeds, _level, 300.0))
	
	_muzzle_flash()
	_recoil()
	_smoke(origin, dir)
	var level_root := get_tree().current_scene
	if shoot_shake > 0.0 and level_root != null and level_root.has_method("shake"):
		level_root.shake(shoot_shake)
	

func _muzzle_flash() -> void:
	_glow.global_position = _muzzle_global()
	_glow.modulate = Color(1, 1, 1, 1)
	_glow.scale = Vector2.ONE * glow_size * 1.7
	var t := create_tween().set_parallel(true)
	t.tween_property(_glow, "modulate:a", 0.0, 0.22)
	t.tween_property(_glow, "scale", Vector2.ONE * glow_size * 2.3, 0.22)
	t.chain().tween_callback(func() -> void: _glow.visible = false)


func _recoil() -> void:
	if sprite == null:
		return
	sprite.scale = _base_scale * Vector2(0.94, 1.07)
	var t := create_tween()
	t.tween_property(sprite, "position", _base_pos + Vector2(0.0, -recoil_pixels), 0.05) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sprite, "position", _base_pos, 0.28) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var s := create_tween()
	s.tween_property(sprite, "scale", _base_scale, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _smoke(pos: Vector2, dir: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 8
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = 35.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 150.0
	p.scale_amount_min = 5.0
	p.scale_amount_max = 10.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.85, 0.9, 0.9, 0.8))
	ramp.set_color(1, Color(0.6, 0.65, 0.65, 0.0))
	p.color_ramp = ramp
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)


func _make_glow() -> void:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 96
	tex.height = 96
	_glow = Sprite2D.new()
	_glow.texture = tex
	_glow.self_modulate = glow_color
	_glow.z_index = 3
	_glow.visible = false
	add_child(_glow)
	_glow.global_position = _muzzle_global()
	



func _on_area_entered(area: Area2D) -> void:
	if dead:
		return
	if area.get("returned") != true:
		return
	take_damage(1)
	if area.has_method("destroy"):
		area.destroy()
	else:
		area.queue_free()
	

@warning_ignore("integer_division")
func take_damage(amount: int) -> void:
	if dead:
		return
	health = max(health - amount, 0)
	_hits += amount
	health_changed.emit(health, max_health)

	hurt_3.play()
	
	_flash()
	
	if health <= 0:
		_die()
		return
	
	var new_level := clampi(1 + _hits / maxi(hits_per_level, 1), 1, LEVELS)
	var leveled := new_level != _level
	if leveled:
		_level = new_level
		_pause_extra = level_up_pause
		level_changed.emit(_level)
	_play_hurt(leveled)
	

func _play_hurt(leveled: bool) -> void:
	_anim_token += 1
	var token := _anim_token
	if _has(anim_hurt):
		sprite.play(anim_hurt)
		sprite.frame = 0
	await get_tree().create_timer(hurt_time).timeout
	if token != _anim_token or dead or not is_inside_tree():
		return
	_show_level_anim()
	if leveled:
		_level_up_effect()


func _level_up_effect() -> void:
	if sprite == null:
		return
	var t := create_tween()
	t.tween_property(sprite, "scale", _base_scale * 1.18, 0.1) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sprite, "scale", _base_scale, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	sprite.modulate = Color(1.6, 1.6, 1.6)
	var f := create_tween()
	f.tween_property(sprite, "modulate", Color.WHITE, 0.3)


func _die() -> void:
	dead = true
	_anim_token += 1
	charge.stop()
	_end_charge()
	set_deferred("monitoring", false)
	if is_instance_valid(_ball):
		_ball.queue_free()
	if _has(anim_hurt):
		sprite.play(anim_hurt)
		sprite.frame = 0
	defeated.emit()
	await get_tree().create_timer(death_delay).timeout
	if is_inside_tree():
		queue_free()


func _flash() -> void:
	modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.15).timeout
	if is_inside_tree():
		modulate = Color.WHITE
