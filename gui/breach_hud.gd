class_name BreachHUD
extends Control

var controller: BreachWaveController
@onready var label: Label = $Layout/SafeArea/Bounds/Content/Wave
@onready var hint: Label = $Layout/SafeArea/Bounds/Content/Hint

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()

func setup(value: BreachWaveController) -> void:
	_disconnect_controller()
	controller = value
	if is_instance_valid(controller):
		controller.state_changed.connect(refresh)
		controller.wave_started.connect(_on_wave_started)
		controller.wave_cleared.connect(_on_wave_cleared)
		controller.tree_exiting.connect(_on_controller_exiting, CONNECT_ONE_SHOT)
	refresh()

func _disconnect_controller() -> void:
	if not is_instance_valid(controller):
		controller = null
		return
	if controller.state_changed.is_connected(refresh):
		controller.state_changed.disconnect(refresh)
	if controller.wave_started.is_connected(_on_wave_started):
		controller.wave_started.disconnect(_on_wave_started)
	if controller.wave_cleared.is_connected(_on_wave_cleared):
		controller.wave_cleared.disconnect(_on_wave_cleared)
	var exiting := _on_controller_exiting
	if controller.tree_exiting.is_connected(exiting):
		controller.tree_exiting.disconnect(exiting)

func _on_controller_exiting() -> void:
	_disconnect_controller()
	controller = null
	refresh()

func refresh() -> void:
	if not is_instance_valid(controller):
		visible = false
		return
	visible = true
	label.text = tr("Breach (Wave %d)") % controller.wave_number
	hint.text = tr("Press to start the next wave") if controller.preparing else tr("Wave in progress")

func _on_wave_started(_wave: int, _multiplier: int, _enemy_count: int) -> void:
	if is_instance_valid(controller) and is_instance_valid(controller.player):
		controller.player.show_message("Incoming wave (Wave %d)", &"info", [controller.wave_number])

func _on_wave_cleared(_wave: int) -> void:
	if is_instance_valid(controller) and is_instance_valid(controller.player):
		controller.player.show_message("Area clear, supply drop in your area.", &"success")
