class_name DeployableResource
extends Resource

enum Placement { PREVIEW, AT_FEET }

@export var key: StringName
@export var title: StringName = &"Deploy"
@export var components: Array[RecipeIngredient] = []
@export var placement := Placement.PREVIEW
@export var placement_offset := Vector2.ZERO
@export var build_seconds := 3.0
@export var variants: Array[DeployableVariant] = []
@export var rotation_step := 0.0
@export var blocks_warm_zones := true
@export var requires_equipped := false
@export var build_sound: AudioStream

func matches(items: Array[Item]) -> bool:
	if key == &"" or components.is_empty() or items.size() != components.size() \
			or variants.is_empty() or not is_finite(build_seconds) or build_seconds <= 0.0 \
			or not placement_offset.is_finite() or not is_finite(rotation_step) \
			or not variants.all(func(value): return value != null and value.is_valid()):
		return false
	var found: Array[ItemResource] = []
	for item in items:
		if not Item.is_live(item) or found.has(item.resource):
			return false
		var component := ingredient_for(item.resource)
		if component == null or component.quantity <= 0 \
				or (item.number if item is NumberItem else 1) < component.quantity:
			return false
		found.append(item.resource)
	return true

func ingredient_for(resource: ItemResource) -> RecipeIngredient:
	for component in components:
		if component != null and component.item == resource:
			return component
	return null

func costs(items: Array[Item]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if matches(items):
		for item in items:
			result.append({"item": item, "amount": ingredient_for(item.resource).quantity})
	return result

func configuration() -> Dictionary:
	var ingredients := []
	for component in components:
		ingredients.append([component.item, component.quantity] if component != null else [])
	var appearances := []
	for variant in variants:
		appearances.append(variant.configuration() if variant != null else {})
	return {"key": key, "placement": placement, "placement_offset": placement_offset, "seconds": build_seconds,
		"components": ingredients, "variants": appearances, "rotation_step": rotation_step,
		"blocks_warm_zones": blocks_warm_zones, "requires_equipped": requires_equipped, "build_sound": build_sound}
