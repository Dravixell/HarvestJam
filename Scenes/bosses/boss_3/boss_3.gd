extends Area2D

signal defeated
signal phase_changed(new_phase: int)
signal health_changed(current: int, maximum: int)
signal parried(pos: Vector2)

const RACKET_PATH := "res://Assets/boss_3/tennis_anim/tennis_racket.png"

@export var ball_scene: PackedScene
@export var spiky_scene: PackedScene
@export var max_health: int = 8
@export var phase2_at_health: int = 4
@export var serve_delay: float = 1.0
@export var swing_delay: float = 0.12
@export var death_delay: float = 1.0
@export var debug_print: bool = false

@export_group("Animation Names")
@export var anim_idle: String = "normal"
@export var anim_hurt: String = "hurt"

@export_group("Intro")
@export var intro_offset := Vector2(0, -700)
@export var intro_time: float = 1.6

@export_group("Tennis Balls")
@export var max_tennis_balls: int = 2
@export var serve_again_after: float = 8.0

@export_group("Parry")
@export var parry_bounced_balls: bool = true
@export var parry_effects: bool = true
@export var new_ball_grace_frames: int = 40
@export var parry_cooldown_frames: int = 20

@export_group("Rackets")
@export var racket_texture: Texture2D
@export var racket_scale := Vector2.ONE
@export var racket_offset := Vector2(-1.005, -75.21)
@export var left_rotation_degrees: float = -121.5
@export var right_rotation_degrees: float = -225.4
@export var racket_swing_degrees: float = 60.0
@export var invert_swing: bool = false
@export var racket_z_base: int = 3
@export var start_rackets: int = 2
@export var rackets_per_step: int = 2
@export var racket_every: int = 3
@export var tennis_racket_index: int = 0

@export_group("Spiky Shots")
@export var volley_with_serve: bool = true
@export_enum("Mixed (random each volley)", "Fan", "Curtain", "Cross") var pattern: int = 2
@export var telegraph_time: float = 0.45
@export var fan_degrees: float = 70.0
@export var cross_degrees: float = 30.0
@export var spiky_speed_multiplier: float = 1.0
@export var spiky_fallback_speed: float = 250.0
@export var phase2_interval_multiplier: float = 0.65
@export var volley_interval: float = 3.5
@export var first_volley_delay: float = 2.0

@export_group("Phase 2 Body Swing")
@export var body_swing_degrees: float = 14.0
@export var body_swing_speed: float = 1.2
@export var body_swing_ramp: float = 1.5

@onready var hit_4: AudioStreamPlayer = $Hit4
@onready var hurt_4: AudioStreamPlayer = $Hurt4
@onready var sprite: AnimatedSprite2D = _find_sprite()
@onready var hand_root: Node = get_node_or_null("racket_spawn_points")
@onready var swing_place: Node2D = find_child("swingPlace", true, false) as Node2D

var health: int
var phase := 1
var dead := false

var _balls: Array = []
var _serving := false
var _empty_time := 0.0
var _since_serve := 0.0
var _intro_active := true
var _hands: Array[Marker2D] = []
var _rackets: Array[Sprite2D] = []
var _racket_tweens: Dictionary = {}
var _hits_taken := 0
var _volley_timer := 0.0
var _volleying := false
var _last_pattern := 0
var _home_global := Vector2.ZERO
var _pivot_offset := Vector2.ZERO
var _swing_time := 0.0
var _swing_amp := 0.0


func _find_sprite() -> AnimatedSprite2D:
	var found := find_children("*", "AnimatedSprite2D", true, false)
	return found[0] as AnimatedSprite2D if not found.is_empty() else null


func _ready() -> void:
	health = max_health
	add_to_group("boss")
	add_to_group("boss_3")
	monitoring = true
	set_collision_mask_value(3, true)
	
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	
	if sprite == null:
		push_warning("Boss_3 has no AnimatedSprite2D child.")
	else:
		if _has(anim_hurt):
			sprite.sprite_frames.set_animation_loop(anim_hurt, false)
		if _has(anim_idle):
			sprite.sprite_frames.set_animation_loop(anim_idle, true)
		sprite.animation_finished.connect(_on_animation_finished)
		_play_loop(anim_idle)
	
	if swing_place == null:
		push_warning("Boss_3 has no node named 'swingPlace'.")
	else:
		_pivot_offset = swing_place.global_position - global_position
	
	if racket_texture == null and ResourceLoader.exists(RACKET_PATH):
		racket_texture = load(RACKET_PATH)
	if racket_texture == null:
		push_warning("Boss_3 has no racket texture.")
	
	_collect_hands()
	_add_rackets(start_rackets, false)
	_volley_timer = first_volley_delay
	_run_intro()


func _run_intro() -> void:
	var end_pos := position
	position = end_pos + intro_offset
	set_deferred("monitoring", false)
	
	var t := create_tween()
	t.tween_property(self, "position", end_pos, intro_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await t.finished
	if not is_inside_tree() or dead:
		return
	
	_home_global = global_position
	_intro_active = false
	set_deferred("monitoring", true)
	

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


func _on_animation_finished() -> void:
	if not dead and String(sprite.animation) == anim_hurt:
		_play_loop(anim_idle)


func _body_pos() -> Vector2:
	return sprite.global_position if sprite != null else global_position


func get_effect_position() -> Vector2:
	return _body_pos()


func _is_left_hand(m: Marker2D) -> bool:
	var p := m.get_parent()
	if p != null and p != hand_root:
		var n := String(p.name).to_lower()
		if n.begins_with("left"):
			return true
		if n.begins_with("right"):
			return false
	return to_local(m.global_position).x <= to_local(_body_pos()).x


func _rank_of(m: Marker2D) -> int:
	var n := String(m.name).to_lower()
	if n.begins_with("behindfront"):
		var digits := n.trim_prefix("behindfront")
		return maxi(int(digits), 1) if digits.is_valid_int() else 1
	if n.begins_with("front"):
		return 0
	return 50 + int(to_local(m.global_position).y)


func _collect_hands() -> void:
	_hands.clear()
	if hand_root == null:
		push_warning("Boss_3 needs a child named 'racket_spawn_points'.")
		return
	
	var left_list: Array[Marker2D] = []
	var right_list: Array[Marker2D] = []
	
	for c in hand_root.find_children("*", "Marker2D", true, false):
		var m := c as Marker2D
		if m == null:
			continue
		m.set_meta("rank", _rank_of(m))
		if _is_left_hand(m):
			left_list.append(m)
		else:
			right_list.append(m)

	var by_rank := func(a: Marker2D, b: Marker2D) -> bool:
		return int(a.get_meta("rank")) < int(b.get_meta("rank"))
	
	left_list.sort_custom(by_rank)
	right_list.sort_custom(by_rank)
	
	for i in maxi(left_list.size(), right_list.size()):
		if i < left_list.size():
			_hands.append(left_list[i])
		if i < right_list.size():
			_hands.append(right_list[i])


func _tennis_racket() -> Sprite2D:
	if _rackets.is_empty():
		return null
	var r := _rackets[clampi(tennis_racket_index, 0, _rackets.size() - 1)]
	return r if is_instance_valid(r) else null


func _shooters() -> Array[Sprite2D]:
	var list: Array[Sprite2D] = []
	var tennis := _tennis_racket()
	for r in _rackets:
		if is_instance_valid(r) and r != tennis:
			list.append(r)
	return list


func _racket_center(r: Sprite2D) -> Vector2:
	return r.to_global(r.offset)


func _new_racket_tween(r: Sprite2D) -> Tween:
	var old = _racket_tweens.get(r)
	if old is Tween and old.is_valid():
		old.kill()
	var t := create_tween()
	_racket_tweens[r] = t
	return t


func _add_rackets(count: int, animate: bool = true) -> void:
	for i in count:
		var idx := _rackets.size()
		if idx >= _hands.size():
			return
	
		var hand := _hands[idx]
		var left := _is_left_hand(hand)
		var rest := deg_to_rad(left_rotation_degrees if left else right_rotation_degrees)
		var dir := -1.0 if left else 1.0
		if invert_swing:
			dir = -dir
	
		var r := Sprite2D.new()
		r.texture = racket_texture
		r.offset = racket_offset
		r.rotation = rest
		r.scale = racket_scale
		r.z_index = racket_z_base - mini(int(hand.get_meta("rank", 0)), 8)
		r.set_meta("rest", rest)
		r.set_meta("dir", dir)
		r.set_meta("left", left)
		hand.add_child(r)
		_rackets.append(r)
	
		if animate:
			r.scale = Vector2.ZERO
			_new_racket_tween(r).tween_property(r, "scale", racket_scale, 0.3) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _count_hit() -> void:
	_hits_taken += 1
	if racket_every > 0 and _hits_taken % racket_every == 0:
		_add_rackets(rackets_per_step)
	

func _swing_racket(r: Sprite2D) -> void:
	if r == null or not is_instance_valid(r):
		return
	var rest: float = r.get_meta("rest")
	var dir: float = r.get_meta("dir")
	var t := _new_racket_tween(r)
	t.tween_property(r, "rotation", rest + dir * deg_to_rad(racket_swing_degrees), 0.07)
	t.parallel().tween_property(r, "modulate", Color.WHITE, 0.07)
	t.tween_property(r, "rotation", rest, 0.25) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _telegraph(r: Sprite2D) -> void:
	if r == null or not is_instance_valid(r):
		return
	var rest: float = r.get_meta("rest")
	var dir: float = r.get_meta("dir")
	var t := _new_racket_tween(r)
	t.set_parallel(true)
	t.tween_property(r, "modulate", Color(1.0, 0.45, 0.4), telegraph_time)
	t.tween_property(r, "rotation", rest - dir * deg_to_rad(25.0), telegraph_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _intro_active:
		return
	
	if phase == 2 or _swing_amp > 0.001:
		_swing_time += delta
		_apply_body_swing()
	
	if dead:
		return
	
	_update_serving(delta)
	
	if not volley_with_serve and not _volleying:
		_volley_timer -= delta
		if _volley_timer <= 0.0:
			_fire_volley()


func _apply_body_swing() -> void:
	var angle := sin(_swing_time * body_swing_speed) * deg_to_rad(_swing_amp)
	var pivot := _home_global + _pivot_offset
	global_position = pivot + (_home_global - pivot).rotated(angle)
	rotation = angle


func _phase_speed() -> float:
	return phase2_interval_multiplier if phase == 2 else 1.0


func _update_serving(delta: float) -> void:
	_since_serve += delta
	_balls = _balls.filter(func(b) -> bool: return is_instance_valid(b) and not b.is_queued_for_deletion())
	
	if _serving:
		return
	
	if _balls.is_empty():
		_empty_time += delta
		if _empty_time >= serve_delay * _phase_speed():
			serve()
	else:
		_empty_time = 0.0
		if _balls.size() < max_tennis_balls and _since_serve >= serve_again_after * _phase_speed():
			serve()


func serve() -> void:
	if _serving or dead or _intro_active:
		return
	
	_serving = true
	_empty_time = 0.0
	_since_serve = 0.0
	
	var racket := _tennis_racket()
	var shooters := _shooters()
	var with_volley := volley_with_serve and not shooters.is_empty()
	
	if with_volley:
		for r in shooters:
			_telegraph(r)
		_telegraph(racket)
		await get_tree().create_timer(telegraph_time).timeout
		if not is_inside_tree() or dead:
			_serving = false
			return
	
	for r in shooters:
		_swing_racket(r)
	_swing_racket(racket)
	
	await get_tree().create_timer(swing_delay).timeout
	_serving = false
	if not is_inside_tree() or dead:
		return
	
	hit_4.play()
	
	var ball: Ball = ball_scene.instantiate()
	ball.position = _racket_center(racket) if racket != null else _body_pos()
	ball.set_meta("born_frame", Engine.get_physics_frames())
	get_parent().add_child(ball)
	_balls.append(ball)
	
	if with_volley:
		var list: Array[Sprite2D] = []
		for r in shooters:
			if is_instance_valid(r):
				list.append(r)
		list.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool: return a.global_position.x < b.global_position.x)
		var dirs := _directions(list, _pick_pattern())
		var spd := maxf(ball.speed, 1.0) * spiky_speed_multiplier
		for i in list.size():
			_spawn_spiky(list[i], dirs[i], spd)


func _pick_pattern() -> int:
	if pattern != 0:
		return pattern
	var options: Array[int] = [1, 2, 3]
	options.erase(_last_pattern)
	_last_pattern = options.pick_random()
	return _last_pattern


func _directions(shooters: Array[Sprite2D], p: int) -> Array[Vector2]:
	var dirs: Array[Vector2] = []
	var n := shooters.size()
	
	for i in n:
		var d := Vector2.DOWN
		match p:
			1:
				var t := 0.5 if n == 1 else float(i) / float(n - 1)
				d = Vector2.DOWN.rotated(deg_to_rad(lerpf(fan_degrees * 0.5, -fan_degrees * 0.5, t)))
			3:
				var left: bool = shooters[i].get_meta("left")
				d = Vector2.DOWN.rotated(deg_to_rad(-cross_degrees if left else cross_degrees))
		dirs.append(d)
	
	return dirs


func _spawn_spiky(r: Sprite2D, dir: Vector2, spd: float) -> void:
	if spiky_scene == null or not is_instance_valid(r):
		return
	var pos := _racket_center(r)
	var s = spiky_scene.instantiate()
	get_parent().add_child(s)
	s.global_position = pos
	if s.has_method("launch"):
		s.launch(dir, spd)
	

func _spiky_speed() -> float:
	var s := spiky_fallback_speed
	for i in range(_balls.size() - 1, -1, -1):
		if is_instance_valid(_balls[i]):
			s = maxf(_balls[i].speed, 1.0)
			break
	return s * spiky_speed_multiplier


func _fire_volley() -> void:
	_volleying = true
	var shooters := _shooters()
	
	if shooters.is_empty():
		_volleying = false
		_volley_timer = volley_interval * _phase_speed()
		return
	
	shooters.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool: return a.global_position.x < b.global_position.x)
	var dirs := _directions(shooters, _pick_pattern())
	
	for r in shooters:
		_telegraph(r)
	
	await get_tree().create_timer(telegraph_time).timeout
	if not is_inside_tree() or dead:
		_volleying = false
		return
	
	hit_4.play()

	var spd := _spiky_speed()
	for i in shooters.size():
		_swing_racket(shooters[i])
		_spawn_spiky(shooters[i], dirs[i], spd)
	
	_volleying = false
	_volley_timer = volley_interval * _phase_speed()


func _on_area_entered(area: Area2D) -> void:
	var ball := area as Ball
	if dead or _intro_active or ball == null:
		return
	
	if debug_print:
		print("boss3: ball touched, returned = ", ball.returned)
	
	if ball.returned:
		ball.queue_free()
		take_damage(1)
		return
	
	if not parry_bounced_balls:
		return
	
	var now := Engine.get_physics_frames()
	if now - int(ball.get_meta("born_frame", -9999)) < new_ball_grace_frames:
		return
	if now - int(ball.get_meta("parry_frame", -9999)) < parry_cooldown_frames:
		return
	if ball.velocity.dot(_body_pos() - ball.global_position) <= 0.0:
		return
	
	_parry_bounced(ball)


func _parry_bounced(ball: Ball) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	
	hit_4.play()
	ball.set_meta("parry_frame", Engine.get_physics_frames())
	
	var spd := ball.velocity.length()
	ball.send_to(player.global_position)
	ball.velocity = ball.velocity.normalized() * spd
	
	if not _serving:
		_swing_racket(_tennis_racket())
	if parry_effects:
		parried.emit(ball.global_position)


func take_damage(amount: int) -> void:
	if dead:
		return
	
	hurt_4.play()
	
	health = max(health - amount, 0)
	health_changed.emit(health, max_health)
	_play_once(anim_hurt)
	_flash()
	
	if health > 0:
		_count_hit()
	
	if health <= 0:
		_die()
	elif phase == 1 and health <= phase2_at_health:
		_start_phase_2()


func _start_phase_2() -> void:
	phase = 2
	phase_changed.emit(phase)
	_swing_time = 0.0
	
	var t := create_tween()
	t.tween_method(func(v: float) -> void: _swing_amp = v, _swing_amp, body_swing_degrees, body_swing_ramp) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	

func _die() -> void:
	dead = true
	set_deferred("monitoring", false)
	
	for t in _racket_tweens.values():
		if t is Tween and t.is_valid():
			t.kill()
	
	var settle := create_tween()
	settle.tween_method(func(v: float) -> void: _swing_amp = v, _swing_amp, 0.0, 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	
	var fade := create_tween().set_parallel(true)
	for r in _rackets:
		if is_instance_valid(r):
			fade.tween_property(r, "modulate:a", 0.0, 0.4)
	
	defeated.emit()
	await get_tree().create_timer(death_delay).timeout
	if is_inside_tree():
		queue_free()


func _flash() -> void:
	modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.15).timeout
	if is_inside_tree():
		modulate = Color.WHITE
	
