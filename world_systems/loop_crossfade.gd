class_name LoopCrossfade
extends Node

const SILENT_DB := -60.0
const FADE_SECONDS := 2.0
var players: Array[AudioStreamPlayer] = []
var _selected := -1
var _stream: AudioStream
var _target_db := 0.0
var _duration := FADE_SECONDS
var _fade: Tween
var _cache: Dictionary[AudioStream, AudioStream] = {}

func _init() -> void:
	for index in range(2):
		var player := AudioStreamPlayer.new()
		player.name = "Channel%d" % index
		player.volume_db = SILENT_DB
		players.append(player)
		add_child(player)

func select(stream: AudioStream, target_db: float = 0.0, duration: float = FADE_SECONDS) -> void:
	if not can_process():
		stop()
		return
	var same := stream == _stream and (stream == null or (_selected >= 0 and players[_selected].playing))
	if same and target_db == _target_db and duration == _duration:
		return
	_stream = stream
	_target_db = target_db
	_duration = duration
	if _fade != null:
		_fade.kill()
	var previous := 1 - _selected if same and _selected >= 0 else _selected
	if not same:
		_selected = 1 - _selected if _selected >= 0 else 0
	var next := players[_selected]
	if not same:
		next.stop()
		next.stream = _loop_stream(stream)
		next.volume_db = SILENT_DB if duration > 0.0 else target_db
		if stream != null:
			next.play()
	if duration <= 0.0:
		next.volume_db = target_db
		if previous >= 0:
			players[previous].stop()
		return
	_fade = create_tween().set_parallel()
	_fade.pause()
	if stream != null:
		_fade.tween_property(next, "volume_db", target_db, duration)
	if previous >= 0:
		var old := players[previous]
		_fade.tween_property(old, "volume_db", SILENT_DB, duration)
		_fade.tween_callback(old.stop).set_delay(duration)
	elif stream == null:
		_fade.kill()

func advance(seconds: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.custom_step(seconds)

func stop() -> void:
	if _fade != null:
		_fade.kill()
	for player in players:
		player.stop()
	_stream = null
	_selected = -1

func _exit_tree() -> void:
	stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED:
		stop()

func _loop_stream(stream: AudioStream) -> AudioStream:
	if stream == null:
		return null
	if not _cache.has(stream):
		var copy := stream.duplicate() as AudioStream
		if copy is AudioStreamOggVorbis:
			copy.loop = true
		_cache[stream] = copy
	return _cache[stream]
