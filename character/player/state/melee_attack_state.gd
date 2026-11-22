class_name PlayerMeleeAttackState
extends PlayerState

@onready var swing_timer: Timer = $SwingTimer

func _ready() -> void:
	swing_timer.timeout.connect(_on_swing_finished)

func can_enter() -> bool:
	return super.can_enter() and player.locks.allows(ControlLocks.COMBAT) \
		and swing_timer.is_stopped() and player.melee_attacker.can_swing()

func enter(_params: Dictionary) -> void:
	swing_timer.start()
	var direction := player.direction_to_mouse()
	player.melee_attacker.swing(direction)
	if not player.is_moving():
		player.animator.show_pose(MELEE_ATTACK, player.weapon_hands.held_slot, direction, true)

func physics_update(_delta: float) -> void:
	player.get_input_direction()
	if player.is_moving():
		finished.emit(RUN)

func cancel_swing() -> void:
	swing_timer.stop()

func _on_swing_finished() -> void:
	if machine.current == self:
		finished.emit(RUN if player.is_moving() else IDLE)
