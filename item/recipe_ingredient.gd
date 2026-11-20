class_name RecipeIngredient
extends Resource

enum QuantityRule { FIXED, SELECTED_STACK }

@export var item: ItemResource
@export var quantity: int = 1
@export var consumed: bool = true
@export var quantity_rule: QuantityRule = QuantityRule.FIXED
@export var requires_equipped: bool = false
@export var requires_usable_tool_when_equipped := false
@export var durability_per_result := 0.0

func amount_for(item: Item) -> int:
	return item.number if quantity_rule == QuantityRule.SELECTED_STACK and item is NumberItem else quantity
