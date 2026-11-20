class_name Recipe
extends Resource

enum ResultQuantity { FIXED, FIRST_STACK, SECOND_STACK }

@export var components: Array[RecipeIngredient] = []
@export var result: ItemResource
@export var result_quantity: int = 1
@export var result_quantity_rule: ResultQuantity = ResultQuantity.FIXED
@export var craft_seconds := 0.0
@export var drop_at_feet := false

func get_component(item_resource: ItemResource) -> RecipeIngredient:
	for component in components:
		if component != null and component.item == item_resource:
			return component
	return null

func can_craft(item1: Variant, item2: Variant, inventory: PlayerInventory = null) -> bool:
	if not is_finite(craft_seconds) or craft_seconds < 0.0:
		return false
	if not item1 is Item or not Item.is_live(item1) or not item2 is Item or not Item.is_live(item2) or item1 == item2 or components.size() != 2 or result == null:
		return false
	var first := get_component(item1.resource)
	var second := get_component(item2.resource)
	if first == null or second == null or first == second:
		return false
	for item: Item in [item1, item2]:
		var component := get_component(item.resource)
		var available: int = item.number if item is NumberItem else 1
		if component.quantity <= 0 or available < component.quantity:
			return false
		if inventory != null and not inventory.can_accept_item(item):
			return false
		if component.requires_equipped and (inventory == null or not inventory.equipment_slots.has(item)):
			return false
		if component.requires_usable_tool_when_equipped:
			if not item is DurabilityItem:
				return false
			if inventory != null and inventory.equipment_slots.has(item) and item.durability <= 0.0:
				return false
	return true

func output_quantity(item1: Item, item2: Item) -> int:
	if result_quantity_rule == ResultQuantity.FIXED:
		return result_quantity
	var component := components[0 if result_quantity_rule == ResultQuantity.FIRST_STACK else 1]
	var item := item1 if item1.resource == component.item else item2
	return item.number if item is NumberItem else 0
