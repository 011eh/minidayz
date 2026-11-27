class_name BreachWaveButton
extends InteractionArea

var controller: BreachWaveController

func setup(value: BreachWaveController) -> void:
	if is_instance_valid(controller) and controller.state_changed.is_connected(refresh):
		controller.state_changed.disconnect(refresh)
	controller = value
	if is_instance_valid(controller):
		controller.state_changed.connect(refresh)
	refresh()

func refresh() -> void:
	enabled = is_instance_valid(controller) and controller.preparing
	visible = enabled

func can_interact() -> bool:
	return super.can_interact() and is_instance_valid(controller) \
		and is_instance_valid(controller.player) and is_instance_valid(controller.world) \
		and controller.player == controller.world.player and controller.world.is_ancestor_of(controller.player)

func _on_interact(actor: Node) -> void:
	if is_instance_valid(controller) and actor == controller.player:
		controller.press_button()
