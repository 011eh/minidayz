class_name CreatureChaseState
extends CreatureState

## Moves straight at the target (collision sliding + unstuck rule). Melee types switch to Attack on
## contact; shooters fire their weapon in bursts while the target is in sight.

var _volley_left := 0.0
var _burst_left := 0
var _gap_left := 0.0

func engages_target() -> bool:
	return true

func on_think() -> void:
	if not creature.target_visible and not creature.touching_target():
		finished.emit(&"Idle")

func enter(_params: Dictionary) -> void:
	_burst_left = 0

func physics_update(delta: float) -> void:
	if creature.target == null:
		finished.emit(&"Idle")
		return
	if creature.resource.has_melee() and creature.touching_target():
		finished.emit(&"Attack")
		return
	var to_target := creature.target.global_position - creature.global_position
	if creature.weapon != null:
		_shoot(delta)
	if to_target.length() > CreatureBody.CONTACT_DISTANCE:
		creature.move_along(to_target, creature.chase_speed, delta, true)
	else:
		creature.stop()
		creature.face(to_target)

## Every(interval) while the target is held: the first volley leaves as soon as the target is seen.
func _shoot(delta: float) -> void:
	var weapon := creature.weapon
	_volley_left -= delta
	if _burst_left > 0:
		_gap_left -= delta
		if _gap_left <= 0.0:
			_burst_left -= 1
			_gap_left += weapon.burst_gap
			creature.shoot_at_target()
		return
	if _volley_left <= 0.0 and creature.target_visible:
		_volley_left = weapon.interval
		creature.shoot_at_target()
		_burst_left = weapon.burst - 1
		_gap_left = weapon.burst_gap

func animation(owner_creature: CreatureBody) -> String:
	var suffix := owner_creature.direction_suffix()
	return pick_animation(owner_creature, ["run_" + suffix, "walk_" + suffix])
