class_name FishingProvider
extends ItemActions.ActionProvider

var rng: RandomNumberGenerator

func to_dict() -> Dictionary:
	return {"rng": SaveRecord.rng_to_dict(rng) if rng != null else null}

func from_dict(record: Dictionary) -> bool:
	if not record.has("rng") or (record.rng != null and not SaveRecord.valid_rng(record.rng)):
		return false
	if record.rng == null:
		rng = null
	else:
		if rng == null:
			rng = RandomNumberGenerator.new()
		SaveRecord.restore_rng(rng, record.rng)
	return true

func _init() -> void:
	id = &"fishing"
	order = 10

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	if can_execute(item, context, []):
		choices.append(ItemActions.Choice.new(&"Fish"))
	return choices

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return arguments.is_empty() and context.can_query_item(item) and FishNest.usable_rod(item)

func execute(item: Item, context: Object, arguments: Array) -> void:
	if not can_execute(item, context, arguments) or not context.can_access_item(item) \
			or not WorldActionContext.is_live(context.inventory.owner):
		return
	var actor := context.inventory.owner as Node
	if rng == null:
		rng = RandomNumberGenerator.new()
		var service := LootProvider.service_for(actor)
		var source := service.get("rng") as RandomNumberGenerator if service != null else null
		rng.seed = hash([source.seed if source != null else 0, actor.get_path(), "fishing"])
	var nests := FishNest.overlapping(actor)
	if nests.is_empty():
		if is_instance_valid(actor) and actor.has_method("show_message"):
			actor.call("show_message", tr("I don't see any fish nearby."), &"failure")
		return
	nests[rng.randi_range(0, nests.size() - 1)].fish(actor, item, rng)
