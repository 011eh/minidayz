class_name ActionProgress
extends ProgressBar

@export var status: PlayerStatus

var duration := 0.0

func _ready() -> void:
	if is_instance_valid(status):
		status.item_use_state_changed.connect(_sync_action)
	_sync_action(is_instance_valid(status) and status.action_runner.active)

func _process(_delta: float) -> void:
	if is_instance_valid(status) and status.action_runner.active:
		_update_progress()

func _sync_action(active: bool) -> void:
	visible = active
	set_process(active)
	duration = 0.0
	if not active:
		set_value_no_signal(0.0)
		return
	var action: Dictionary = status.to_dict().action
	var saved_duration: Variant = action.get("duration")
	if saved_duration is float or saved_duration is int:
		if is_finite(float(saved_duration)) and float(saved_duration) >= 0.0:
			duration = float(saved_duration)
	elif action.get("kind") == "item":
		var resource := ItemCreator.get_resource(int(action.get("id", -1))) as NumberItemResource
		if resource != null:
			if action.get("intent") == PlayerStatus.ItemUseKind.BANDAGE:
				duration = resource.bandage_seconds
			elif resource.consumable != null:
				duration = resource.consumable.use_seconds
	duration = maxf(duration, status.item_use_remaining)
	_update_progress()

func _update_progress() -> void:
	set_value_no_signal(clampf(1.0 - status.item_use_remaining / duration, 0.0, 1.0) if duration > 0.0 else 1.0)
