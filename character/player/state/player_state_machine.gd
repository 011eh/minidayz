class_name PlayerStateMachine
extends StateMachine

const WeaponState = WeaponHands.HandMode

var player: Player
var attack_held := false
var aim_held := false
var combat_input_enabled: bool:
	get:
		return player.locks.allows(ControlLocks.COMBAT)

func setup(context: Node) -> void:
	var next_player := context as Player
	if next_player == null:
		return
	if is_instance_valid(player) and player != next_player:
		if player.locks.changed.is_connected(_on_locks_changed):
			player.locks.changed.disconnect(_on_locks_changed)
		if player.weapon_hands.held_weapon_changed.is_connected(_on_held_weapon_changed):
			player.weapon_hands.held_weapon_changed.disconnect(_on_held_weapon_changed)
	player = next_player
	super.setup(context)
	for child in get_children():
		if child is PlayerState:
			child.machine = self
	if not player.locks.changed.is_connected(_on_locks_changed):
		player.locks.changed.connect(_on_locks_changed)
	if not player.weapon_hands.held_weapon_changed.is_connected(_on_held_weapon_changed):
		player.weapon_hands.held_weapon_changed.connect(_on_held_weapon_changed)

func _input(event: InputEvent) -> void:
	if event.is_action_released(&"attack"):
		attack_held = false
	if event.is_action_released(&"aim"):
		aim_held = false

func _unhandled_input(event: InputEvent) -> void:
	if player == null or not combat_input_enabled:
		return
	if event.is_action_pressed(&"attack"):
		attack_held = true
	elif event.is_action_pressed(&"aim"):
		aim_held = true
	elif event.is_action_pressed(&"reload"):
		player.ranged_firer.start_reload()
	elif event.is_action_pressed(&"with_rifle"):
		player.weapon_hands.request(PlayerInventory.EquipmentType.MAIN_WEAPON)
	elif event.is_action_pressed(&"with_pistol"):
		player.weapon_hands.request(PlayerInventory.EquipmentType.PISTOL)
	elif event.is_action_pressed(&"with_melee"):
		player.weapon_hands.request(PlayerInventory.EquipmentType.MELEE_WEAPON)
	else:
		handle_input(event)
		return
	get_viewport().set_input_as_handled()

func _on_locks_changed() -> void:
	if not combat_input_enabled:
		attack_held = false
		aim_held = false
		if current is PlayerMeleeAttackState or current == get_state(PlayerState.AIM):
			transition_to(PlayerState.RUN if player.is_moving() else PlayerState.IDLE)

func _on_held_weapon_changed(_slot: PlayerInventory.EquipmentType) -> void:
	if player.weapon_hands.is_melee() and current == get_state(PlayerState.AIM):
		transition_to(PlayerState.RUN if player.is_moving() else PlayerState.IDLE)
