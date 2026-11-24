class_name CharacterStartingItem
extends Resource

@export var item_type: ItemResource
@export var quantity := 1
@export_range(0.0, 100.0) var durability := 100.0
@export_range(0.0, 100.0) var water_remaining := 100.0
@export var loaded_ammo: NumberItemResource
@export var loaded_rounds := 0
@export var in_pocket := false

func create_item() -> Item:
	if item_type == null or quantity < 1 or not is_finite(durability) or durability < 0.0 or durability > 100.0 \
			or not is_finite(water_remaining) or water_remaining < 0.0 or water_remaining > 100.0:
		return null
	var item := ItemCreator.create_from_resource(item_type)
	if item == null:
		return null
	if item is NumberItem:
		item.number = quantity
		item.water_remaining = water_remaining
	elif quantity != 1:
		return null
	if item is DurabilityItem:
		item.durability = durability
	if loaded_ammo != null:
		if not item is RangedWeapon or loaded_rounds < 1 or loaded_rounds > item.get_resource().mag_size:
			return null
		var ammo := ItemCreator.create_from_resource(loaded_ammo) as NumberItem
		if not item.accepts(ammo):
			return null
		ammo.number = loaded_rounds
		item.round = ammo
	elif loaded_rounds != 0:
		return null
	return item
