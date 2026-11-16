class_name VehicleInteraction
extends InteractionArea

func can_interact() -> bool:
	var vehicle := get_parent() as DrivableVehicle
	return super.can_interact() and vehicle != null and vehicle.driver == null and not vehicle.is_destroyed()

func _on_interact(actor: Node) -> void:
	var vehicle := get_parent() as DrivableVehicle
	if vehicle != null and actor is Player:
		vehicle.enter(actor)
