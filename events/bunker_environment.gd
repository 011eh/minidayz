class_name BunkerEnvironment
extends Node

var daylight := DaylightClock.new()
var world: GameWorld
var actor: Player
var _weather_gated := false
var _weather_elapsed := 0.0
var _weather_error := 0.0
var _weather_boundary := 0.0
var _atmosphere_mode := Node.PROCESS_MODE_INHERIT
var _energy_start := 0.0
var _energy_elapsed := 0.0
var _energy_error := 0.0
var _previous_energy_remaining := -1.0

func _ready() -> void:
	add_child(daylight)

func activate(host_world: GameWorld) -> void:
	world = host_world
	_atmosphere_mode = world.atmosphere.process_mode
	resume()

func resume() -> void:
	if not WorldActionContext.is_live(world) or not world.world_state.in_bunker:
		return
	if not _weather_gated:
		if TimeSystem.advanced.is_connected(WeatherSystem.advance):
			TimeSystem.advanced.disconnect(WeatherSystem.advance)
		TimeSystem.advanced.connect(_advance_weather)
		WeatherSystem.weather_changed.connect(_stop_precipitation)
		_weather_gated = true
		_weather_elapsed = 0.0
		_weather_error = 0.0
		_weather_boundary = WeatherSystem.check_remaining
	WeatherSystem.set_weather(false, WeatherSystem.rains_level)
	world.atmosphere.setup(daylight, WeatherSystem, null, world.ground.level)
	world.atmosphere.process_mode = Node.PROCESS_MODE_DISABLED
	world.atmosphere.tint.color = Color.WHITE
	bind_actor(actor if is_instance_valid(actor) else null)

func bind_actor(value: Player) -> void:
	if is_instance_valid(actor) and actor != value:
		_restore_progression(actor)
		actor.status.setup_environment(TimeSystem, WeatherSystem)
	actor = value
	if not WorldActionContext.is_live(actor):
		return
	actor.status.setup_environment(daylight, WeatherSystem)
	var source := actor.status.clock_advanced
	if source.is_connected(actor.progression.tick):
		source.disconnect(actor.progression.tick)
	if not source.is_connected(_advance_progression):
		source.connect(_advance_progression)

func _advance_progression(seconds: float) -> void:
	if not is_instance_valid(actor) or not WorldActionContext.is_live(actor) or actor.status.health <= 0.0 or not is_finite(seconds) or seconds <= 0.0:
		return
	# The existing component has no passive-only gate. Keep its passive accumulator untouched
	# while advancing the same compensated drink timer and notifying its existing speed consumers.
	var progression := actor.progression
	if progression.energy_boost_remaining <= 0.0:
		return
	if progression.energy_boost_remaining != _previous_energy_remaining:
		_energy_start = progression.energy_boost_remaining
		_energy_elapsed = 0.0
		_energy_error = 0.0
	var adjusted := seconds - _energy_error
	var elapsed := _energy_elapsed + adjusted
	_energy_error = (elapsed - _energy_elapsed) - adjusted
	_energy_elapsed = elapsed
	progression._data.energy_remaining = maxf(0.0, _energy_start - _energy_elapsed)
	progression._energy_error = 0.0
	_previous_energy_remaining = progression.energy_boost_remaining
	if progression.energy_boost_remaining == 0.0:
		progression._notify_speed_effects()

func _restore_progression(value: Player) -> void:
	var source := value.status.clock_advanced
	if source.is_connected(_advance_progression):
		source.disconnect(_advance_progression)
	if not source.is_connected(value.progression.tick):
		source.connect(value.progression.tick)

func _advance_weather(seconds: float) -> void:
	if seconds <= 0.0 or not is_finite(seconds):
		return
	var adjusted := seconds - _weather_error
	var end := _weather_elapsed + adjusted
	_weather_error = (end - _weather_elapsed) - adjusted
	while _weather_elapsed < end:
		var elapsed := minf(end - _weather_elapsed, maxf(0.0, _weather_boundary - _weather_elapsed))
		_weather_elapsed += elapsed
		WeatherSystem.check_remaining = maxf(0.0, _weather_boundary - _weather_elapsed)
		if elapsed > 0.0:
			WeatherSystem.advanced.emit(elapsed)
		if _weather_elapsed >= _weather_boundary:
			_weather_boundary += GameWeather.CHECK_SECONDS
			WeatherSystem.check_remaining = _weather_boundary - _weather_elapsed
			WeatherSystem.weather_checked.emit(false)

func _stop_precipitation(raining: bool, level: int) -> void:
	if raining:
		WeatherSystem.set_weather(false, level)

func suspend() -> void:
	if _weather_gated:
		TimeSystem.advanced.disconnect(_advance_weather)
		WeatherSystem.weather_changed.disconnect(_stop_precipitation)
		if not TimeSystem.advanced.is_connected(WeatherSystem.advance):
			TimeSystem.advanced.connect(WeatherSystem.advance)
		_weather_gated = false

func deactivate() -> void:
	suspend()
	if is_instance_valid(actor):
		_restore_progression(actor)
		actor.status.setup_environment(TimeSystem, WeatherSystem)
	actor = null
	if is_instance_valid(world) and is_instance_valid(world.atmosphere):
		world.atmosphere.process_mode = _atmosphere_mode
		world.atmosphere.setup(TimeSystem, WeatherSystem, world.player if is_instance_valid(world.player) else null, world.ground.level)

func _exit_tree() -> void:
	suspend()
