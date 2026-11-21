extends PlayerState

func enter(_params: Dictionary) -> void:
	player.animator.play_action(RUN)

func physics_update(_delta: float) -> void:
	player.get_input_direction()
	if player.is_moving():
		player.animator.show_pose(RUN, player.weapon_hands.held_slot, player.velocity)
	else:
		finished.emit(IDLE)
		return
	if not machine.combat_input_enabled:
		return
	if player.weapon_hands.is_melee() and machine.attack_held:
		finished.emit(MELEE_ATTACK)
	elif not player.weapon_hands.is_melee() and machine.aim_held:
		finished.emit(AIM)
