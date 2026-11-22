class_name WeaponHands
extends Node

signal held_weapon_changed(slot: PlayerInventory.EquipmentType)
signal switch_rejected(slot: PlayerInventory.EquipmentType)

enum HandMode { MAIN_WEAPON, PISTOL, MELEE_WEAPON }

@export var locks: ControlLocks
@export var inventory: PlayerInventory
@export var firer: RangedFirer
@onready var switch_timer: Timer = $SwitchTimer
var held_slot: PlayerInventory.EquipmentType = PlayerInventory.EquipmentType.MELEE_WEAPON:
	get:
		return _held_slot
var _held_slot: PlayerInventory.EquipmentType = PlayerInventory.EquipmentType.MELEE_WEAPON
var _held_item: Item

func _ready() -> void:
	inventory.equipment_changed.connect(_on_equipment_changed)
	inventory.slot_item_changed.connect(_on_slot_changed)
	locks.changed.connect(_sync_held_slot)

func request(slot: PlayerInventory.EquipmentType) -> bool:
	if not locks.allows(ControlLocks.COMBAT) or not switch_timer.is_stopped() or firer.is_reloading():
		return false
	if not _valid_slot(slot):
		switch_rejected.emit(slot)
		return false
	switch_timer.start()
	return set_held(slot)

func set_held(slot: PlayerInventory.EquipmentType) -> bool:
	if not _valid_slot(slot):
		return false
	var item := inventory.equipment_slots[slot]
	if slot != _held_slot or item != _held_item:
		_held_slot = slot
		_held_item = item
		held_weapon_changed.emit(slot)
	return true

func held_item() -> Item:
	var equipped := inventory.equipment_slots[_held_slot]
	return equipped if equipped == _held_item else null

func is_melee() -> bool:
	return _held_slot == PlayerInventory.EquipmentType.MELEE_WEAPON

func equip_ground_item(item: Item) -> void:
	if not item.is_equipment() or not locks.allows(ControlLocks.COMBAT):
		return
	for slot in [PlayerInventory.EquipmentType.MAIN_WEAPON, PlayerInventory.EquipmentType.PISTOL,
			PlayerInventory.EquipmentType.MELEE_WEAPON]:
		if inventory.equipment_slots[slot] == item:
			set_held(slot)
			return

func _valid_slot(slot: PlayerInventory.EquipmentType) -> bool:
	return slot == PlayerInventory.EquipmentType.MELEE_WEAPON or \
		(slot in [PlayerInventory.EquipmentType.MAIN_WEAPON, PlayerInventory.EquipmentType.PISTOL] \
		and inventory.equipment_slots[slot] != null)

func _on_equipment_changed(slot: int, _item: Item) -> void:
	_sync_slot(slot)

func _on_slot_changed(slot: int, _item: Item) -> void:
	_sync_slot(slot)

func _sync_slot(slot: int) -> void:
	if slot == _held_slot:
		_sync_held_slot()

func _sync_held_slot() -> void:
	# While locked, the selected slot survives the temporary empty slot during equipment replacement.
	if not locks.allows(ControlLocks.COMBAT):
		return
	if not _valid_slot(_held_slot):
		set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	else:
		set_held(_held_slot)
