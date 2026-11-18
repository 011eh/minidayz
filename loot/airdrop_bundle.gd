@tool
class_name AirdropBundle
extends Resource

@export var deliveries: Array[AirdropDelivery] = []

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if deliveries.is_empty():
		errors.append("Airdrop bundle requires at least one delivery")
	for delivery in deliveries:
		if delivery == null:
			errors.append("Airdrop bundle contains an empty delivery")
		else:
			errors.append_array(delivery.validation_errors())
	return errors
