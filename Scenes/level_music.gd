extends Node
class_name LevelMusic

@export var music: AudioStream
@export_range(0.0, 1.0) var volume: float = 1.0
@export var fade_in_time: float = 0.8
@export var fade_out_on_death: float = 1.0
@export var fade_out_on_transition: float = 0.8

var _manager: Node
var _faded := false
var _ignored_wipe_id := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_manager = get_node_or_null("/root/MusicManager")
	if _manager == null:
		push_warning("LevelMusic: add music_manager.gd as an Autoload named 'MusicManager' (Project Settings > Globals).")
		set_process(false)
		return
	
	
	var existing := get_tree().root.get_node_or_null("LevelTransition")
	if existing != null:
		_ignored_wipe_id = existing.get_instance_id()
	
	if music == null:
		push_warning("LevelMusic has no music. Drag an audio file into 'Music'.")
	else:
		_manager.play_music(music, fade_in_time, volume)
	
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_signal("died"):
		player.died.connect(_on_died)


func _process(_delta: float) -> void:
	if _faded:
		return
	
	var wipe := get_tree().root.get_node_or_null("LevelTransition")
	if wipe != null and wipe.get_instance_id() != _ignored_wipe_id:
		_fade(fade_out_on_transition)


func _on_died() -> void:
	_fade(fade_out_on_death)


func _fade(time: float) -> void:
	_faded = true
	_manager.fade_out(time)
	
