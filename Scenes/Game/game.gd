extends Node2D

@export var bar_fade_time: float = 0.8

@export_group("Win Screen")
@export var boss_name: String = "DAVE"
@export_file("*.tscn") var next_level: String

var win_delay: float = 1.0
var celebrate_time: float = 5.0
var title_size: int = 80
var prompt_size: int = 36
var win_color := Color(1.0, 0.85, 0.2)
var prompt_color := Color("F5EBD0")

@export_group("Spectator Audio")
@export var boss_1_cheer_volume: float = 0.0
@export var boss_2_cheer_volume: float = -8.0
@export var boss_3_cheer_volume: float = -25.0
@export var boss_4_cheer_volume: float = -20.0
@export var boss_5_cheer_volume: float = -20.0





@export_group("Lose Screen")
@export var lose_title: String = "YOU LOST!"
@export var lose_prompt: String = "PRESS SPACE TO RETRY"
@export var lose_lines: Array[String] = [
	"NET LOSS!",
	"YOU GOT SERVED!",
	"LOVE MEANS NOTHING...",
	"THE BALL WON THIS ONE.",
	"OUCH. JUST OUCH.",
	"TENNIS IS HARD.",
	"ITS NOT THAT HARD...",
	"TRY NOT GETTING HIT.",
]
@export var lose_delay: float = 1.0
@export var lose_color := Color(1.0, 0.4, 0.45)
@export var line_size: int = 32

@export_group("Hit Stop")
@export var stop_boss_hit: float = 0.1
@export var stop_player_hit: float = 0.12
@export var stop_boss_final: float = 0.25
@export_range(0.0, 1.0) var stop_time_scale: float = 0.0



@export_group("Screen Shake")
@export var shake_player_swing: float = 4.0
@export var shake_parry: float = 5.0
@export var shake_boss_hit: float = 12.0
@export var shake_player_hit: float = 10.0
@export var shake_boss_final: float = 18.0
@export var shake_time: float = 0.25

@export_group("Feedback")
@export var pixel_font: Font
@export var text_size: int = 48
@export var text_size_big: int = 72
@export var outline_color := Color("2A0A0A")
@export var swing_arc_radius: float = 95.0



var text_color_hit := Color(1.0, 0.85, 0.2)
var text_color_parry := Color(0.45, 0.9, 1.0)
var text_color_hurt := Color(1.0, 0.4, 0.45)
var fx_steps: int = 4

const FONT_PATH := "res://Assets/UI/Pixel Game.otf"


var continue_text: String = "PRESS SPACE TO CONTINUE"
var final_text: String = "PRESS SPACE TO PLAY AGAIN"


var dead := false
var won := false
var boss: Node
var win_ready := false
var lose_ready := false
var win_layer: CanvasLayer
var stop_id := 0
var shake_tween: Tween
var flash_tween: Tween
var base_position := Vector2.ZERO
var flash_rect: ColorRect

@onready var health_bar: TextureProgressBar = $CanvasLayer/healthBar
@onready var player: Player = $player

@onready var cheering_no_toot: AudioStreamPlayer = $CheeringNoToot
@onready var cheering: AudioStreamPlayer = $Cheering


func _ready() -> void:
	Engine.time_scale = 1.0
	base_position = position
	
	if pixel_font == null and ResourceLoader.exists(FONT_PATH):
		pixel_font = load(FONT_PATH)
	
	_make_flash_layer()
	
	player.died.connect(_on_death)
	player.lives_changed.connect(_on_player_hurt)
	player.ball_hit.connect(_on_player_hit_ball)
	player.swung.connect(_on_player_swung)
	
	boss = _find_boss()
	
	if boss == null:
		push_error("game.gd: no boss found. Add the boss node to the group 'boss'.")
		return
	
	_set_spectator_audio_volume()
	
	boss.defeated.connect(_on_boss_defeated)
	boss.health_changed.connect(_on_boss_hurt)
	boss.parried.connect(_on_boss_parried)


func _find_boss() -> Node:
	var found_boss := get_tree().get_first_node_in_group("boss")
	
	if found_boss:
		return found_boss
	
	for child in get_children():
		if child.has_signal("defeated"):
			return child
	
	return null


func _set_spectator_audio_volume() -> void:
	var volume := boss_1_cheer_volume
	
	if boss.is_in_group("boss_2"):
		volume = boss_2_cheer_volume
	elif boss.is_in_group("boss_3"):
		volume = boss_3_cheer_volume
	elif boss.is_in_group("boss_4"):
		volume = boss_4_cheer_volume
	elif boss.is_in_group("boss_5"):
		volume = boss_5_cheer_volume
	
	cheering_no_toot.volume_db = volume
	cheering.volume_db = volume



func _on_player_swung(origin: Vector2, direction: Vector2) -> void:
	_swing_arc(origin, direction)


func _on_player_hit_ball(pos: Vector2) -> void:
	shake(shake_player_swing)
	_ring(pos, Color.WHITE, 20.0, 2.0, 0.2)


func _on_boss_parried(pos: Vector2) -> void:
	shake(shake_parry)
	_ring(pos, text_color_parry, 30.0, 2.2, 0.26)
	_burst(pos, text_color_parry, 6)
	_popup("PARRY!", pos + Vector2(0, -100), text_color_parry, text_size)


func _on_boss_hurt(current: int, _maximum: int) -> void:
	var pos: Vector2 = boss.global_position if is_instance_valid(boss) else Vector2(742, 150)
	var is_final := current <= 0
	
	get_tree().call_group("spectators", "cheer")
	
	cheering.stop()
	cheering_no_toot.play()
	
	hit_stop(stop_boss_final if is_final else stop_boss_hit)
	shake(shake_boss_final if is_final else shake_boss_hit)
	screen_flash(Color(1, 1, 1, 0.4 if is_final else 0.18), 0.2)
	_starburst(pos, Color(1.0, 0.85, 0.2), 120.0 if is_final else 80.0, 0.3)
	_burst(pos, Color(1.0, 0.85, 0.2), 14 if is_final else 8)
	
	var hit_text: String = "K.O.!" if is_final else ["POW!", "BAM!", "WHAM!", "BONK!"].pick_random()
	_popup(hit_text, pos + Vector2(0, -120), text_color_hit, text_size_big if is_final else text_size + 8)


func _on_player_hurt(_current: int) -> void:
	var pos := player.global_position
	
	hit_stop(stop_player_hit)
	shake(shake_player_hit)
	screen_flash(Color(1.0, 0.1, 0.1, 0.3), 0.3)
	_ring(pos, text_color_hurt, 30.0, 2.4, 0.3)
	_popup("OUCH!", pos + Vector2(0, -90), text_color_hurt, text_size)



func _on_death() -> void:
	if dead or won:
		return
	
	dead = true
	
	_clear_balls()
	
	if is_instance_valid(boss):
		boss.set("dead", true)
		boss.set_deferred("monitoring", false)
	
	await get_tree().create_timer(lose_delay, true, false, true).timeout
	
	if is_inside_tree():
		_show_lose_screen()


func _show_lose_screen() -> void:
	var screen := get_viewport().get_visible_rect().size
	
	win_layer = CanvasLayer.new()
	win_layer.layer = 30
	add_child(win_layer)
	
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.0, 0.03, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_layer.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var dim_tween := create_tween()
	dim_tween.set_ignore_time_scale(true)
	dim_tween.tween_property(dim, "color:a", 0.6, 0.4)
	
	var title := _pixel_label(lose_title.to_upper(), title_size, lose_color, 14)
	win_layer.add_child(title)
	title.reset_size()
	
	var title_y := screen.y * 0.38
	var final_y := title_y - title.size.y / 2.0
	
	title.position = Vector2((screen.x - title.size.x) / 2.0, final_y - 110.0)
	title.modulate.a = 0.0
	
	var drop := create_tween().set_parallel(true)
	drop.set_ignore_time_scale(true)
	
	drop.tween_property(title, "position:y", final_y, 0.5) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	
	drop.tween_property(title, "modulate:a", 1.0, 0.12)
	
	await get_tree().create_timer(0.3, true, false, true).timeout
	
	if not is_inside_tree():
		return
	
	shake(7.0)
	
	await get_tree().create_timer(0.35, true, false, true).timeout

	if not is_inside_tree():
		return
	
	var line_bottom := title_y + title.size.y / 2.0
	
	if not lose_lines.is_empty():
		var line_text: String = lose_lines.pick_random()
		var line := _pixel_label(line_text, line_size, prompt_color, 10)
	
		win_layer.add_child(line)
		line.reset_size()
		line.position = Vector2((screen.x - line.size.x) / 2.0, line_bottom + 24.0)
		line.modulate.a = 0.0
	
		var fade := create_tween()
		fade.set_ignore_time_scale(true)
		fade.tween_property(line, "modulate:a", 1.0, 0.3)
	
		line_bottom += 24.0 + line.size.y
	
	await get_tree().create_timer(0.5, true, false, true).timeout
	
	if not is_inside_tree():
		return
	
	var prompt := _pixel_label(lose_prompt, prompt_size, prompt_color, 10)
	win_layer.add_child(prompt)
	prompt.reset_size()
	prompt.position = Vector2((screen.x - prompt.size.x) / 2.0, line_bottom + 60.0)
	
	var blink := create_tween().set_loops()
	blink.set_ignore_time_scale(true)
	blink.tween_interval(0.55)
	blink.tween_callback(prompt.hide)
	blink.tween_interval(0.35)
	blink.tween_callback(prompt.show)
	
	lose_ready = true



func _on_boss_defeated() -> void:
	if won or dead:
		return
	
	won = true
	
	_fade_out_health_bar()
	_clear_balls()
	
	player.invincible = true
	
	get_tree().call_group("spectators", "celebrate", celebrate_time)
	
	cheering_no_toot.stop()
	cheering.play()
	
	await get_tree().create_timer(win_delay, true, false, true).timeout
	
	if is_inside_tree():
		_show_win_screen()


func _clear_balls() -> void:
	for c in get_children():
		if c is Ball:
			c.queue_free()


func _pixel_label(text: String, size: int, color: Color, outline: int = 12) -> Label:
	var label := Label.new()
	label.text = text
	
	if pixel_font:
		label.add_theme_font_override("font", pixel_font)
	
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", outline_color)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_shadow_color", outline_color)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 6)
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	return label


func _show_win_screen() -> void:
	var screen := get_viewport().get_visible_rect().size
	
	win_layer = CanvasLayer.new()
	win_layer.layer = 30
	add_child(win_layer)
	
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_layer.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	create_tween().tween_property(dim, "color:a", 0.4, 0.4)
	
	var title := _pixel_label((boss_name + " DEFEATED!").to_upper(), title_size, win_color, 14)
	win_layer.add_child(title)
	title.reset_size()
	title.pivot_offset = title.size / 2.0
	
	var title_y := screen.y * 0.38
	
	title.position = Vector2((screen.x - title.size.x) / 2.0, title_y - title.size.y / 2.0)
	title.scale = Vector2.ONE * 1.6
	title.rotation = deg_to_rad(-3.0)
	title.modulate.a = 0.0
	
	var pop := create_tween().set_parallel(true)
	
	pop.tween_property(title, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	pop.tween_property(title, "rotation", 0.0, 0.22)
	pop.tween_property(title, "modulate:a", 1.0, 0.1)
	
	await get_tree().create_timer(0.7, true, false, true).timeout
	
	if not is_inside_tree():
		return
	
	var prompt := _pixel_label(final_text if next_level.is_empty() else continue_text, prompt_size, prompt_color, 10)
	
	win_layer.add_child(prompt)
	prompt.reset_size()
	
	prompt.position = Vector2(
		(screen.x - prompt.size.x) / 2.0,
		title_y + title.size.y / 2.0 + 50.0
	)
	
	var blink := create_tween().set_loops()
	blink.tween_interval(0.55)
	blink.tween_callback(prompt.hide)
	blink.tween_interval(0.35)
	blink.tween_callback(prompt.show)
	
	win_ready = true


func _unhandled_input(event: InputEvent) -> void:
	if (win_ready or lose_ready) and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_continue()


func _continue() -> void:
	var retry := lose_ready
	
	win_ready = false
	lose_ready = false
	
	if retry or next_level.is_empty():
		SceneTransition.reload()
	else:
		SceneTransition.go_to(next_level)





func hit_stop(duration: float) -> void:
	stop_id += 1
	var my_id := stop_id
	
	Engine.time_scale = stop_time_scale
	
	await get_tree().create_timer(duration, true, false, true).timeout
	
	if my_id == stop_id:
		Engine.time_scale = 1.0






func shake(strength: float) -> void:
	if shake_tween and shake_tween.is_valid():
		shake_tween.kill()
	
	position = base_position
	
	shake_tween = create_tween()
	shake_tween.set_ignore_time_scale(true)
	
	var steps := 6
	
	for i in steps:
		var fade := 1.0 - float(i) / steps
		var offset := Vector2(
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)
		) * strength * fade
	
		shake_tween.tween_property(self, "position", base_position + offset, shake_time / steps)
		shake_tween.tween_property(self, "position", base_position, 0.03)



func _make_flash_layer() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	
	flash_rect = ColorRect.new()
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1, 1, 1, 0)
	
	layer.add_child(flash_rect)
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func screen_flash(color: Color, time: float = 0.25) -> void:
	if flash_tween and flash_tween.is_valid():
		flash_tween.kill()
	
	flash_rect.color = color
	
	flash_tween = create_tween()
	flash_tween.set_ignore_time_scale(true)
	flash_tween.tween_property(flash_rect, "color:a", 0.0, time)



func _play_fx(fx: Node2D, time: float, from_scale: float, to_scale: float) -> void:
	fx.scale = Vector2.ONE * from_scale
	
	var steps := maxi(fx_steps, 1)
	var tween := create_tween()
	
	tween.set_ignore_time_scale(true)
	
	tween.tween_method(func(p: float) -> void:
		if not is_instance_valid(fx):
			return
	
		var s := floorf(p * steps) / float(steps)
	
		fx.scale = Vector2.ONE * lerpf(from_scale, to_scale, s)
		fx.modulate.a = 1.0 if s < 0.6 else 0.0 if s >= 0.99 else 0.5
	, 0.0, 1.0, time)
	
	tween.tween_callback(fx.queue_free)


func _wobbly_circle(radius: float, count: int, jitter: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var start := randf() * TAU
	
	for i in count:
		var a := start + TAU * i / float(count)
		var r := radius * (1.0 + randf_range(-jitter, jitter))
		pts.append(Vector2(cos(a), sin(a)) * r)
	
	pts.append(pts[0])
	
	return pts


func _ring(pos: Vector2, color: Color, radius: float = 30.0, grow: float = 2.2, time: float = 0.28) -> void:
	var fx := Node2D.new()
	fx.z_index = 50
	
	var pts := _wobbly_circle(radius, 12, 0.12)
	
	var outline := Line2D.new()
	outline.points = pts
	outline.width = 16.0
	outline.default_color = outline_color
	outline.joint_mode = Line2D.LINE_JOINT_ROUND
	outline.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outline.end_cap_mode = Line2D.LINE_CAP_ROUND
	fx.add_child(outline)
	
	var line := Line2D.new()
	line.points = pts
	line.width = 8.0
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	fx.add_child(line)
	
	add_child(fx)
	fx.global_position = pos
	
	_play_fx(fx, time, 0.5, grow)





func _starburst(pos: Vector2, color: Color, radius: float = 80.0, time: float = 0.3) -> void:
	var fx := Node2D.new()
	fx.z_index = 45
	
	var spikes := 9
	var pts := PackedVector2Array()
	var start := randf() * TAU
	
	for i in spikes * 2:
		var a := start + TAU * i / float(spikes * 2) + randf_range(-0.07, 0.07)
		var r := radius * (1.0 if i % 2 == 0 else 0.55) * randf_range(0.88, 1.08)
		pts.append(Vector2(cos(a), sin(a)) * r)
	
	var fill := Polygon2D.new()
	fill.polygon = pts
	fill.color = color
	fx.add_child(fill)
	
	var edge := Line2D.new()
	var loop := pts.duplicate()
	loop.append(pts[0])
	edge.points = loop
	edge.width = 9.0
	edge.default_color = outline_color
	edge.joint_mode = Line2D.LINE_JOINT_ROUND
	fx.add_child(edge)
	
	add_child(fx)
	fx.global_position = pos
	
	_play_fx(fx, time, 0.55, 1.0)


func _popup(text: String, pos: Vector2, color: Color, size: int = 48) -> void:
	var label := _pixel_label(text, size, color, 12)
	label.z_index = 100
	
	add_child(label)
	label.reset_size()
	label.pivot_offset = label.size / 2.0
	
	var start := (pos - label.size / 2.0).round()
	
	label.global_position = start
	label.rotation = randf_range(-0.12, 0.12)
	label.scale = Vector2.ONE * 0.5
	
	var tween := create_tween().set_parallel(true)
	tween.set_ignore_time_scale(true)
	
	tween.tween_property(label, "scale", Vector2.ONE, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	tween.tween_property(label, "global_position:y", start.y - 50.0, 0.9) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	
	tween.tween_property(label, "modulate:a", 0.0, 0.25).set_delay(0.65)
	
	tween.chain().tween_callback(label.queue_free)


func _burst(pos: Vector2, color: Color, amount: int = 8) -> void:
	var p := CPUParticles2D.new()
	
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.4
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 140.0
	p.initial_velocity_max = 300.0
	p.scale_amount_min = 6.0
	p.scale_amount_max = 11.0
	
	
	
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	ramp.set_color(1, Color(color.r, color.g, color.b, 0.0))
	
	
	p.color_ramp = ramp
	p.z_index = 45
	
	
	
	add_child(p)
	p.global_position = pos
	p.emitting = true
	
	
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)


func _swing_arc(origin: Vector2, direction: Vector2) -> void:
	var line := Line2D.new()
	var base := direction.angle()
	var pts := PackedVector2Array()
	
	for i in 11:
		var a := base + deg_to_rad(lerpf(-55.0, 55.0, i / 10.0))
		pts.append(Vector2(cos(a), sin(a)) * swing_arc_radius)
	
	
	
	line.points = pts
	line.width = 14.0
	line.default_color = Color(1, 1, 1, 0.7)
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	
	line.width_curve = curve
	line.z_index = 40
	
	add_child(line)
	line.global_position = origin
	
	var tween := create_tween().set_parallel(true)
	tween.set_ignore_time_scale(true)
	
	tween.tween_property(line, "modulate:a", 0.0, 0.16)
	tween.tween_property(line, "scale", Vector2.ONE * 1.15, 0.16)
	
	
	
	tween.chain().tween_callback(line.queue_free)


func _fade_out_health_bar() -> void:
	var tween := create_tween()
	
	tween.tween_property(health_bar, "modulate:a", 0.0, bar_fade_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	
	tween.tween_callback(health_bar.hide)
