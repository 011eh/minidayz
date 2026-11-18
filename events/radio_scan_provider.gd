class_name RadioScanProvider
extends ItemActions.ActionProvider

const RADIO := preload("res://item/res/craft/radio.tres")
const SCAN_COST := 10.0

var map_state: MinimapState

func _init(value: MinimapState) -> void:
	id = &"radio_scan"
	order = 40
	map_state = value

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	if can_execute(item, context, []):
		choices.append(ItemActions.Choice.new(&"Scan"))
	return choices

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return arguments.is_empty() and context.can_query_item(item) and item is DurabilityItem \
		and item.resource.id == RADIO.id and WorldActionContext.is_live(map_state) \
		and map_state.can_scan(context.inventory.owner as Player) \
		and not context.service.capture_item_source(item).is_empty()

func execute(item: Item, context: Object, arguments: Array) -> void:
	if not can_execute(item, context, arguments) or not context.can_access_item(item):
		return
	var actor := context.inventory.owner as Player
	if item.durability <= 0.0:
		actor.show_message(tr("The radio battery is empty."), &"failure")
		return
	var found := map_state.scan(actor)
	if found >= 0:
		(item as DurabilityItem).wear(SCAN_COST)
		actor.show_message(tr("Wreck locations added to the map.") if found > 0 else tr("No signals nearby."))
