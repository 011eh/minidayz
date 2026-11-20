extends Resource

class_name ItemResource


@export
var id := 0
@export
var item_name: StringName
@export
var texture: Texture

enum EquipSlot { NONE = -1, PLAYER_SLOT, CLOTHES, PANTS, HELMET, VEST, BACKPACK, MAIN_WEAPON, PISTOL, MELEE_WEAPON }

@export var instance_script: Script
@export var category: StringName
@export var equip_slot: EquipSlot = EquipSlot.NONE
@export var equip_on_pickup := false
@export var fits_in_container := true
@export var icon: AtlasTexture
@export var slot_icon: AtlasTexture
@export var icon_rotation_degrees := 0.0
@export var world_hframes := 1
@export var world_vframes := 1
@export var world_frame := 0
@export var cull_exempt := false

func create_instance() -> Item:
	if instance_script == null or not instance_script.can_instantiate():
		return null
	var instance: Variant = instance_script.new()
	if not instance is Item:
		return null
	instance.resource = self
	return instance
