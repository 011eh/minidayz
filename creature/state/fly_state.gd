class_name CreatureFlyState
extends CreatureState


var _direction := Vector2.UP
var _speed := 0.0
var _fade: Tween

func enter(_params: Dictionary) -> void:
	_direction = Vector2.RIGHT.rotated(deg_to_rad(180.0 + roundf(creature.rng.randf() * 180.0)))
	_speed = creature.resource.fly_speed
	creature.face(_direction)
	creature.play_sound(creature.resource.takeoff_sound)
	_fade = creature.create_tween()
	_fade.pause()
	var seconds := creature.resource.fly_fade_seconds
	_fade.tween_interval(maxf(0.0, seconds - 1.0))
	_fade.tween_property(creature, ^"modulate:a", 0.0, minf(seconds, 1.0))
	_fade.finished.connect(creature.remove_quietly)

func exit() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()

func think_interval() -> float:
	return CreatureBody.CROW_CHECK_INTERVAL

func can_take_damage() -> bool:
	return false

func physics_update(delta: float) -> void:
	_speed += creature.resource.fly_acceleration * delta
	creature.global_position += _direction * _speed * delta
	_fade.custom_step(delta)

func animation(owner_creature: CreatureBody) -> String:
	return "fly_" + owner_creature.direction_suffix()
