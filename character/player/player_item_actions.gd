class_name PlayerItemActions
extends ItemActions

func resolve_action(data: Dictionary, resolve_target: Callable = Callable(), restored_thirst: float = NAN) -> Dictionary:
	if not is_instance_valid(inventory) or not VehicleActionPolicy.allows_saved_action(inventory.owner, data):
		return {}
	if data.get("kind") in ["vehicle_refuel", "vehicle_repair"]:
		var provider := _find_provider(&"vehicle_maintenance") as VehicleMaintenanceProvider
		return provider.restore_action(inventory.owner, data, resolve_target) if provider != null else {}
	return super.resolve_action(data, resolve_target, restored_thirst)
