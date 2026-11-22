class_name WorldAtmosphere
extends Node2D

const DAY_FOREST := preload("res://asset/media/environment/ambient.ogg")
const NIGHT_FOREST := preload("res://asset/media/environment/night_loop.ogg")
const DAY_WINTER := preload("res://asset/media/environment/md_winter_amb.ogg")
const NIGHT_WINTER := preload("res://asset/media/environment/md_winter_night_amb.ogg")
const RAIN_SOUND := preload("res://asset/media/environment/rain_loop.ogg")
const ROOF_SOUND := preload("res://asset/media/environment/rainroof.ogg")
const BLIZZARD_SOUND := preload("res://asset/media/environment/blizzard.ogg")
const RAIN_TEXTURE := preload("res://asset/images/effect/rain_particle-sheet0.png")
const SNOW_TEXTURE := preload("res://asset/images/effect/snow_particle-sheet1.png")
const GROUND_RAIN_TEXTURE := preload("res://asset/images/effect/rain_ground.png")
const GROUND_SNOW_TEXTURE := preload("res://asset/images/effect/snow_ground-sheet0.png")
const RAIN_OVERLAY := Color(81.0 / 255.0, 112.0 / 255.0, 173.0 / 255.0, 50.0 / 255.0)
const SNOW_OVERLAY := Color(254.0 / 255.0, 254.0 / 255.0, 254.0 / 255.0, 50.0 / 255.0)
const OVERLAY_FADE_SECONDS := 10.0
const PARTICLE_LIFETIME := 2.0
const GROUND_INTERVAL := 0.4
const TIME_EPSILON := 0.000000001
const GROUND_RADIUS := 300.0
const NIGHT_OVERLAY_COLOR := Color(0.0, 0.0, 34.0 / 255.0)
const NIGHT_OVERLAY_ALPHA := 230.0 / 255.0
const TWILIGHT_SECONDS := 60.0 * GameClock.REAL_SECONDS_PER_GAME_MINUTE
const WEATHER_AUDIO_DB := -5.0
const PARTICLE_MARGIN := 180.0

@export var tint: CanvasModulate
var clock: GameClock
var weather: GameWeather
var player: Player
var level := 0
var night_strength := 1.0
var ambient := LoopCrossfade.new()
var precipitation_audio := LoopCrossfade.new()
var particles := GPUParticles2D.new()
var weather_layer := CanvasLayer.new()
var overlay := ColorRect.new()
var ground_effects := Node2D.new()
var visual_rng := RandomNumberGenerator.new()
var _ground_frames: Array[SpriteFrames] = []
var _ground_remaining := GROUND_INTERVAL
var _material := ParticleProcessMaterial.new()
var _tint_tween: Tween
var _overlay_tween: Tween
var _previous_eave := false
var _audio_suspended := false
var _weather_cleared := true

func _init() -> void:
	ambient.name = "AmbientAudio"
	precipitation_audio.name = "WeatherAudio"
	particles.name = "Precipitation"
	particles.emitting = false
	particles.local_coords = false
	particles.z_index = 4000
	particles.process_material = _material
	_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_material.direction = Vector3(-0.08716, 0.99619, 0.0)
	_material.spread = 15.0
	_material.particle_flag_disable_z = true
	_material.angle_min = 80.0
	_material.angle_max = 110.0
	_material.gravity = Vector3.ZERO
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	_material.color_ramp = ramp
	weather_layer.name = "WeatherLayer"
	weather_layer.layer = 1
	overlay.name = "WeatherOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.modulate.a = 0.0
	weather_layer.add_child(overlay)
	ground_effects.name = "GroundWeather"
	ground_effects.z_index = 1
	_ground_frames = [_frames_for(GROUND_RAIN_TEXTURE, 5, 2), _frames_for(GROUND_SNOW_TEXTURE, 1, 1)]
	add_child(ambient)
	add_child(precipitation_audio)
	add_child(particles)
	add_child(ground_effects)
	add_child(weather_layer)

func _frames_for(texture: Texture2D, columns: int, rows: int) -> SpriteFrames:
	var frames := SpriteFrames.new()
	var size := texture.get_size() / Vector2(columns, rows)
	for index in range(columns * rows):
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(Vector2(index % columns, index / columns) * size, size)
		frames.add_frame(&"default", atlas)
	frames.set_animation_speed(&"default", WeatherGroundEffect.ANIMATION_SPEED)
	return frames

func _ready() -> void:
	_resume()

func _enter_tree() -> void:
	if is_node_ready():
		call_deferred("_resume")

func _exit_tree() -> void:
	_disconnect_sources()
	if _tint_tween != null:
		_tint_tween.kill()
	ambient.stop()
	_clear_weather()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED:
		_stop_audio()

func setup(time: GameClock, climate: GameWeather, observer: Player, world_level: int) -> void:
	_disconnect_sources()
	clock = time
	weather = climate
	player = observer
	level = world_level
	_resume()

func _resume() -> void:
	if not is_inside_tree():
		return
	_drop_released_sources()
	if not _sources_valid():
		ambient.stop()
		_clear_weather()
		return
	_connect_sources()
	if not can_process() or not _observer_can_process():
		_stop_audio()
		_clear_weather()
		return
	_audio_suspended = false
	_refresh_tint(true)
	_refresh_ambient(true)
	_refresh_weather(weather.is_raining, weather.rains_level)

func _source_connections() -> Array:
	var connections: Array = []
	if is_instance_valid(clock):
		connections.append_array([[clock.hour_changed, _on_hour], [clock.day_phase_changed, _on_phase], [clock.run_reset, _on_reset]])
	if is_instance_valid(weather):
		connections.append_array([[weather.weather_changed, _refresh_weather], [weather.advanced, advance]])
	if is_instance_valid(player):
		connections.append([player.tree_exiting, _on_observer_unavailable])
		if is_instance_valid(player.status):
			connections.append([player.status.died, _on_observer_unavailable])
			if is_instance_valid(player.status.heat_probe):
				connections.append([player.status.heat_probe.environment_changed, _refresh_precipitation_audio])
	return connections

func _connect_sources() -> void:
	for pair in _source_connections():
		var source: Signal = pair[0]
		if not source.is_connected(pair[1]):
			source.connect(pair[1])

func _disconnect_sources() -> void:
	for pair in _source_connections():
		var source: Signal = pair[0]
		if source.is_connected(pair[1]):
			source.disconnect(pair[1])

func _stop_audio() -> void:
	ambient.stop()
	precipitation_audio.stop()
	_audio_suspended = true

func _on_observer_unavailable() -> void:
	_stop_audio()
	_clear_weather()

func _on_reset() -> void:
	_refresh_tint(true)
	_refresh_ambient(true)

func _on_hour(_hour: int) -> void:
	_refresh_tint()

func _on_phase(_night: bool) -> void:
	_refresh_ambient()

func _refresh_ambient(immediate: bool = false) -> void:
	if not _can_present():
		ambient.stop()
		return
	var stream: AudioStream = (NIGHT_FOREST if clock.is_night() else DAY_FOREST) if level >= 2 \
		else (NIGHT_WINTER if clock.is_night() else DAY_WINTER)
	ambient.select(stream, 0.0, 0.0 if immediate else LoopCrossfade.FADE_SECONDS)

func _refresh_tint(immediate: bool = false) -> void:
	if not is_instance_valid(tint) or not is_instance_valid(clock):
		return
	if _tint_tween != null:
		_tint_tween.kill()
	var night := Color.WHITE.lerp(NIGHT_OVERLAY_COLOR, NIGHT_OVERLAY_ALPHA * night_strength)
	var progress := (clock.minute() + 1.0 - clock.minute_remaining / GameClock.REAL_SECONDS_PER_GAME_MINUTE) / 60.0
	var target := night if clock.is_night() else Color.WHITE
	var twilight := clock.hour() == 0 or clock.hour() == 5
	if twilight:
		tint.color = Color.WHITE.lerp(night, progress) if clock.hour() == 0 else night.lerp(Color.WHITE, progress)
		target = night if clock.hour() == 0 else Color.WHITE
	elif immediate:
		tint.color = target
	if twilight or tint.color != target:
		_tint_tween = create_tween()
		_tint_tween.pause()
		_tint_tween.tween_property(tint, "color", target, TWILIGHT_SECONDS * (1.0 - progress) if twilight else 0.0)

func set_night_strength(value: float) -> void:
	if not is_finite(value):
		return
	night_strength = clampf(value, 0.0, 1.0)
	_refresh_tint(true)

func _refresh_weather(raining: bool, precipitation: int) -> void:
	if not _can_present():
		_clear_weather()
		return
	var snow := precipitation == GameWeather.Precipitation.BLIZZARD
	_weather_cleared = false
	particles.emitting = raining
	particles.texture = SNOW_TEXTURE if snow else RAIN_TEXTURE
	particles.amount = 10 if snow else 20
	particles.lifetime = PARTICLE_LIFETIME
	_material.initial_velocity_min = 50.0 if snow else 700.0
	_material.initial_velocity_max = 150.0 if snow else 1500.0
	_material.scale_min = 1.0
	_material.scale_max = 3.0 if snow else 2.0
	if _overlay_tween != null:
		_overlay_tween.kill()
	overlay.color = SNOW_OVERLAY if snow else RAIN_OVERLAY
	_overlay_tween = create_tween()
	_overlay_tween.pause()
	_overlay_tween.tween_property(overlay, "modulate:a", 1.0 if raining else 0.0, OVERLAY_FADE_SECONDS)
	_refresh_precipitation_audio()

func _refresh_precipitation_audio() -> void:
	if not _can_present():
		precipitation_audio.stop()
		return
	_previous_eave = player.status.is_under_eave()
	var stream: AudioStream
	if weather.is_raining:
		if weather.rains_level == GameWeather.Precipitation.BLIZZARD:
			stream = null if _previous_eave else BLIZZARD_SOUND
		else:
			stream = ROOF_SOUND if _previous_eave else RAIN_SOUND
	if stream == null:
		precipitation_audio.stop()
	else:
		precipitation_audio.select(stream, WEATHER_AUDIO_DB, 0.0)

func advance(seconds: float) -> void:
	if not can_process():
		return
	if not _can_present():
		ambient.stop()
		_clear_weather()
		return
	if _tint_tween != null and _tint_tween.is_valid():
		_tint_tween.custom_step(seconds)
	ambient.advance(seconds)
	precipitation_audio.advance(seconds)
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.custom_step(seconds)
	var remaining := seconds
	while remaining > 0.0:
		var elapsed := minf(remaining, _ground_remaining)
		for effect in ground_effects.get_children():
			if not effect.advance(elapsed):
				effect.free()
		remaining -= elapsed
		_ground_remaining -= elapsed
		if _ground_remaining <= TIME_EPSILON:
			_ground_remaining = GROUND_INTERVAL
			if weather.is_raining:
				var snow := weather.rains_level == GameWeather.Precipitation.BLIZZARD
				var effect := WeatherGroundEffect.new()
				effect.setup(_ground_frames[1 if snow else 0], snow)
				ground_effects.add_child(effect)
				effect.global_position = player.global_position + Vector2(visual_rng.randf_range(-GROUND_RADIUS, GROUND_RADIUS), visual_rng.randf_range(-GROUND_RADIUS, GROUND_RADIUS))

func _has_observer() -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and not player.is_queued_for_deletion() \
		and is_instance_valid(player.status)

func _observer_can_process() -> bool:
	return _has_observer() and player.can_process() and player.status.health > 0.0

func _sources_valid() -> bool:
	return is_instance_valid(clock) and is_instance_valid(weather) and _has_observer()

func _can_present() -> bool:
	return can_process() and _sources_valid() and _observer_can_process()

# Injected sources can be freed independently of this node; signals from a freed source
# disconnect themselves, so only the stale references need dropping.
func _drop_released_sources() -> void:
	if not is_instance_valid(clock):
		clock = null
	if not is_instance_valid(weather):
		weather = null
	if not is_instance_valid(player):
		player = null

func _clear_weather() -> void:
	_weather_cleared = true
	precipitation_audio.stop()
	particles.emitting = false
	particles.visible = false
	overlay.modulate.a = 0.0
	if _overlay_tween != null:
		_overlay_tween.kill()
	for effect in ground_effects.get_children():
		effect.free()
	_ground_remaining = GROUND_INTERVAL

func _process(_delta: float) -> void:
	_drop_released_sources()
	if not _sources_valid() or not _observer_can_process():
		_stop_audio()
		_clear_weather()
		return
	if _audio_suspended:
		_connect_sources()
		_audio_suspended = false
		_refresh_tint(true)
		_refresh_ambient(true)
		if _weather_cleared:
			_refresh_weather(weather.is_raining, weather.rains_level)
		else:
			_refresh_precipitation_audio()
	particles.visible = true
	if player.status.is_under_eave() != _previous_eave:
		_refresh_precipitation_audio()
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	particles.global_position = camera.get_screen_center_position()
	var size := get_viewport_rect().size / camera.zoom + Vector2.ONE * PARTICLE_MARGIN * 2.0
	_material.emission_box_extents = Vector3(size.x / 2.0, size.y / 2.0, 0.0)
	particles.visibility_rect = Rect2(-size / 2.0, size)
	overlay.size = get_viewport_rect().size
