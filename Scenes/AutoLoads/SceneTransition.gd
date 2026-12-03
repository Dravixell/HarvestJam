extends Node

const WIPE_NAME := "LevelTransition"

var wipe_time: float = 0.7
var busy := false
const TRANSITION_SE := preload("uid://3aqotbfeglef")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func go_to(path: String, fade_music: bool = true) -> void:
	if busy:
		return
	
	if not ResourceLoader.exists(path):
		push_error("SceneTransition: no scene at '" + path + "'")
		return
	
	busy = true
	
	var sound := AudioStreamPlayer.new()
	sound.stream = TRANSITION_SE
	sound.volume_db = -8.0
	sound.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(sound)
	sound.play()
	sound.finished.connect(sound.queue_free)
	
	if fade_music and has_node("/root/MusicManager"):
		get_node("/root/MusicManager").fade_out(wipe_time)
	
	var layer := await cover_screen()
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	
	await get_tree().process_frame
	await get_tree().process_frame
	
	await reveal_screen(layer)
	busy = false


func reload(fade_music: bool = true) -> void:
	var scene := get_tree().current_scene
	
	if scene != null and scene.scene_file_path != "":
		go_to(scene.scene_file_path, fade_music)


func wipe_direction() -> Vector2:
	return Vector2.ONE / sqrt(2.0)


func wipe_range(screen: Vector2) -> Vector2:
	# Projected span of the screen along (1, 1)/sqrt(2), padded by half-diagonal
	var proj := (screen.x + screen.y) / sqrt(2.0)
	var pad := screen.length() * 0.5 + 120.0
	return Vector2(-pad, proj + pad)


func make_wipe(reveal: bool, screen: Vector2) -> Polygon2D:
	var half := screen.length() + 300.0
	var points := PackedVector2Array()
	var x := 0.0
	var y := -half
	
	while y < half:
		var next_y := y + randf_range(40.0, 95.0)
		points.append(Vector2(x, y))
		points.append(Vector2(x, next_y))
		y = next_y
		x = clampf(x + randf_range(-30.0, 30.0), -45.0, 45.0)
	
	points.append(Vector2(-half * 2.0, half))
	points.append(Vector2(-half * 2.0, -half))
	
	var poly := Polygon2D.new()
	poly.polygon = points
	poly.color = Color.BLACK
	poly.rotation_degrees = 225.0 if reveal else 45.0
	
	return poly


func run_wipe(poly: Polygon2D, screen: Vector2) -> void:
	var _range := wipe_range(screen)
	var direction := wipe_direction()
	
	poly.position = direction * _range.x
	
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_ignore_time_scale(true)

	tween.tween_property(poly, "position", direction * _range.y, wipe_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	await tween.finished


func cover_screen() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = WIPE_NAME
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(layer)
	
	var screen := get_viewport().get_visible_rect().size
	var poly := make_wipe(false, screen)
	
	layer.add_child(poly)
	await run_wipe(poly, screen)
	
	return layer


func reveal_screen(layer: CanvasLayer) -> void:
	if not is_instance_valid(layer):
		return
	
	for child in layer.get_children():
		child.queue_free()
	
	var screen := get_viewport().get_visible_rect().size
	var poly := make_wipe(true, screen)
	
	layer.add_child(poly)
	await run_wipe(poly, screen)
	
	layer.queue_free()
