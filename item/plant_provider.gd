class_name PlantProvider
extends ItemActions.ActionProvider

func _init() -> void:
	id = &"planting"
	order = 22

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	if can_execute(item, context, []):
		choices.append(ItemActions.Choice.new(&"Plant"))
	return choices

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return arguments.is_empty() and context.can_query_item(item) and PlantController.usable_source(item) \
		and WorldActionContext.is_live(context.inventory.owner) \
		and WorldActionContext.is_live(context.inventory.owner.get_node_or_null(^"PlantController"))

func execute(item: Item, context: Object, arguments: Array) -> void:
	if can_execute(item, context, arguments) and context.can_access_item(item):
		(context.inventory.owner.get_node(^"PlantController") as PlantController).start(item)
