class_name StatusUI
extends Control

const NORMAL_RESTORE_ICON: AtlasTexture = preload("res://gui/status/icons/restore_normal.tres")
const FAST_RESTORE_ICON: AtlasTexture = preload("res://gui/status/icons/restore_fast.tres")
const SICK_FIRST_ICON: AtlasTexture = preload("res://gui/status/icons/sick_first.tres")
const SICK_SECOND_ICON: AtlasTexture = preload("res://gui/status/icons/sick_second.tres")

var status: PlayerStatus
var bleeding_tween: Tween
var sick_tween: Tween
var _bindings := SignalBindings.new()

func _ready() -> void:
	%RestoreIcon.hide()
	%BleedingIcon.hide()
	%SickIcon.hide()
	_disconnect_status()

func setup(value: PlayerStatus) -> void:
	if is_instance_valid(value) and not value.is_queued_for_deletion() and status == value:
		return
	_disconnect_status()
	status = value
	if not is_instance_valid(status) or status.is_queued_for_deletion():
		status = null
		return
	_bindings.bind(status.status_changed, update_status_ui)
	_bindings.bind(status.bleeding_state_changed, _on_bleeding_changed)
	_bindings.bind(status.sick_state_changed, _on_sick_changed)
	_bindings.bind(status.restore_state_changed, _on_restore_changed)
	for panel in [%HealthPanel, %ThirstPanel, %HungerPanel, %TemperaturePanel]:
		panel.show()
	update_status_ui()
	_on_bleeding_changed(status.is_bleeding)
	_on_sick_changed(status.is_sick)
	_on_restore_changed(status.get_restore_state())

func _disconnect_status() -> void:
	_bindings.clear()
	_on_bleeding_changed(false)
	_on_sick_changed(false)
	%RestoreIcon.hide()
	for panel in [%HealthPanel, %ThirstPanel, %HungerPanel, %TemperaturePanel]:
		panel.set_value(0.0)
		panel.hide()

func _on_bleeding_changed(value: bool) -> void:
	if bleeding_tween != null:
		bleeding_tween.kill()
		bleeding_tween = null
	%BleedingIcon.visible = value
	if value:
		bleeding_tween = %HealthPanel.create_tween().set_loops()
		bleeding_tween.tween_callback(%BleedingIcon.show).set_delay(1.0)
		bleeding_tween.tween_callback(%BleedingIcon.hide).set_delay(1.0)

func _on_sick_changed(value: bool) -> void:
	if sick_tween != null:
		sick_tween.kill()
		sick_tween = null
	_set_sick_icon(SICK_FIRST_ICON)
	%SickIcon.visible = value
	if value:
		sick_tween = %HealthPanel.create_tween().set_loops()
		sick_tween.tween_callback(_set_sick_icon.bind(SICK_FIRST_ICON)).set_delay(1.0)
		sick_tween.tween_callback(_set_sick_icon.bind(SICK_SECOND_ICON)).set_delay(1.0)

func _set_sick_icon(texture: AtlasTexture) -> void:
	%SickIcon.texture = texture

func _on_restore_changed(state: int) -> void:
	if not is_instance_valid(status):
		%RestoreIcon.hide()
		return
	%RestoreIcon.visible = state != status.NOT_RESTORING
	if state == status.FAST_RESTORING:
		%RestoreIcon.texture = FAST_RESTORE_ICON
	else:
		%RestoreIcon.texture = NORMAL_RESTORE_ICON

func update_status_ui() -> void:
	if not is_instance_valid(status) or status.is_queued_for_deletion():
		return
	%HealthPanel.set_value(status.health)
	%ThirstPanel.set_value(status.thirst)
	%HungerPanel.set_value(status.hunger)
	%TemperaturePanel.set_value(status.temperature)
