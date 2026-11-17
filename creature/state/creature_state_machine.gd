class_name CreatureStateMachine
extends StateMachine

var creature: CreatureBody

func _ready() -> void:
	creature = get_parent() as CreatureBody
	setup(creature)

func set_state(state_name: StringName, restart := false) -> void:
	transition_to(state_name, {}, restart)

func _on_state_selected(state: State) -> void:
	creature.set_engaged((state as CreatureState).engages_target())

func tick(delta: float) -> void:
	physics_update(delta)

func on_think() -> void:
	if current != null:
		(current as CreatureState).on_think()

func on_noise(position: Vector2) -> void:
	if current != null:
		(current as CreatureState).on_noise(position)

func on_damaged() -> void:
	if current != null:
		(current as CreatureState).on_damaged()

func animation_for(owner_creature: CreatureBody) -> String:
	return (current as CreatureState).animation(owner_creature) if current != null else ""
