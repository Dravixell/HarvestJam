extends Node

const MUSIC_BUS := "Music"

var players: Array[AudioStreamPlayer] = []
var current_player: AudioStreamPlayer
var current_track: AudioStream
var fading_out := false
var tweens: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	var bus := MUSIC_BUS if AudioServer.get_bus_index(MUSIC_BUS) != -1 else "Master"
	
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		player.finished.connect(_on_finished.bind(player))
		add_child(player)
		players.append(player)


func play_music(stream: AudioStream, fade_in: float = 0.8, volume: float = 1.0) -> void:
	if stream == null:
		return
	
	if stream == current_track and current_player != null and current_player.playing and not fading_out:
		return
	
	var player := get_spare_player()
	kill_tween(player)
	player.stop()
	
	if current_player != null and current_player.playing:
		fade(current_player, 0.0, fade_in, true)
	
	current_player = player
	current_track = stream
	fading_out = false
	
	player.stream = make_loop(stream)
	player.volume_db = -80.0
	player.play()
	
	fade(player, volume, fade_in, false)


func fade_out(time: float = 1.0) -> void:
	if current_player == null or not current_player.playing:
		return
	
	fading_out = true
	fade(current_player, 0.0, time, true)


func stop_now() -> void:
	for player in players:
		kill_tween(player)
		player.stop()
	
	fading_out = false


func get_spare_player() -> AudioStreamPlayer:
	for player in players:
		if player != current_player:
			return player
	
	return players[0]


func make_loop(src: AudioStream) -> AudioStream:
	var stream_copy := src.duplicate() as AudioStream
	
	if stream_copy is AudioStreamWAV:
		var wav := stream_copy as AudioStreamWAV
	
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
	
	elif "loop" in stream_copy:
		stream_copy.set("loop", true)
	
	return stream_copy


func _on_finished(player: AudioStreamPlayer) -> void:
	if player == current_player and not fading_out:
		player.play()


func kill_tween(player: AudioStreamPlayer) -> void:
	var old_tween = tweens.get(player)
	
	if old_tween is Tween and old_tween.is_valid():
		old_tween.kill()


func fade(player: AudioStreamPlayer, target: float, time: float, stop_after: bool) -> void:
	kill_tween(player)
	
	if time <= 0.0:
		player.volume_db = linear_to_db(maxf(target, 0.0001))
	
		if stop_after:
			player.stop()
	
		return
	
	var start_volume := db_to_linear(player.volume_db)
	var tween := create_tween()
	
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_ignore_time_scale(true)
	
	tweens[player] = tween
	
	tween.tween_method(func(v: float) -> void:
		player.volume_db = linear_to_db(maxf(v, 0.0001)),
		start_volume, target, time)
	
	if stop_after:
		tween.tween_callback(player.stop)
