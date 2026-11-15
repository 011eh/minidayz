class_name WaterFillProvider
extends ItemActions.ActionProvider

func _init() -> void:
	id = &"water_fill"
	order = 10

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	if can_execute(item, context, []):
		choices.append(ItemActions.Choice.new(&"Fill"))
	return choices

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return arguments.is_empty() and context.can_query_item(item) and WaterPump.fill_ratio(item) > 0.0

func execute(item: Item, context: Object, arguments: Array) -> void:
	if not can_execute(item, context, arguments) or not context.can_access_item(item) \
			or not WorldActionContext.is_live(context.inventory.owner):
		return
	var actor := context.inventory.owner as Node
	if item.water_remaining >= WaterPump.CONTAINER_CAPACITY:
		actor.call("show_message", tr("It's already full."), &"failure")
		return
	var pump := WaterPump.find_for(actor)
	if pump != null:
		pump.fill(actor, item)
	elif is_instance_valid(actor) and actor.has_method("show_message"):
		actor.call("show_message", tr("I need a water pump for that."), &"failure")
