class_name ItemActions
extends RefCounted

signal split_requested(item: NumberItem)
signal craft_finished(recipe: Recipe, succeeded: bool)

class Choice extends RefCounted:
	var name: StringName
	var arguments: Array

	func _init(title: StringName, values: Array = []) -> void:
		name = title
		arguments = values.duplicate()

class ActionProvider extends RefCounted:
	var id: StringName
	var order: int

	func handles_consumption(_item: Item) -> bool:
		return false

	func collect(_item: Item, _context: Object) -> Array[Choice]:
		return []

	func can_execute(_item: Item, _context: Object, _arguments: Array) -> bool:
		return false

	func execute(_item: Item, _context: Object, _arguments: Array) -> void:
		pass

	func collect_pair(_first: Item, _second: Item, _context: Object) -> Array[Choice]:
		return []

	func can_execute_pair(_first: Item, _second: Item, _context: Object, _arguments: Array) -> bool:
		return false

	func execute_pair(_first: Item, _second: Item, _context: Object, _arguments: Array) -> void:
		pass

class BuiltinProvider extends ActionProvider:
	enum Kind { SPLIT, RELOAD, CONSUME, BANDAGE, EJECT }
	var kind: Kind

	func _init(value: Kind) -> void:
		kind = value
		id = [&"split", &"reload", &"consume", &"bandage", &"eject"][kind]
		order = kind

	func collect(item: Item, context: Object) -> Array[Choice]:
		var choices: Array[Choice] = []
		if kind == Kind.RELOAD:
			var inventory: PlayerInventory = context.inventory
			for type in [PlayerInventory.EquipmentType.MAIN_WEAPON, PlayerInventory.EquipmentType.PISTOL]:
				var weapon := inventory.equipment_slots[type]
				if can_execute(item, context, [weapon]):
					var title := &"Load into main" if type == PlayerInventory.EquipmentType.MAIN_WEAPON else &"Load into sidearm"
					choices.append(Choice.new(title, [weapon]))
		elif can_execute(item, context, []):
			var title: StringName = [&"Split", &"", &"Consume", &"Bandage", &"Eject"][kind]
			choices.append(Choice.new(title))
		return choices

	func can_execute(item: Item, context: Object, arguments: Array) -> bool:
		if not context.can_query_item(item):
			return false
		var status: PlayerStatus = context.status
		match kind:
			Kind.SPLIT:
				return item is NumberItem and item.resource.stackable and item.number > 1
			Kind.RELOAD:
				return item is NumberItem and item.resource.ammo != null and arguments.size() == 1 \
					and context.can_query_item(arguments[0]) and arguments[0] is RangedWeapon \
					and arguments[0].accepts(item)
			Kind.CONSUME:
				return item is NumberItem and status.can_consume_item(item.resource) \
					and not context.service.has_custom_consumption(item) \
					and (not item.is_water_container() or item.water_remaining > 0.0) \
					and (not item.is_portioned_food() or item.food_remaining > 0.0)
			Kind.BANDAGE:
				return item is NumberItem and item.resource.bandage_seconds > 0.0 and status.is_bleeding
			Kind.EJECT:
				return item is RangedWeapon and item.get_round_count() > 0
		return false

	func execute(item: Item, context: Object, arguments: Array) -> void:
		var service: RefCounted = context.service
		match kind:
			Kind.SPLIT: context.split_requested.emit(item)
			Kind.RELOAD: service._reload(arguments[0], item)
			Kind.CONSUME: service._consume(item)
			Kind.BANDAGE: service._bandage(item)
			Kind.EJECT: service._eject(item)

class Context extends RefCounted:
	signal split_requested(item: NumberItem)
	# A base type avoids the nested script retaining its enclosing script at shutdown.
	var service: RefCounted
	var view: Node
	var _active := true
	var inventory: PlayerInventory:
		get: return service.inventory
	var status: PlayerStatus:
		get: return service.status

	func _init(value: RefCounted, source: Node) -> void:
		service = value
		view = source

	func release() -> void:
		_active = false

	func can_act() -> bool:
		return _active and is_instance_valid(view) and not view.is_queued_for_deletion() \
			and view.is_inside_tree() and service.can_act()

	func can_access_item(item: Variant) -> bool:
		return can_act() and service.can_access_item(item)

	func can_query_item(item: Variant) -> bool:
		return can_act() and service.can_query_item(item)

	func create_options(item: Variant) -> Array[ItemAction]:
		return service._collect_options(self, item)

	func create_reload_options(item: Variant) -> Array[ItemAction]:
		return service._collect_options(self, item, &"reload")

	func get_recipes(first: Variant, second: Variant) -> Array[Recipe]:
		return service._get_recipes(self, first, second)

	func create_crafting_options(first: Variant, second: Variant) -> Array[ItemAction]:
		return service._create_crafting_options(self, first, second)

class ItemAction extends RefCounted:
	var name: StringName
	var action: Callable
	var result_name: StringName

	func _init(action_name: StringName, callback: Callable, crafted_item_name: StringName = &"") -> void:
		name = action_name
		result_name = crafted_item_name
		action = func() -> void:
			if callback.is_valid():
				callback.call()

	func translated_name() -> String:
		if name == &"Bandage":
			return tr("Bandage", "item_action")
		return tr("Craft %s") % tr(result_name) if result_name != &"" else tr(name)

const RECIPES: RecipeBook = preload("res://item/res/recipes.tres")
var crafting_recipes: Array[Recipe]:
	get: return RECIPES.recipes
var inventory: PlayerInventory
var status: PlayerStatus
var service: RefCounted:
	get: return self
var providers: Array[ActionProvider]:
	get: return _providers.duplicate()
var _providers: Array[ActionProvider] = []
var _pending_items: Dictionary = {}
var _pending_item_states: Dictionary = {}
var _pending_refresh_states := false

func _init(inventory: PlayerInventory, status: PlayerStatus) -> void:
	self.inventory = inventory
	self.status = status
	status.item_use_state_changed.connect(_on_action_state_changed)
	for kind in BuiltinProvider.Kind.values():
		register_provider(BuiltinProvider.new(kind))

func create_context(view: Node) -> Context:
	return Context.new(self, view)

func register_provider(provider: ActionProvider) -> bool:
	if provider == null or provider.id == &"" or _find_provider(provider.id) != null:
		return false
	var index := 0
	while index < _providers.size() and _providers[index].order <= provider.order:
		index += 1
	_providers.insert(index, provider)
	return true

func unregister_provider(id: StringName) -> bool:
	var provider := _find_provider(id)
	if provider == null:
		return false
	_providers.erase(provider)
	return true

func _find_provider(id: StringName) -> ActionProvider:
	for provider in _providers:
		if provider.id == id:
			return provider
	return null

func create_options(item: Variant) -> Array[ItemAction]:
	return _collect_options(self, item)

func _collect_options(context: Object, item: Variant, only: StringName = &"") -> Array[ItemAction]:
	var options: Array[ItemAction] = []
	if not context.can_query_item(item):
		return options
	for provider in _providers:
		if only != &"" and provider.id != only:
			continue
		for choice in provider.collect(item, context):
			if choice != null and provider.can_execute(item, context, choice.arguments):
				options.append(ItemAction.new(choice.name,
					_execute_provider.bind(provider, context, item, choice.arguments.duplicate(), inventory.data_generation)))
	return options

func create_reload_options(value: Variant) -> Array[ItemAction]:
	return _collect_options(self, value, &"reload")

func _execute_provider(provider: ActionProvider, context: Object, item: Item, arguments: Array, generation: int) -> void:
	if is_instance_valid(inventory) and inventory.data_generation == generation \
			and _find_provider(provider.id) == provider and context.can_access_item(item) \
			and provider.can_execute(item, context, arguments):
		provider.execute(item, context, arguments)

func get_recipes(item1: Variant, item2: Variant) -> Array[Recipe]:
	return _get_recipes(self, item1, item2)

func _get_recipes(context: Object, item1: Variant, item2: Variant) -> Array[Recipe]:
	var recipes: Array[Recipe] = []
	if not context.can_query_item(item1) or not context.can_query_item(item2):
		return recipes
	for recipe in crafting_recipes:
		if _can_query_recipe(recipe, item1, item2):
			recipes.append(recipe)
	return recipes

func _can_query_recipe(recipe: Recipe, first: Item, second: Item) -> bool:
	if first == second or recipe.components.size() != 2 or recipe.result == null \
			or not is_finite(recipe.craft_seconds) or recipe.craft_seconds < 0.0:
		return false
	var first_component := recipe.get_component(first.resource)
	var second_component := recipe.get_component(second.resource)
	if first_component == null or second_component == null or first_component == second_component:
		return false
	for item in [first, second]:
		var component := recipe.get_component(item.resource)
		var available: int = item.number if item is NumberItem else 1
		if component.quantity <= 0 or available < component.quantity:
			return false
		var equipped := inventory.equipment_slots.has(item)
		if component.requires_equipped and not equipped:
			return false
		if component.requires_usable_tool_when_equipped and (not item is DurabilityItem or (equipped and item.durability <= 0.0)):
			return false
	return true

func create_crafting_options(item1: Variant, item2: Variant) -> Array[ItemAction]:
	return _create_crafting_options(self, item1, item2)

func _create_crafting_options(context: Object, item1: Variant, item2: Variant) -> Array[ItemAction]:
	var options: Array[ItemAction] = []
	for recipe in _get_recipes(context, item1, item2):
		options.append(ItemAction.new("Craft %s" % recipe.result.item_name,
			_execute_craft.bind(context, recipe, item1, item2, inventory.data_generation), recipe.result.item_name))
	if context.can_query_item(item1) and context.can_query_item(item2) and item1 != item2:
		for provider in _providers:
			for choice in provider.collect_pair(item1, item2, context):
				if choice != null and provider.can_execute_pair(item1, item2, context, choice.arguments):
					options.append(ItemAction.new(choice.name, _execute_pair_provider.bind(provider, context,
						item1, item2, choice.arguments.duplicate(), inventory.data_generation)))
	return options

func _execute_pair_provider(provider: ActionProvider, context: Object, first: Item, second: Item,
		arguments: Array, generation: int) -> void:
	if is_instance_valid(inventory) and inventory.data_generation == generation \
			and _find_provider(provider.id) == provider and first != second \
			and context.can_access_item(first) and context.can_access_item(second) \
			and provider.can_execute_pair(first, second, context, arguments):
		provider.execute_pair(first, second, context, arguments)

func _execute_craft(context: Object, recipe: Recipe, item1: Item, item2: Item, generation: int) -> void:
	if is_instance_valid(inventory) and inventory.data_generation == generation \
			and context.can_access_item(item1) and context.can_access_item(item2):
		_craft(recipe, item1, item2)

func _consume(value: Variant) -> void:
	if not can_access_item(value) or not value is NumberItem or not status.can_consume_item(value.resource) \
			or not status.can_use_item() or has_custom_consumption(value):
		return
	var item := value as NumberItem
	var resource := item.resource as NumberItemResource
	var portion := 1.0
	if item.is_water_container():
		portion = item.drink_water()
	elif item.is_portioned_food():
		portion = item.eat_portion()
	if portion <= 0.0:
		return
	var consume_whole := not item.is_water_container() and (not item.is_portioned_food() or item.food_remaining == 0.0)
	if consume_whole and not inventory.consume_item(item):
		return
	if consume_whole and item.is_portioned_food() and item.number > 0:
		item.food_remaining = 100.0
	status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME, portion)

func _bandage(value: Variant) -> void:
	if not can_access_item(value) or not value is NumberItem or value.resource.bandage_seconds <= 0.0 \
			or not status.is_bleeding or not status.can_use_item():
		return
	var resource := value.resource as NumberItemResource
	if inventory.consume_item(value):
		status.begin_item_use(resource, PlayerStatus.ItemUseKind.BANDAGE)

func _reload(weapon: Variant, ammo: Variant) -> void:
	if can_access_item(weapon) and can_access_item(ammo) and weapon is RangedWeapon and ammo is NumberItem:
		var player := inventory.owner as Player
		if player != null and is_instance_valid(player.ranged_firer):
			player.ranged_firer.reload_with(weapon, ammo)
		else:
			weapon.reload(ammo)

func _eject(value: Variant) -> void:
	if not can_access_item(value) or not value is RangedWeapon:
		return
	var ammo: NumberItem = value.eject()
	if ammo != null and not inventory.store_item(ammo):
		inventory.drop_to_world(ammo)

func _craft(recipe: Recipe, item1: Variant, item2: Variant) -> void:
	if not can_access_item(item1) or not can_access_item(item2) or not recipe.can_craft(item1, item2, inventory):
		return
	var quantity := recipe.output_quantity(item1, item2)
	if quantity <= 0:
		return
	var first_source := capture_item_source(item1)
	var second_source := capture_item_source(item2)
	var save := {"kind": "craft", "duration": recipe.craft_seconds, "cancellable": true,
		"recipe_index": crafting_recipes.find(recipe), "first_id": item1.get_item_id(),
		"second_id": item2.get_item_id(), "quantity": quantity,
		"sources": {"first": describe_item_source(item1), "second": describe_item_source(item2)}}
	var complete := _finish_craft.bind(recipe, item1, item2, inventory.data_generation, quantity, first_source, second_source)
	if recipe.craft_seconds == 0.0:
		complete.call()
	else:
		_track_action_sources({"first": item1, "second": item2})
		if not status.begin_action(recipe.craft_seconds, complete, Callable(), false, save):
			_on_action_state_changed(false)

func _track_action_sources(items: Dictionary, refresh_states := false) -> void:
	_pending_items = items.duplicate()
	_pending_refresh_states = refresh_states
	_pending_item_states = {}
	for role in items:
		_pending_item_states[role] = items[role].to_dict()

func _on_action_state_changed(active: bool) -> void:
	if not active:
		_pending_items.clear()
		_pending_item_states.clear()
		_pending_refresh_states = false

func pending_action_sources() -> Dictionary:
	var result := {}
	if not is_instance_valid(status) or not status.action_runner.active:
		return result
	for role in _pending_items:
		var source := describe_item_source(_pending_items[role])
		if source.is_empty():
			return {}
		if not _pending_refresh_states:
			source.item_state = _pending_item_states[role].duplicate(true)
		result[role] = source
	return result

func capture_item_source(item: Item) -> Dictionary:
	if not is_instance_valid(inventory) or not inventory.can_accept_item(item):
		return {}
	var source := {"owner": PlayerInventory.get_inventory_owner(item), "ground": false, "world_item": null, "parent": null}
	if source.owner == null:
		for node in _ground_sources():
			if node.instance == item:
				source.world_item = node
				source.ground = true
				source.parent = node.get_parent()
				source.world_root = _source_world_root()
				return source
		return {}
	return source

func _source_world_root() -> Node:
	if not is_instance_valid(inventory) or not inventory.is_inside_tree():
		return null
	return WorldActionContext.world_owner(inventory.owner)

func _ground_source_live(node: WorldItem) -> bool:
	return is_instance_valid(inventory) and WorldActionContext.belongs_to(node, inventory.owner)

func _ground_sources() -> Array[WorldItem]:
	var result: Array[WorldItem] = []
	var root := _source_world_root()
	if not is_instance_valid(root) or not root.is_inside_tree():
		return result
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node := pending.pop_back() as Node
		if node.is_queued_for_deletion():
			continue
		if node is WorldItem and _ground_source_live(node):
			result.append(node)
		pending.append_array(node.get_children(true))
	return result

func describe_item_source(item: Item) -> Dictionary:
	if not is_instance_valid(inventory) or not inventory.can_accept_item(item):
		return {}
	var pending: Array[Array] = []
	for index in range(inventory.equipment_slots.size()):
		pending.append([inventory.equipment_slots[index], index, []])
	while not pending.is_empty():
		var entry: Array = pending.pop_back()
		if entry[0] == item:
			return {"kind": "inventory", "equipment_slot": entry[1], "slots": entry[2], "item_state": item.to_dict()}
		if entry[0] is Gear:
			for index in range(entry[0].slots.size()):
				var path: Array = entry[2].duplicate()
				path.append(index)
				pending.append([entry[0].slots[index], entry[1], path])
	var source := capture_item_source(item)
	if source.get("ground", false):
		return {"kind": "ground", "persistent_id": source.world_item.ensure_persistent_id(), "item_state": item.to_dict()}
	return {}

func resolve_item_source(data: Dictionary) -> Item:
	if not is_instance_valid(inventory) or not data.get("item_state") is Dictionary:
		return null
	var item: Item
	match data.get("kind"):
		"inventory":
			if not _valid_index(data.get("equipment_slot"), inventory.equipment_slots.size()) or not data.get("slots") is Array:
				return null
			item = inventory.equipment_slots[int(data.equipment_slot)]
			for index in data.slots:
				if not item is Gear or not _valid_index(index, item.slots.size()):
					return null
				item = item.slots[int(index)]
		"ground":
			if not data.get("persistent_id") is String or data.persistent_id.is_empty() or not inventory.is_inside_tree():
				return null
			for node in _ground_sources():
				if node.persistent_id == data.persistent_id:
					if item != null:
						return null
					item = node.instance
		_:
			return null
	if not inventory.can_accept_item(item) or _json_state(item.to_dict()) != _json_state(data.item_state):
		return null
	return item

static func _json_state(data: Dictionary) -> Dictionary:
	# JSON converts integral values to floats, including identifiers and stack sizes.
	return JSON.parse_string(JSON.stringify(data, "", true, true))

static func _valid_index(value: Variant, size: int) -> bool:
	return Item.valid_number(value, 0.0, size - 1) and float(value) == int(value)

func resolve_action(data: Dictionary, resolve_target: Callable = Callable(), restored_thirst: float = NAN) -> Dictionary:
	if not is_instance_valid(inventory) or not is_instance_valid(status) or status.action_runner.active \
			or inventory.item_actions != self or not Item.valid_number(data.get("remaining"), 0.0, 1.0e12) \
			or data.get("interrupt_on_hit") != false or data.get("cancellable") != true:
		return {}
	var sources: Variant = data.get("sources", {})
	if not sources is Dictionary:
		return {}
	if data.get("kind") == "craft":
		if not _valid_index(data.get("recipe_index"), crafting_recipes.size()) \
				or not sources.get("first") is Dictionary or not sources.get("second") is Dictionary:
			return {}
		var first := resolve_item_source(sources.first)
		var second := resolve_item_source(sources.second)
		var recipe := crafting_recipes[int(data.recipe_index)]
		if first == null or second == null or not recipe.can_craft(first, second, inventory) \
				or data.get("duration") != recipe.craft_seconds or data.remaining > recipe.craft_seconds \
				or data.get("first_id") != first.get_item_id() or data.get("second_id") != second.get_item_id() \
				or data.get("quantity") != recipe.output_quantity(first, second):
			return {}
		_track_action_sources({"first": first, "second": second})
		return {"complete": _finish_craft.bind(recipe, first, second, inventory.data_generation, int(data.quantity),
			capture_item_source(first), capture_item_source(second)), "cancel": Callable()}
	var actor := inventory.owner as Node
	if not RawFoodProvider._live(actor) or not data.get("target") is String:
		return {}
	var target: Variant = resolve_target.call(data.target) if resolve_target.is_valid() \
		else (actor.get_node_or_null(NodePath(data.target)) if not data.target.is_empty() else null)
	if not data.target.is_empty() and (not target is Node or not WorldActionContext.belongs_to(target, actor)):
		return {}
	var item: Item
	if data.get("kind") != "pump_drink":
		if not sources.get("item") is Dictionary:
			return {}
		item = resolve_item_source(sources.item)
		if item == null or data.get("project_item_id") != item.get_item_id():
			return {}
	match data.get("kind"):
		"raw_food":
			var provider := _find_provider(&"raw_food") as RawFoodProvider
			if provider != null and item is NumberItem:
				return provider.restore_action(actor, item, data, target)
		"water_fill", "pump_drink":
			if is_instance_valid(target) and target is WaterPump and (item == null or item is NumberItem) \
					and data.get("duration") == WaterPump.USE_SECONDS and data.remaining <= WaterPump.USE_SECONDS:
				return target.restore_action(actor, item, restored_thirst)
		"fishing":
			var provider := _find_provider(&"fishing") as FishingProvider
			if provider != null and is_instance_valid(target) and target is FishNest and item is DurabilityItem \
					and data.get("duration") == FishNest.FISH_SECONDS and data.remaining <= FishNest.FISH_SECONDS:
				return target.restore_action(actor, item, provider.rng)
	return {}

func is_item_source_current(item: Item, source: Dictionary) -> bool:
	if not source.has_all(["owner", "ground", "world_item", "parent"]) or not source.ground is bool \
			or not can_access_item(item) or PlayerInventory.get_inventory_owner(item) != source.owner:
		return false
	var node: Variant = source.world_item
	if not source.ground:
		return true
	if not is_instance_valid(node) or not node is WorldItem or not _ground_source_live(node) or node.instance != item \
			or node.get_parent() != source.parent or source.get("world_root") != _source_world_root():
		return false
	return true

func _finish_craft(recipe: Recipe, item1: Item, item2: Item, generation: int, quantity: int,
		first_source: Dictionary, second_source: Dictionary) -> void:
	if not is_instance_valid(inventory) or inventory.data_generation != generation \
			or not is_item_source_current(item1, first_source) or not is_item_source_current(item2, second_source) \
			or not recipe.can_craft(item1, item2, inventory) or recipe.output_quantity(item1, item2) != quantity:
		craft_finished.emit(recipe, false)
		return
	var result := ItemCreator.create_item_from_id(recipe.result.id)
	if result == null:
		craft_finished.emit(recipe, false)
		return
	if result is NumberItem:
		result.number = quantity
	craft_finished.emit(recipe, inventory.commit_craft(recipe, item1, item2, result, quantity))

func can_act() -> bool:
	return is_instance_valid(inventory) \
		and not inventory.is_queued_for_deletion() and is_instance_valid(status) and not status.is_queued_for_deletion() \
		and status.can_use_item() and inventory.can_manage_items()

func has_custom_consumption(item: Item) -> bool:
	for provider in _providers:
		if provider.handles_consumption(item):
			return true
	return false

func can_access_item(item: Variant) -> bool:
	return can_act() and inventory.can_accept_item(item)

func can_query_item(item: Variant) -> bool:
	return can_act() and inventory.can_query_item(item)
