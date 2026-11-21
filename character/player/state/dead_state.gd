extends PlayerState

func can_enter() -> bool:
	return player.status.health <= 0.0

func enter(_params: Dictionary) -> void:
	player.locks.set_locked(self, ControlLocks.ALL, true)
	(machine.get_state(MELEE_ATTACK) as PlayerMeleeAttackState).cancel_swing()
	player.animator.play_death()

func exit() -> void:
	player.locks.remove_lock(self)
