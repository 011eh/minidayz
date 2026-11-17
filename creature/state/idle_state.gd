class_name CreatureIdleState
extends CreatureState


var _period := -1.0
var _left := 0.0

func on_think() -> void:
	if creature.target_visible:
		acquire_target()

func on_noise(position: Vector2) -> void:
	investigate(position + creature.jitter(creature.resource.alert_jitter) - creature.global_position,
		creature.alert_speed, creature.resource.alert_seconds)

func on_damaged() -> void:
	investigate(Vector2.ZERO, creature.alert_speed, CreatureBody.HIT_STAGGER_SECONDS)

func enter(_params: Dictionary) -> void:
	creature.stop()
	if _period < 0.0 and not creature.resource.walk_timer_choices.is_empty():
		var choices := creature.resource.walk_timer_choices
		_period = choices[creature.rng.randi_range(0, choices.size() - 1)]
		_left = _period

func physics_update(delta: float) -> void:
	creature.stop()
	if _period <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_left += _period
		if creature.can_wander and creature.rng.randf() < creature.resource.walk_chance:
			finished.emit(&"Wander")
