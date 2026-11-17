class_name DeployProvider
extends ItemActions.ActionProvider

func _init() -> void:
	id = &"deployment"
	order = 20

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	return _collect([item], context)

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return _can_execute([item], context, arguments)

func execute(item: Item, context: Object, arguments: Array) -> void:
	_execute([item], context, arguments)

func collect_pair(first: Item, second: Item, context: Object) -> Array[ItemActions.Choice]:
	return _collect([first, second], context)

func can_execute_pair(first: Item, second: Item, context: Object, arguments: Array) -> bool:
	return _can_execute([first, second], context, arguments)

func execute_pair(first: Item, second: Item, context: Object, arguments: Array) -> void:
	_execute([first, second], context, arguments)

func _collect(items: Array[Item], context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	var controller := _controller(context)
	if controller != null and controller.catalog != null:
		for entry in controller.catalog.matching(items):
			if _can_execute(items, context, [entry]):
				choices.append(ItemActions.Choice.new(entry.title, [entry]))
	return choices

func _can_execute(items: Array[Item], context: Object, arguments: Array) -> bool:
	if arguments.size() != 1 or not arguments[0] is DeployableResource:
		return false
	var controller := _controller(context)
	return controller != null and items.all(func(item): return context.can_query_item(item)) \
		and controller.can_start(arguments[0], items)

func _execute(items: Array[Item], context: Object, arguments: Array) -> void:
	if _can_execute(items, context, arguments) and items.all(func(item): return context.can_access_item(item)):
		_controller(context).start(arguments[0], items)

func _controller(context: Object) -> DeployController:
	return context.inventory.owner.get_node_or_null(^"DeployController") as DeployController \
		if WorldActionContext.is_live(context.inventory.owner) else null
