extends PlayerState

func enter(_params: Dictionary) -> void:
	player.animator.show_pose(IDLE, player.weapon_hands.held_slot, player.last_direction, true)

func physics_update(_delta: float) -> void:
	player.get_input_direction()
	if player.is_moving():
		finished.emit(RUN)
		return
	if not machine.combat_input_enabled:
		return
	if player.weapon_hands.is_melee() and machine.attack_held:
		player.direction_to_mouse()
		finished.emit(MELEE_ATTACK)
	elif not player.weapon_hands.is_melee() and machine.aim_held:
		finished.emit(AIM)
