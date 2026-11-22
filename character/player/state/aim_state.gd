extends PlayerState

func enter(_params: Dictionary) -> void:
	player.animator.play_action(AIM, true)

func exit() -> void:
	player.ranged_firer.trigger(false, Vector2.ZERO)

func physics_update(_delta: float) -> void:
	player.get_input_direction()
	if not machine.aim_held:
		finished.emit(RUN if player.is_moving() else IDLE)
		return
	var direction := player.direction_to_mouse()
	player.animator.show_pose(AIM, player.weapon_hands.held_slot, direction)
	player.ranged_firer.trigger(machine.attack_held, direction)
