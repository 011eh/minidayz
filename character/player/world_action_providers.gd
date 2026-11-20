class_name PlayerWorldActionProviders
extends RefCounted

class WaterFill extends WaterFillProvider:
	func can_execute(item: Item, context: Object, arguments: Array) -> bool:
		return VehicleActionPolicy.allows(context.inventory.owner) and super.can_execute(item, context, arguments)

	func execute(item: Item, context: Object, arguments: Array) -> void:
		if VehicleActionPolicy.allows(context.inventory.owner, true):
			super.execute(item, context, arguments)

class Fishing extends FishingProvider:
	func can_execute(item: Item, context: Object, arguments: Array) -> bool:
		return VehicleActionPolicy.allows(context.inventory.owner) and super.can_execute(item, context, arguments)

	func execute(item: Item, context: Object, arguments: Array) -> void:
		if VehicleActionPolicy.allows(context.inventory.owner, true):
			super.execute(item, context, arguments)

class RawFood extends RawFoodProvider:
	func can_execute(item: Item, context: Object, arguments: Array) -> bool:
		return super.can_execute(item, context, arguments) and (arguments[0] == &"eat_raw" \
			or VehicleActionPolicy.allows(context.inventory.owner))

	func execute(item: Item, context: Object, arguments: Array) -> void:
		if arguments == [&"cook"] and not VehicleActionPolicy.allows(context.inventory.owner, true):
			return
		super.execute(item, context, arguments)

	func restore_action(actor: Node, item: NumberItem, data: Dictionary, fireplace: Variant = null) -> Dictionary:
		return super.restore_action(actor, item, data, fireplace) if VehicleActionPolicy.allows_saved_action(actor, data) else {}

	func _finish(actor_ref: WeakRef, service: RefCounted, item: NumberItem, record: Dictionary, cooking: bool) -> void:
		if cooking and not VehicleActionPolicy.allows(actor_ref.get_ref() as Node):
			_release(actor_ref)
			return
		super._finish(actor_ref, service, item, record, cooking)

class CampfireLighting extends CampfireProvider:
	func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
		return super.collect(item, context) if VehicleActionPolicy.allows(context.inventory.owner) else []

	func can_execute(item: Item, context: Object, arguments: Array) -> bool:
		return VehicleActionPolicy.allows(context.inventory.owner) and super.can_execute(item, context, arguments)

	func execute(item: Item, context: Object, arguments: Array) -> void:
		if VehicleActionPolicy.allows(context.inventory.owner, true):
			super.execute(item, context, arguments)

	func _finish(service: RefCounted, item: Item, record: Dictionary) -> void:
		if not VehicleActionPolicy.allows(record.actor.get_ref() as Node):
			_release(record)
			return
		super._finish(service, item, record)

class Planting extends PlantProvider:
	func can_execute(item: Item, context: Object, arguments: Array) -> bool:
		return VehicleActionPolicy.allows(context.inventory.owner) and super.can_execute(item, context, arguments)

	func execute(item: Item, context: Object, arguments: Array) -> void:
		if VehicleActionPolicy.allows(context.inventory.owner, true):
			super.execute(item, context, arguments)
