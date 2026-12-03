
extends CanvasLayer
class_name LevelCard

signal level_started

const FONT_PATH := "res://Assets/UI/Pixel Game.otf"

static var _seen: Dictionary = {}

@export var card_sprite: Sprite2D

@export_group("Animation")
@export_enum("Left", "Right", "Top", "Bottom") var enter_from: int = 0
@export var card_scale := Vector2.ONE
@export var slide_time: float = 0.6
@export var start_tilt_degrees: float = 12.0
@export var float_height: float = 6.0
@export var float_speed: float = 2.0
@export var sway_degrees: float = 1.5
@export var exit_time: float = 0.35

@export_group("Start")
@export var pause_level: bool = true
@export var input_delay: float = 0.4
@export_range(0.0, 1.0) var dim_amount: float = 0.0

@export_group("Prompt")
@export var show_prompt: bool = true
@export var prompt_text: String = "PRESS SPACE TO START"
@export var pixel_font: Font
@export var prompt_size: int = 36
@export var prompt_color := Color("F5EBD0")
@export var outline_color := Color("2A0A0A")
@export var prompt_gap: float = 40.0

var _screen := Vector2.ZERO
var _center := Vector2.ZERO
var _tilt := 0.0
var _can_start := false
var _started := false
var _floating := false
var _float_t := 0.0
var _dim: ColorRect
var _prompt: Label


static func forget_seen() -> void:
	_seen.clear()


func _level_key() -> String:
	var lvl: Node = owner if owner != null else get_parent()
	if lvl == null:
		return "unknown"
	return lvl.scene_file_path if lvl.scene_file_path != "" else String(lvl.name)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	if pause_level:
		get_tree().paused = true
	
	_find_card()
	
	var key := _level_key()
	if _seen.has(key):
		if card_sprite != null:
			card_sprite.queue_free()
		queue_free()
		return
	_seen[key] = true
	
	layer = 50
	
	_screen = get_viewport().get_visible_rect().size
	_center = _screen / 2.0
	
	if pixel_font == null and ResourceLoader.exists(FONT_PATH):
		pixel_font = load(FONT_PATH)
	
	if not is_ancestor_of(card_sprite):
		card_sprite.reparent(self, false)
	
	card_sprite.top_level = false
	card_sprite.z_index = 0
	card_sprite.centered = true
	card_sprite.scale = card_scale
	card_sprite.visible = false
	card_sprite.position = _offscreen(enter_from)
	
	if dim_amount > 0.0:
		_dim = ColorRect.new()
		_dim.color = Color(0, 0, 0, 0)
		_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_dim)
		move_child(_dim, 0)
		_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var waited := 0.0
	while get_tree().root.has_node("LevelTransition") and waited < 2.5:
		await get_tree().process_frame
		waited += get_process_delta_time()
	
	if not is_inside_tree():
		return
	
	_intro()


func _find_card() -> void:
	if card_sprite == null:
		var found := find_children("*", "Sprite2D", true, false)
		if not found.is_empty():
			card_sprite = found[0] as Sprite2D
	
	if card_sprite == null:
		card_sprite = Sprite2D.new()
		add_child(card_sprite)
		push_warning("LevelCard has no Sprite2D, so there is no picture. Add a Sprite2D and set it as Card Sprite.")


func _offscreen(side: int) -> Vector2:
	var half := Vector2(300, 300)
	
	if card_sprite.texture != null:
		half = card_sprite.texture.get_size() * card_scale.abs() * 0.5

	var margin := 80.0
	
	match side:
		0: return Vector2(-half.x - margin, _center.y)
		1: return Vector2(_screen.x + half.x + margin, _center.y)
		2: return Vector2(_center.x, -half.y - margin)
		_: return Vector2(_center.x, _screen.y + half.y + margin)


func _intro() -> void:
	_tilt = deg_to_rad(start_tilt_degrees) * (-1.0 if enter_from == 0 or enter_from == 2 else 1.0)
	
	card_sprite.visible = true
	card_sprite.position = _offscreen(enter_from)
	card_sprite.rotation = _tilt
	
	var t := create_tween().set_parallel(true)
	t.tween_property(card_sprite, "position", _center, slide_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(card_sprite, "rotation", 0.0, slide_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	if _dim != null:
		t.tween_property(_dim, "color:a", dim_amount, slide_time * 0.7)
	
	await t.finished
	
	if _started or not is_inside_tree():
		return
	
	card_sprite.scale = card_scale * 1.08
	
	var p := create_tween()
	p.tween_property(card_sprite, "scale", card_scale, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	_float_t = 0.0
	_floating = true
	_show_prompt()
	
	await get_tree().create_timer(input_delay, true, false, true).timeout
	_can_start = true


func _process(delta: float) -> void:
	if not _floating:
		return
	
	_float_t += delta
	card_sprite.position.y = _center.y + sin(_float_t * float_speed) * float_height
	card_sprite.rotation = sin(_float_t * float_speed * 0.7) * deg_to_rad(sway_degrees)


func _show_prompt() -> void:
	if not show_prompt:
		return
	
	_prompt = Label.new()
	_prompt.text = prompt_text
	
	if pixel_font != null:
		_prompt.add_theme_font_override("font", pixel_font)
	
	_prompt.add_theme_font_size_override("font_size", prompt_size)
	_prompt.add_theme_color_override("font_color", prompt_color)
	_prompt.add_theme_color_override("font_outline_color", outline_color)
	_prompt.add_theme_constant_override("outline_size", 10)
	_prompt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	add_child(_prompt)
	_prompt.reset_size()
	
	var card_h := 300.0
	
	if card_sprite.texture != null:
		card_h = card_sprite.texture.get_height() * absf(card_scale.y)
	
	_prompt.position = Vector2(
		(_screen.x - _prompt.size.x) / 2.0,
		_center.y + card_h / 2.0 + prompt_gap
	)
	
	var blink := create_tween().set_loops()
	blink.tween_interval(0.55)
	blink.tween_callback(_prompt.hide)
	blink.tween_interval(0.35)
	blink.tween_callback(_prompt.show)


func _input(event: InputEvent) -> void:
	if _started:
		return
	
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return
	
	if _can_start and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_start()


func _start() -> void:
	_started = true
	_can_start = false
	_floating = false
	
	if pause_level:
		get_tree().paused = false
	
	level_started.emit()
	
	if is_instance_valid(_prompt):
		_prompt.queue_free()
	
	var t := create_tween().set_parallel(true)
	t.tween_property(card_sprite, "position", _offscreen(enter_from ^ 1), exit_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_property(card_sprite, "rotation", -_tilt, exit_time)
	
	if _dim != null:
		t.tween_property(_dim, "color:a", 0.0, exit_time)
	
	await t.finished
	queue_free()


func _exit_tree() -> void:
	if pause_level and not _started:
		get_tree().paused = false
