class_name ItemPickupInteraction
extends InteractionArea

func _ready() -> void:
	var world_item := owner as WorldItem
	if world_item != null:
		world_item.instance_taken.connect(_on_item_taken)

func _on_item_taken(item: Item) -> void:
	var inventory := PlayerInventory.get_inventory_owner(item)
	if inventory != null and inventory.owner is Player:
		(inventory.owner as Player).weapon_hands.equip_ground_item(item)

func can_interact() -> bool:
	var world_item := owner as WorldItem
	return super.can_interact() and world_item != null and world_item.instance != null \
			and world_item.instance.resource != null and Item.is_live(world_item.instance) \
			and PlayerInventory.get_inventory_owner(world_item.instance) == null

func interact(actor: Node) -> void:
	if is_instance_valid(actor) and _can_pick_up(actor as Player):
		super.interact(actor)

func _can_pick_up(player: Player) -> bool:
	var world_item := owner as WorldItem
	return player != null and is_live() and world_item != null \
			and player.inventory.can_accept_item(world_item.instance)

func _on_interact(actor: Node) -> void:
	var player := actor as Player
	if not _can_pick_up(player):
		return
	var world_item := owner as WorldItem
	if world_item.instance.resource.category == &"melee" and player.inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] != null:
		player.inventory.drop_item(PlayerInventory.EquipmentType.MELEE_WEAPON)
	world_item.collect(player.inventory)
