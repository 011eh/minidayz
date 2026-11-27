class_name LevelChangeController
extends Node

const REPAIR_PUSH_WEST := Vector2(-100.0, 0.0)

var world: GameWorld
var dialog: Control
var _layer: CanvasLayer
var _pending_boat: IslandBoat
var _pending_actor: Player
var _pending_payment_item: Item
var _can_confirm := false
var _description: Label
var _modal_active := false
var _modal_bindings := SignalBindings.new()

func setup(value: GameWorld) -> void:
	world = value
	_layer = CanvasLayer.new()
	_layer.name = &"LevelChangeMenu"
	_layer.layer = 6
	add_child(_layer)
	dialog = preload("res://gui/dialog/menu_dialog.tscn").instantiate() as Control
	dialog.visible = false
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_layer.add_child(dialog)
	dialog.confirmed.connect(_confirm)
	dialog.canceled.connect(_cancel)
	_description = Label.new()
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_description.custom_minimum_size = Vector2(286, 70)
	dialog.body.add_child(_description)

func request(boat: IslandBoat, actor: Player) -> bool:
	if not _can_request(boat, actor) or dialog.visible:
		return false
	boat.mark_discovered()
	_pending_boat = boat
	_pending_actor = actor
	world.inventory_ui.close_inventory()
	world.perk_panel.close()
	if WorldActionContext.is_live(world.minimap):
		world.minimap.close()
	var payment_item := _find_payment_item(actor, boat.required_project_item_id())
	var has_item := payment_item != null
	_can_confirm = boat.repaired or has_item
	_pending_payment_item = payment_item
	_modal_active = true
	_modal_bindings.bind(boat.tree_exiting, _clear_pending)
	_modal_bindings.bind(actor.tree_exiting, _clear_pending)
	_modal_bindings.bind(world.player_bound, _on_player_bound)
	if boat.repaired:
		dialog.configure("Prepare to leave?", "Depart", true)
		_description.text = tr("You cannot return to this island after leaving.")
	else:
		dialog.configure("Island boat", boat.repair_action() if has_item else "Close", has_item)
		_description.text = boat.repair_message(has_item)
	_pending_actor.locks.set_locked(dialog, ControlLocks.ALL, true)
	get_tree().paused = true
	dialog.show()
	return true

func _can_request(boat: IslandBoat, actor: Player) -> bool:
	return WorldActionContext.is_live(world) and world.is_world_ready and world.player == actor \
		and WorldActionContext.is_live(boat) and world.island_boat == boat \
		and GameConfig.game_mode == GameConfig.GameMode.NORMAL and WorldActionContext.is_live(actor) \
		and not get_tree().paused and actor.status.health > 0.0 and actor.input_enabled and not actor.is_driving() \
		and actor.can_process() and actor.locks.allows(ControlLocks.INTERACT) \
		and actor.deploy_controller.state == DeployController.State.IDLE and not world.world_state.in_bunker \
		and boat.contact.overlaps_area(actor.status.heat_probe)

func can_depart(boat: IslandBoat, actor: Player) -> bool:
	return _can_request(boat, actor) and boat.repaired

func _confirm(_value: Variant) -> void:
	var boat := _pending_boat
	var actor := _pending_actor
	var payment_item := _pending_payment_item
	var allowed := _can_confirm
	_clear_pending()
	if not allowed or not _can_request(boat, actor):
		_push_away(actor, boat)
		return
	if not boat.repaired:
		if not Item.is_live(payment_item) or _find_payment_item(actor, boat.required_project_item_id()) != payment_item \
				or not actor.inventory.consume_item(payment_item, 1):
			actor.show_message("You need %s.", &"warning", [InterfaceMessage.new(boat.required_project_item_name())])
			_push_away(actor, boat)
			return
		boat.complete_repair()
		_push_away(actor, boat)
		return
	var result := await SaveSystem.change_level(boat, actor)
	if result != OK and WorldActionContext.is_live(actor):
		_push_away(actor, boat)
		actor.show_message(SaveSystem.display_message.source, &"warning", SaveSystem.display_message.arguments)

func _cancel() -> void:
	var boat := _pending_boat
	var actor := _pending_actor
	_clear_pending()
	_push_away(actor, boat)

func _find_payment_item(actor: Player, project_item_id: int) -> Item:
	var priority := [PlayerInventory.EquipmentType.PLAYER_SLOT, PlayerInventory.EquipmentType.PANTS,
		PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EquipmentType.VEST, PlayerInventory.EquipmentType.BACKPACK]
	for equipment_type in priority:
		var gear := actor.inventory.equipment_slots[equipment_type] as Gear
		if gear == null:
			continue
		for item in gear.slots:
			if Item.is_live(item) and item.get_item_id() == project_item_id:
				return item
	return null

func _push_away(actor: Player, boat: IslandBoat) -> void:
	if WorldActionContext.is_live(actor) and WorldActionContext.is_live(boat) \
			and actor == world.player and boat == world.island_boat:
		actor.global_position = boat.global_position + REPAIR_PUSH_WEST
		actor.velocity = Vector2.ZERO

func _clear_pending() -> void:
	if not _modal_active:
		return
	_modal_active = false
	_modal_bindings.clear()
	if is_instance_valid(_pending_actor):
		_pending_actor.locks.remove_lock(dialog)
	_pending_actor = null
	_pending_boat = null
	_pending_payment_item = null
	_can_confirm = false
	dialog.hide()
	get_tree().paused = false

func _on_player_bound(_actor: Player) -> void:
	_clear_pending()

func _exit_tree() -> void:
	_clear_pending()
