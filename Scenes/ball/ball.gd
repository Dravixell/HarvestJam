extends Area2D
class_name Ball

var start_speed := 250.0
var max_speed := 1200.0
var speed_inc := 50.0

@export_group("Bounce")
@export_range(1, 16) var wall_layer: int = 5
@export var bounce_radius: float = 16.0
@export var bounce_pop: float = 1.15
@export_range(0.0, 0.8) var min_vertical: float = 0.25
@export var wall_sparks: bool = true
@export var lose_margin: float = 400.0

@export_group("Hit")
@export_range(0.0, 1.0) var keep_incoming_speed: float = 0.85

@export_group("Look")
@export var fast_tint := Color(1.0, 0.45, 0.3)
@export var spin_base := 3.0
@export var spin_per_speed := 0.006
@export var bob_height := 4.0
@export var bob_speed := 8.0

@export_group("Shadow")
@export var shadow_offset := Vector2(0, 34)
@export var shadow_alpha := 0.3
@export var shadow_squash := 0.45

@export_group("Trail")
@export var trail_min_points := 4
@export var trail_max_points := 22
@export var trail_width := 20.0

var speed: float
var velocity := Vector2.ZERO
var returned := false

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D

var _base_scale := Vector2.ONE
var _base_pos := Vector2.ZERO
var _shadow: Sprite2D
var _trail: Line2D
var _trail_gradient: Gradient
var _pop_tween: Tween
var _spin_dir := 1.0
var _time := 0.0
var _curve_rate := 0.0
var _curve_time_left := 0.0




func _ready() -> void:
	speed = start_speed
	var player := get_tree().get_first_node_in_group("player")
	if player:
		send_to(player.global_position)
	else:
		velocity = Vector2.DOWN * speed
	
	if sprite == null:
		push_warning("Ball needs a Sprite2D child named 'Sprite2D'.")
		set_process(false)
		return
	_base_scale = sprite.scale
	_base_pos = sprite.position
	_make_shadow()
	_make_trail()
	

func _physics_process(delta: float) -> void:
	if _curve_time_left > 0.0:
		velocity = velocity.rotated(_curve_rate * minf(delta, _curve_time_left))
		_curve_time_left -= delta
	
	var motion := velocity * delta
	if not _try_bounce(motion):
		position += motion
	
	if not get_viewport_rect().grow(lose_margin).has_point(global_position):
		queue_free()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	var t := _speed_t()
	
	if absf(velocity.x) > 10.0:
		_spin_dir = signf(velocity.x)
	sprite.rotation += (spin_base + velocity.length() * spin_per_speed) * delta * _spin_dir
	sprite.modulate = Color.WHITE.lerp(fast_tint, t)
	
	var h := sin(_time * bob_speed) * bob_height
	sprite.position = _base_pos + Vector2(0, -h)
	_shadow.scale = _base_scale * Vector2(1.0, shadow_squash) * (1.0 - h * 0.02)
	
	_update_trail(t)


func _try_bounce(motion: Vector2) -> bool:
	if velocity == Vector2.ZERO:
		return false
	
	var dir := velocity.normalized()
	var query := PhysicsRayQueryParameters2D.create(
		global_position,
		global_position + motion + dir * bounce_radius,
		1 << (wall_layer - 1)
	)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	
	var result := get_world_2d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return false
	
	var n: Vector2 = result.normal
	if n == Vector2.ZERO:
		n = -dir
	elif velocity.dot(n) >= 0.0:
		return false
	
	var old_speed := velocity.length()
	velocity = velocity.bounce(n)
	_keep_vertical(old_speed)
	global_position = result.position + n * bounce_radius
	_curve_time_left = 0.0
	if returned and velocity.y > 0.0:
		returned = false
	
	_pop(bounce_pop)
	if wall_sparks:
		_emit(result.position, 6, 0.25, Vector2(90, 200), Vector2(3, 6),
				Color(1, 1, 1, 0.9), Color(1, 1, 1, 0), n, 55.0)
	return true


func _keep_vertical(old_speed: float) -> void:
	var min_vy := old_speed * min_vertical
	if absf(velocity.y) >= min_vy:
		return
	var dir_y := signf(velocity.y)
	if dir_y == 0.0:
		dir_y = -1.0 if returned else 1.0
	velocity.y = dir_y * min_vy
	velocity = velocity.normalized() * old_speed


func send_to(target: Vector2) -> void:
	returned = false
	_curve_time_left = 0.0
	velocity = (target - global_position).normalized() * speed


func send_curved(target: Vector2, bend_degrees: float, spd: float = -1.0) -> void:
	returned = false
	var s := spd if spd > 0.0 else speed
	var to := target - global_position
	var bend := deg_to_rad(bend_degrees)
	_curve_time_left = maxf(to.length(), 1.0) / s
	_curve_rate = bend / _curve_time_left
	velocity = to.normalized().rotated(-bend / 2.0) * s


func hit(target: Vector2) -> void:
	if returned:
		return
	returned = true
	_curve_time_left = 0.0
	
	var incoming := velocity.length()
	speed_up()
	var out_speed := clampf(maxf(speed, incoming * keep_incoming_speed), speed, max_speed)
	
	var dir := (target - global_position).normalized()
	if dir.y > -0.2:
		dir.y = -0.2
		dir = dir.normalized()
	velocity = dir * out_speed
	
	_pop(1.5)
	_emit(global_position, 10, 0.35, Vector2(140, 280), Vector2(4, 8),
			Color(1, 1, 0.7, 1), Color(1, 0.6, 0.2, 0))


func speed_up() -> void:
	speed = minf(speed + speed_inc, max_speed)
	_pop(1.25)


func _on_body_entered(body: Node2D) -> void:
	if body is Player and not returned:
		body.take_damage(1)
		queue_free()


func _speed_t() -> float:
	return clampf(inverse_lerp(start_speed, max_speed, maxf(speed, velocity.length())), 0.0, 1.0)


func _make_shadow() -> void:
	_shadow = Sprite2D.new()
	_shadow.texture = sprite.texture
	_shadow.scale = _base_scale * Vector2(1.0, shadow_squash)
	_shadow.modulate = Color(0, 0, 0, shadow_alpha)
	_shadow.position = shadow_offset
	_shadow.show_behind_parent = true
	add_child(_shadow)


func _make_trail() -> void:
	_trail = Line2D.new()
	_trail.top_level = true
	_trail.show_behind_parent = true
	_trail.width = trail_width
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 0.0))
	taper.add_point(Vector2(1.0, 1.0))
	_trail.width_curve = taper
	
	_trail_gradient = Gradient.new()
	_trail.gradient = _trail_gradient
	_set_trail_color(Color(1, 1, 0.6))
	add_child(_trail)


func _set_trail_color(c: Color) -> void:
	_trail_gradient.set_color(0, Color(c.r, c.g, c.b, 0.0))
	_trail_gradient.set_color(1, Color(c.r, c.g, c.b, 0.55))


func _update_trail(t: float) -> void:
	_trail.add_point(global_position)
	var max_points := int(lerpf(trail_min_points, trail_max_points, t))
	while _trail.get_point_count() > max_points:
		_trail.remove_point(0)
	if velocity.length() < 5.0 and _trail.get_point_count() > 1:
		_trail.remove_point(0)
	_set_trail_color(Color(1, 1, 0.6).lerp(fast_tint, t))


func _pop(amount: float) -> void:
	if sprite == null:
		return
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	sprite.scale = _base_scale * amount
	_pop_tween = create_tween()
	_pop_tween.tween_property(sprite, "scale", _base_scale, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _emit(pos: Vector2, amount: int, life: float, speeds: Vector2, sizes: Vector2,
		from: Color, to: Color, dir := Vector2.RIGHT, spread := 180.0) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = spread
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speeds.x
	p.initial_velocity_max = speeds.y
	p.scale_amount_min = sizes.x
	p.scale_amount_max = sizes.y
	
	var ramp := Gradient.new()
	ramp.set_color(0, from)
	ramp.set_color(1, to)
	p.color_ramp = ramp
	
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)
