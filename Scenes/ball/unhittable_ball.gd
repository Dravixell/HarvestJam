extends Area2D
class_name UnhittableBall

@export var speed: float = 420.0
@export var damage: int = 1
@export_range(1, 16) var wall_layer: int = 5
@export var wall_check_radius: float = 20.0
@export var lose_margin: float = 300.0
@export var pop_color := Color("7A3FA0")

@export_group("Spin")
@export var spin_speed: float = 10.0
@export var spin_random: float = 0.3
@export var random_direction: bool = true

var velocity := Vector2.ZERO

var _dead := false
var _spin := 0.0
var _sprite: Sprite2D


func _ready() -> void:
	add_to_group("hazards")
	collision_layer = 1 << 3
	collision_mask = 1 << 1
	monitoring = true
	monitorable = false
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	if _sprite == null:
		push_warning("UnhittableBall needs a Sprite2D child named 'Sprite2D'.")
	else:
		_sprite.rotation = randf() * TAU
	
	_spin = spin_speed * randf_range(1.0 - spin_random, 1.0 + spin_random)
	if random_direction and randf() < 0.5:
		_spin = -_spin
	
	if velocity == Vector2.ZERO:
		velocity = Vector2.DOWN * speed


func launch(dir: Vector2, spd: float = -1.0) -> void:
	if spd > 0.0:
		speed = spd
	velocity = dir.normalized() * speed
	

func _physics_process(delta: float) -> void:
	if _dead:
		return
	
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
			_destroy(result.position)
			return
	
	position += motion

	if not get_viewport_rect().grow(lose_margin).has_point(global_position):
		queue_free()


func _process(delta: float) -> void:
	if _dead or delta <= 0.0 or _sprite == null:
		return
	_sprite.rotation += _spin * delta
	

func _on_body_entered(body: Node2D) -> void:
	if _dead:
		return
	var player := body as Player
	if player == null or player.invincible:
		return
	player.take_damage(damage)
	_destroy(global_position)
	

func _destroy(pos: Vector2) -> void:
	if _dead:
		return
	_dead = true
	set_deferred("monitoring", false)
	hide()
	_puff(pos)
	queue_free()


func _puff(pos: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 8
	p.lifetime = 0.3
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 100.0
	p.initial_velocity_max = 240.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	
	var ramp := Gradient.new()
	ramp.set_color(0, pop_color)
	ramp.set_color(1, Color(pop_color.r, pop_color.g, pop_color.b, 0.0))
	p.color_ramp = ramp
	
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.2).timeout.connect(p.queue_free)
