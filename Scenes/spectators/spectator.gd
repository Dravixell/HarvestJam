extends Sprite2D



@export_group("Idle")
@export var idle_enabled: bool = true
@export var idle_height: float = 3.0
@export var idle_speed: Vector2 = Vector2(1.5, 2.5)

@export_group("Cheer")
@export var jump_min: float = 8.0
@export var jump_max: float = 26.0
@export var fast_hop: Vector2 = Vector2(0.05, 0.08)
@export var mid_hop: Vector2 = Vector2(0.10, 0.16)
@export_range(0.0, 1.0) var fast_chance: float = 0.5
@export var cheer_time_min: float = 0.5
@export var cheer_time_max: float = 2.0
@export var start_delay_max: float = 0.2

@export_group("Celebrate")
@export var celebrate_jump: Vector2 = Vector2(18.0, 48.0)
@export var celebrate_hop: Vector2 = Vector2(0.07, 0.13)
@export var celebrate_tilt_degrees: float = 10.0

var base_rotation := 0.0
var base_offset_y: float
var cheer_tween: Tween

var _idle_time := 0.0
var _idle_phase := 0.0
var _idle_speed_value := 1.0
var _count := 0


func _ready() -> void:
	base_offset_y = offset.y
	base_rotation = rotation
	add_to_group("spectators")
	
	_idle_phase = _stable(0.0) * TAU
	_idle_speed_value = lerpf(idle_speed.x, idle_speed.y, _stable(1.0))
	

func _stable(salt: float) -> float:
	var p := global_position
	return fposmod(sin(p.x * 12.9898 + p.y * 78.233 + salt * 37.719) * 43758.5453, 1.0)


func _process(delta: float) -> void:
	if not idle_enabled:
		return
	if cheer_tween != null and cheer_tween.is_valid():
		return
	
	_idle_time += delta
	offset.y = base_offset_y + sin(_idle_time * _idle_speed_value + _idle_phase) * idle_height
	

func cheer() -> void:
	if cheer_tween and cheer_tween.is_valid():
		cheer_tween.kill()
	
	offset.y = base_offset_y
	rotation = base_rotation
	_count += 1
	var s := float(_count) * 5.0
	
	var hop_range := fast_hop if _stable(s + 0.1) < fast_chance else mid_hop
	var hop := lerpf(hop_range.x, hop_range.y, _stable(s + 0.2))
	var height := lerpf(jump_min, jump_max, _stable(s + 0.3))
	var total := lerpf(cheer_time_min, cheer_time_max, _stable(s + 0.4))
	var count := maxi(int(total / (hop * 2.0)), 1)
	
	cheer_tween = create_tween()
	cheer_tween.tween_interval(_stable(s + 0.5) * start_delay_max)
	
	for i in count:
		cheer_tween.tween_property(self, "offset:y", base_offset_y - height, hop) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		cheer_tween.tween_property(self, "offset:y", base_offset_y, hop) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func celebrate(duration: float = 5.0) -> void:
	if cheer_tween and cheer_tween.is_valid():
		cheer_tween.kill()
	
	offset.y = base_offset_y
	rotation = base_rotation
	
	var hop := lerpf(celebrate_hop.x, celebrate_hop.y, _stable(11.0))
	var height := lerpf(celebrate_jump.x, celebrate_jump.y, _stable(12.0))
	var tilt := deg_to_rad(lerpf(celebrate_tilt_degrees * 0.4, celebrate_tilt_degrees, _stable(13.0)))
	var total := duration * lerpf(0.8, 1.15, _stable(14.0))
	var count := maxi(int(total / (hop * 2.0)), 1)
	var dir := 1.0 if _stable(15.0) < 0.5 else -1.0
	
	cheer_tween = create_tween()
	cheer_tween.tween_interval(_stable(16.0) * 0.3)
	
	for i in count:
		cheer_tween.tween_property(self, "offset:y", base_offset_y - height, hop) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		cheer_tween.parallel().tween_property(self, "rotation", base_rotation + tilt * dir, hop)
	
		cheer_tween.tween_property(self, "offset:y", base_offset_y, hop) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		cheer_tween.parallel().tween_property(self, "rotation", base_rotation - tilt * dir, hop)
	
	cheer_tween.tween_property(self, "rotation", base_rotation, 0.12)
