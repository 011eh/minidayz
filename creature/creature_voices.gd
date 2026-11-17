class_name CreatureVoices
extends Node2D

signal voice_started(source: CreatureBody, group: AudioStream, priority: int)
signal voice_stolen(previous: CreatureBody, replacement: CreatureBody)
signal crowd_clip_started(stream: AudioStream, pitch: float)

enum Priority { SPOTTED, GENERAL, ATTACK_HIT }

const BUS := &"Creatures"

@export var profile: CreatureVoiceProfile = preload("res://creature/audio/default_voice_profile.tres")

var listener: Node2D
var rng := RandomNumberGenerator.new()
var engaged_count := 0
var tier := 0
var crowd_player: AudioStreamPlayer2D
var crowd_timer: Timer
var _players: Array[AudioStreamPlayer2D] = []
var _slots: Array[Dictionary] = []
var _registered: Dictionary[CreatureBody, bool] = {}
var _engaged: Dictionary[CreatureBody, bool] = {}
var _cooldowns: Dictionary[AudioStream, float] = {}
var _streams: Dictionary[AudioStream, AudioStream] = {}
var _crowd_clips: Array[AudioStream] = []
var _crowd_playback: AudioStreamPlaybackPolyphonic
var _crowd_slots: Array[Dictionary] = []
var _crowd_left := 0.0
var _crowd_on := false
var _crowd_last := -1
var _fade: Tween

func _enter_tree() -> void:
	call_deferred("_refresh_mix")

func _exit_tree() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	for index in range(_slots.size()):
		_release(index)
	_cooldowns.clear()
	_stop_crowd()
	_crowd_on = false
	_crowd_left = 0.0
	engaged_count = 0
	tier = 0
	if crowd_player != null:
		crowd_player.volume_db = profile.crowd_silent_db
	if crowd_timer != null:
		crowd_timer.stop()

func _ready() -> void:
	if not profile.has_valid_crowd_timing():
		push_warning("CreatureVoiceProfile 群体间隔须为有限正数、上限不低于下限、密度步长非负；调度间隔至少为 0.01 秒")
	for index in range(profile.pool_size):
		_players.append(_make_player("Voice%d" % index))
		_slots.append({})
		_players[index].tree_exiting.connect(_release.bind(index))
	crowd_player = _make_player("Crowd")
	crowd_player.tree_exiting.connect(_stop_crowd)
	var polyphonic := AudioStreamPolyphonic.new()
	polyphonic.polyphony = profile.crowd_polyphony
	crowd_player.stream = polyphonic
	crowd_player.volume_db = profile.crowd_silent_db
	crowd_timer = Timer.new()
	crowd_timer.name = "CrowdTimer"
	crowd_timer.one_shot = true
	crowd_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	# One simulation clock drives the Timer signal, pool expiry and paused Tween, including large test steps.
	crowd_timer.paused = true
	add_child(crowd_timer)
	crowd_timer.timeout.connect(_on_crowd_timeout)
	for group in profile.crowd_groups:
		var prepared := _prepare_stream(group) as AudioStreamRandomizer
		for index in range(prepared.streams_count):
			_crowd_clips.append(prepared.get_stream(index))

func _make_player(node_name: String) -> AudioStreamPlayer2D:
	var player := AudioStreamPlayer2D.new()
	player.name = node_name
	player.bus = BUS
	player.max_distance = profile.hear_radius
	player.max_polyphony = 1
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player

func bind(value: Node2D, seed_value: int) -> void:
	rng.seed = seed_value
	set_listener(value)

func set_listener(value: Node2D) -> void:
	listener = value
	_refresh_mix()

func register(creature: CreatureBody) -> void:
	if _registered.has(creature):
		return
	_registered[creature] = true
	creature.engaged.connect(_on_engaged)
	creature.disengaged.connect(_on_disengaged)
	if creature.is_engaged:
		_on_engaged(creature)

func unregister(creature: CreatureBody) -> void:
	if not _registered.erase(creature):
		return
	creature.engaged.disconnect(_on_engaged)
	creature.disengaged.disconnect(_on_disengaged)
	_on_disengaged(creature)

func _on_engaged(creature: CreatureBody) -> void:
	if creature.resource.faction == CreatureResource.Faction.ZOMBIE:
		_engaged[creature] = true
	_refresh_mix()

func _on_disengaged(creature: CreatureBody) -> void:
	_engaged.erase(creature)
	_refresh_mix()

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	_refresh_mix()
	for group in _cooldowns.keys():
		_cooldowns[group] -= delta
		if _cooldowns[group] <= 0.0:
			_cooldowns.erase(group)
	for index in range(_slots.size()):
		if _slots[index].is_empty():
			continue
		_slots[index].remaining -= delta
		if _slots[index].remaining <= 0.0:
			_release(index)
		else:
			var source := _source(index)
			if is_instance_valid(source) and source.is_inside_tree():
				_players[index].global_position = source.global_position
	if _fade != null and _fade.is_valid():
		_fade.custom_step(delta)
	if _crowd_on:
		var remaining := delta
		while remaining >= _crowd_left:
			_advance_crowd_slots(_crowd_left)
			remaining -= _crowd_left
			_crowd_left = 0.0
			crowd_timer.timeout.emit()
		_advance_crowd_slots(remaining)
		_crowd_left -= remaining
	else:
		_advance_crowd_slots(delta)
		if crowd_player.volume_db <= profile.crowd_silent_db:
			_stop_crowd()

func play(creature: CreatureBody, group: AudioStream, priority := Priority.GENERAL) -> bool:
	if group == null or not is_inside_tree() or not is_instance_valid(listener) or not listener.is_inside_tree():
		return false
	var distance := creature.global_position.distance_to(listener.global_position)
	if distance > profile.hear_radius:
		return false
	_refresh_mix()
	if _cooldowns.get(group, 0.0) > 0.0:
		return false
	var index := _slots.find({})
	if active_voice_count() >= voice_cap() or index < 0:
		index = _victim()
		if index < 0 or priority < _slots[index].priority:
			return false
		if priority == _slots[index].priority and distance > _distance(index):
			return false
		voice_stolen.emit(_source(index), creature)
		_release(index)
	var prepared := _prepare_stream(group)
	var player := _players[index]
	player.stream = prepared
	player.global_position = creature.global_position
	player.volume_db = profile.volume_offsets_db[tier]
	player.play()
	_slots[index] = {"source": weakref(creature), "priority": priority, "remaining": _duration(prepared)}
	_cooldowns[group] = profile.group_cooldowns[tier]
	voice_started.emit(creature, group, priority)
	return true

func active_voice_count() -> int:
	var count := 0
	for slot in _slots:
		if not slot.is_empty():
			count += 1
	return count

func voice_cap() -> int:
	return mini(profile.pool_size, profile.voice_caps[tier])

func voice_sources() -> Array[CreatureBody]:
	var sources: Array[CreatureBody] = []
	for index in range(_slots.size()):
		if not _slots[index].is_empty():
			sources.append(_source(index))
	return sources

func _source(index: int) -> CreatureBody:
	return _slots[index].source.get_ref() as CreatureBody

func _distance(index: int) -> float:
	var source := _source(index)
	var at := source.global_position if is_instance_valid(source) and source.is_inside_tree() else _players[index].global_position
	return at.distance_to(listener.global_position) if is_instance_valid(listener) and listener.is_inside_tree() else INF

func _victim() -> int:
	var victim := -1
	for index in range(_slots.size()):
		if _slots[index].is_empty():
			continue
		if victim < 0 or _slots[index].priority < _slots[victim].priority \
				or (_slots[index].priority == _slots[victim].priority and _distance(index) > _distance(victim)):
			victim = index
	return victim

func _release(index: int) -> void:
	var player := _players[index]
	if player.has_stream_playback():
		player.get_stream_playback().stop()
	player.stop()
	player.stream = null
	_slots[index] = {}

func _stop_crowd() -> void:
	if _crowd_playback != null:
		# The 2D player may still have a pending start; an inactive polyphonic stop leaves queued child streams alive.
		AudioServer.lock()
		if not _crowd_playback.is_playing():
			_crowd_playback.start()
		for slot in _crowd_slots:
			_crowd_playback.stop_stream(slot.id)
		# Drain finish requests under the mixer lock before stop(), which otherwise nests a lock for every active voice.
		_crowd_playback.mix_audio(1.0, 1)
		_crowd_playback.stop()
		AudioServer.unlock()
	if crowd_player != null:
		crowd_player.stop()
	_crowd_playback = null
	_crowd_slots.clear()

func _refresh_mix() -> void:
	if not is_inside_tree() or crowd_player == null:
		return
	var count := 0
	var centroid := Vector2.ZERO
	if is_instance_valid(listener) and listener.is_inside_tree():
		for creature in _engaged:
			if creature.is_inside_tree() and not creature.is_dead \
					and creature.global_position.distance_to(listener.global_position) <= profile.hear_radius:
				count += 1
				centroid += creature.global_position
	engaged_count = count
	tier = profile.tier_for(count)
	while active_voice_count() > voice_cap():
		_release(_victim())
	for index in range(_slots.size()):
		if not _slots[index].is_empty():
			_players[index].volume_db = profile.volume_offsets_db[tier]
	if count > 0:
		crowd_player.global_position = centroid / count
	var crowd_on := tier == 2
	if crowd_on != _crowd_on:
		_crowd_on = crowd_on
		if _fade != null and _fade.is_valid():
			_fade.kill()
		_fade = create_tween()
		_fade.tween_property(crowd_player, "volume_db", profile.crowd_volume_db if crowd_on else profile.crowd_silent_db, profile.crowd_fade_seconds)
		_fade.pause()
		if crowd_on:
			if not crowd_player.playing:
				crowd_player.play()
			_crowd_playback = crowd_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
			_crowd_left = 0.0
			_schedule_crowd()
		else:
			crowd_timer.stop()
	if _crowd_on:
		_crowd_left = minf(_crowd_left, profile.interval_for(count))

func _schedule_crowd() -> void:
	var interval := profile.interval_for(engaged_count)
	crowd_timer.start(interval)
	_crowd_left += interval

func _on_crowd_timeout() -> void:
	if not _crowd_on:
		return
	if _crowd_playback != null and not _crowd_clips.is_empty() and _crowd_slots.size() < profile.crowd_polyphony:
		var index := rng.randi_range(0, _crowd_clips.size() - 1)
		if index == _crowd_last:
			index = (index + 1) % _crowd_clips.size()
		_crowd_last = index
		var clip := _crowd_clips[index]
		var pitch := rng.randf_range(profile.crowd_pitch.x, profile.crowd_pitch.y)
		var id := _crowd_playback.play_stream(clip, 0.0, profile.crowd_clip_volume_db, pitch, AudioServer.PLAYBACK_TYPE_STREAM, BUS)
		if id != AudioStreamPlaybackPolyphonic.INVALID_ID:
			_crowd_slots.append({"id": id, "remaining": _duration(clip) / pitch})
			crowd_clip_started.emit(clip, pitch)
	_schedule_crowd()

func _advance_crowd_slots(delta: float) -> void:
	for index in range(_crowd_slots.size() - 1, -1, -1):
		_crowd_slots[index].remaining -= delta
		if _crowd_slots[index].remaining <= 0.0:
			if _crowd_playback != null:
				_crowd_playback.stop_stream(_crowd_slots[index].id)
			_crowd_slots.remove_at(index)

func _prepare_stream(stream: AudioStream) -> AudioStream:
	if _streams.has(stream):
		return _streams[stream]
	var prepared := stream
	if stream is AudioStreamRandomizer:
		var randomizer := stream.duplicate() as AudioStreamRandomizer
		for index in range(randomizer.streams_count):
			randomizer.set_stream(index, _prepare_stream(randomizer.get_stream(index)))
		prepared = randomizer
	elif stream is AudioStreamOggVorbis:
		var ogg := stream.duplicate() as AudioStreamOggVorbis
		ogg.loop = false
		prepared = ogg
	_streams[stream] = prepared
	return prepared

func _duration(stream: AudioStream) -> float:
	# Randomizer selection happens in the audio mixer; reserve its longest clip at minimum pitch deterministically.
	if stream is AudioStreamRandomizer:
		var seconds := 0.0
		for index in range(stream.streams_count):
			seconds = maxf(seconds, _duration(stream.get_stream(index)))
		return seconds * stream.random_pitch
	return maxf(stream.get_length(), 0.01)
