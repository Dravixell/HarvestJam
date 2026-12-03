extends Area2D

@export var speed: float = 400.0
@export var damage: int = 1
@export_range(1, 16) var wall_layer: int = 5
@export var wall_check_radius: float = 18.0
@export var lose_margin: float = 300.0

@export_group("When You Hit It")
@export var return_min_speed: float = 700.0
@export var return_speed_factor: float = 1.0
@export var hit_padding: float = 14.0

@export_group("Look")
@export var spin_speed: float = 9.0
@export var spawn_pop_time: float = 0.18
@export var pop_color := Color("21E6B0")
@export var trail_color := Color("21E6B0")
@export var returned_color := Color("FFF3A8")

@export_group("Shadow")
@export var shadow_offset := Vector2(0, 30)
@export var shadow_alpha: float = 0.28
@export var shadow_squash: float = 0.45

@export_group("Trail")
@export var trail_points: int = 14
@export var trail_width: float = 16.0

var velocity := Vector2.ZERO
var returned := false

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D

var _dead := false
var _base_scale := Vector2.ONE
var _pop_tween: Tween
var _shadow: Sprite2D
var _trail: Line2D
var _trail_gradient: Gradient


func _ready() -> void:
	add_to_group("hazards")
	collision_layer = 1 << 2
	collision_mask = 1 << 1
	monitoring = true
	monitorable = true
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	
	if sprite == null:
		push_warning("boss_4_ball needs a Sprite2D child named 'Sprite2D'.")
		return
	_base_scale = sprite.scale
	_make_shadow()
	_make_trail(trail_color)
	_spawn_pop()
	


func launch(dir: Vector2, spd: float = -1.0) -> void:
	if spd > 0.0:
		speed = spd
	velocity = dir.normalized() * speed



func hit(target: Vector2) -> void:
	if returned or _dead:
		return
	returned = true
	var dirc := (target - global_position).normalized()
	if dirc.y > -0.2:
		dirc.y = -0.2
		dirc = dirc.normalized()
	velocity = dirc * maxf(velocity.length() * return_speed_factor, return_min_speed)
	_pop(1.5)
	_burst(global_position, Color.WHITE, 8)
	_set_trail_color(returned_color)
	


func _swing_reaches_me(player: Node) -> bool:
	var coli := player.get_node_or_null("Swing_area/Swing_coli") as CollisionShape2D
	if coli == null or coli.disabled or coli.shape == null:
		return false
	var local: Vector2 = coli.global_transform.affine_inverse() * global_position
	var s := coli.shape
	if s is RectangleShape2D:
		var half: Vector2 = s.size * 0.5
		return absf(local.x) <= half.x + hit_padding and absf(local.y) <= half.y + hit_padding
	if s is CircleShape2D:
		return local.length() <= s.radius + hit_padding
	return global_position.distance_to(coli.global_position) <= 100.0 + hit_padding
	

func _physics_process(delta: float) -> void:
	if _dead:
		return
	
	
	if not returned:
		var player := get_tree().get_first_node_in_group("player")
		if player != null and _swing_reaches_me(player):
			hit(get_global_mouse_position())
			if player.has_signal("ball_hit"):
				player.ball_hit.emit(global_position)
	
	var motion := velocity * delta
	if velocity != Vector2.ZERO:
		var query := PhysicsRayQueryParameters2D.create(
			global_position,
			global_position + motion + velocity.normalized() * wall_check_radius,
			1 << (wall_layer - 1)
		)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = [get_rid()]
		var result := get_world_2d().direct_space_state.intersect_ray(query)
		if not result.is_empty():
			destroy(result.position)
			return
	
	position += motion

	if not get_viewport_rect().grow(lose_margin).has_point(global_position):
		queue_free()


func _process(delta: float) -> void:
	if _dead or delta <= 0.0 or sprite == null:
		return
	sprite.rotation += spin_speed * delta * (1.0 if velocity.x >= 0.0 else -1.0)
	_update_trail()
	

func _on_body_entered(body: Node2D) -> void:
	if _dead or returned:
		return
	var p := body as Player
	if p == null:
		return
	if p.invincible:
		return
	p.take_damage(damage)
	destroy()


func destroy(at: Vector2 = Vector2.INF) -> void:
	if _dead:
		return
	_dead = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	var pos := global_position if at == Vector2.INF else at
	_burst(pos, pop_color, 10)
	hide()
	queue_free()




func _spawn_pop() -> void:
	sprite.scale = _base_scale * 0.3
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	_pop_tween = create_tween()
	_pop_tween.tween_property(sprite, "scale", _base_scale, spawn_pop_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	

func _pop(amount: float) -> void:
	if sprite == null:
		return
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	sprite.scale = _base_scale * amount
	_pop_tween = create_tween()
	_pop_tween.tween_property(sprite, "scale", _base_scale, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _make_shadow() -> void:
	_shadow = Sprite2D.new()
	_shadow.texture = sprite.texture
	_shadow.scale = _base_scale * Vector2(1.0, shadow_squash)
	_shadow.modulate = Color(0, 0, 0, shadow_alpha)
	_shadow.position = shadow_offset
	_shadow.show_behind_parent = true
	add_child(_shadow)


func _make_trail(color: Color) -> void:
	_trail = Line2D.new()
	_trail.top_level = true
	_trail.show_behind_parent = true
	_trail.width = trail_width
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(1.0, 1.0))
	_trail.width_curve = curve
	
	_trail_gradient = Gradient.new()
	_trail.gradient = _trail_gradient
	_set_trail_color(color)
	add_child(_trail)


func _set_trail_color(c: Color) -> void:
	if _trail_gradient == null:
		return
	_trail_gradient.set_color(0, Color(c.r, c.g, c.b, 0.0))
	_trail_gradient.set_color(1, Color(c.r, c.g, c.b, 0.6))


func _update_trail() -> void:
	if _trail == null:
		return
	_trail.add_point(global_position)
	while _trail.get_point_count() > trail_points:
		_trail.remove_point(0)


func _burst(pos: Vector2, color: Color, amount: int) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.3
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 110.0
	p.initial_velocity_max = 250.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	ramp.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = ramp
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.2).timeout.connect(p.queue_free)
