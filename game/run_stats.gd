class_name RunStats
extends Node

signal changed

const INITIAL_KARMA := -11
const MIN_KARMA := -111
const MAX_KARMA := 89
const COUNTERS := ["zeds_killed", "zeds_killed_fist", "bandits_killed", "bandits_killed_magnum",
	"armed_bandits_killed", "tasks_completed", "bleeding_stopped", "food_eaten", "water_drunk"]
const ZOMBIE_KILL_TARGETS := ["zed_normal", "zed_fast", "zed_army", "zed_buried", "zed_shooter",
	"zed_shooter_puncher", "zed_tank"]
const SHOTGUN_KILL_TARGETS := ["zed_normal", "zed_fast", "zed_army", "zed_buried", "zed_shooter", "zed_shooter_puncher"]
const PROJECT_SHOTGUNS := {172: "IZH-43", 180: "Remington 870", 199: "Sawed IZH-43", 183: "Saiga-12"}

var _data := initial_record()
var _world: GameWorld
var _player: Player
var _bindings := SignalBindings.new()
var _player_bindings := SignalBindings.new()
var _notifying := false

var days: int:
	get: return TimeSystem.day_count
var time_lived: float:
	get: return TimeSystem.survival_seconds

func _ready() -> void:
	if get_parent() == get_tree().root and name == &"Stats":
		SaveSystem.world_changed.connect(bind_world)
		TimeSystem.advanced.connect(_on_time_advanced)
		bind_world(SaveSystem._world)

static func initial_record() -> Dictionary:
	var data := {"karma": INITIAL_KARMA, "karma_path": 0, "kills_by_target": {},
		"kills_by_weapon": {}, "kills_by_weapon_target": {}, "consumptions_by_item": {}, "vehicles_by_level": {}}
	for key in COUNTERS:
		data[key] = 0
	return data

func reset() -> void:
	if _notifying:
		return
	_data = initial_record()
	_notify()

func count(key: String) -> int:
	return int(_data.get(key, 0)) if key in COUNTERS else 0

static func shotgun_zombie_kills(data: Dictionary) -> int:
	if not valid_record(data):
		return 0
	var total := 0
	for project_item_id in PROJECT_SHOTGUNS:
		var targets: Dictionary = data.kills_by_weapon_target.get(str(project_item_id), {})
		total = mini(total + _target_kills(targets, SHOTGUN_KILL_TARGETS), SaveRecord.MAX_SAFE_JSON_INTEGER)
	return total

static func _target_kills(counts: Dictionary, targets: Array) -> int:
	var total := 0
	for target in targets:
		total = mini(total + int(counts.get(target, 0)), SaveRecord.MAX_SAFE_JSON_INTEGER)
	return total

func to_dict() -> Dictionary:
	return _data.duplicate(true)

func from_dict(data: Dictionary) -> bool:
	if _notifying or not valid_record(data):
		return false
	_data = data.duplicate(true)
	for key in COUNTERS + ["karma", "karma_path"]:
		_data[key] = int(_data[key])
	for key in ["kills_by_target", "kills_by_weapon", "consumptions_by_item"]:
		for id in _data[key]:
			_data[key][id] = int(_data[key][id])
	for weapon in _data.kills_by_weapon_target:
		for target in _data.kills_by_weapon_target[weapon]:
			_data.kills_by_weapon_target[weapon][target] = int(_data.kills_by_weapon_target[weapon][target])
	# Older records omitted tanks from the total; target details can repair it without guessing fist attribution.
	_data.zeds_killed = maxi(int(_data.zeds_killed), _target_kills(_data.kills_by_target, ZOMBIE_KILL_TARGETS))
	for level in _data.vehicles_by_level:
		_data.vehicles_by_level[level].sort()
	_notify()
	return true

static func valid_record(data: Dictionary) -> bool:
	if not SaveRecord.json_value(data) or data.size() != initial_record().size():
		return false
	for key in COUNTERS:
		if not SaveRecord.integer(data.get(key)):
			return false
	if not SaveRecord.integer(data.get("karma"), MIN_KARMA, MAX_KARMA) \
			or not SaveRecord.integer(data.get("karma_path"), 0, 2) \
			or data.zeds_killed_fist > data.zeds_killed \
			or data.bandits_killed_magnum > data.bandits_killed or data.armed_bandits_killed > data.bandits_killed:
		return false
	for key in ["kills_by_target", "kills_by_weapon", "kills_by_weapon_target", "consumptions_by_item", "vehicles_by_level"]:
		if not data.get(key) is Dictionary:
			return false
	if not _valid_counts(data.kills_by_target, false) or not _valid_counts(data.kills_by_weapon, true) \
			or not _valid_counts(data.consumptions_by_item, true, false):
		return false
	for weapon_id in data.kills_by_weapon_target:
		if not _valid_item_key(weapon_id, true) or not data.kills_by_weapon_target[weapon_id] is Dictionary \
				or not _valid_counts(data.kills_by_weapon_target[weapon_id], false):
			return false
	for level in data.vehicles_by_level:
		if not SaveRecord.integer_text(level) or not SaveRecord.integer(level.to_int(), 0, 3) \
				or not data.vehicles_by_level[level] is Array:
			return false
		var seen := {}
		for type in data.vehicles_by_level[level]:
			if not type is String or type not in ["uaz", "volga"] or seen.has(type):
				return false
			seen[type] = true
	return true

static func _valid_counts(data: Dictionary, item_keys: bool, allow_unarmed := true) -> bool:
	for key in data:
		if not key is String or key.is_empty() or not SaveRecord.integer(data[key], 1):
			return false
		if item_keys and not _valid_item_key(key, allow_unarmed):
			return false
	return true

static func _valid_item_key(key: Variant, allow_unarmed: bool) -> bool:
	if not SaveRecord.integer_text(key):
		return false
	var id: int = key.to_int()
	return (allow_unarmed and id == DamageInfo.NO_WEAPON_ID) or (id >= 0 and ItemCreator.get_resource(id) != null)

func add_karma(delta: int) -> void:
	if _notifying:
		return
	# Clamp the increment first so extreme external rewards cannot overflow the integer sum.
	_data.karma = clampi(int(_data.karma) + clampi(delta, MIN_KARMA - MAX_KARMA, MAX_KARMA - MIN_KARMA), MIN_KARMA, MAX_KARMA)
	if not GameConfig.is_seed_run():
		if _data.karma == MIN_KARMA and _data.karma_path == 0:
			_data.karma_path = 1
		elif _data.karma == MAX_KARMA and _data.karma_path == 1:
			_data.karma_path = 2
	_notify()

func bind_world(world: GameWorld) -> void:
	if _notifying:
		return
	_bindings.clear()
	_player_bindings.clear()
	_world = world if WorldActionContext.is_live(world) else null
	_player = null
	if _world != null:
		_bindings.bind(_world.player_bound, _bind_player)
		_bindings.bind(_world.tree_exiting, bind_world.bind(null))
		_bindings.bind(_world.creature_killed, _on_creature_killed)
		if WorldActionContext.is_live(_world.vehicle_spawner):
			_bindings.bind(_world.vehicle_spawner.driven, _on_driven)
		_bind_player(_world.player)
	else:
		_notify()

func _bind_player(player: Player) -> void:
	_player_bindings.clear()
	_player = player if WorldActionContext.is_live(player) else null
	if _player != null:
		_player_bindings.bind(_player.status.consumption_finished, _on_consumption)
		_player_bindings.bind(_player.status.bandage_finished, _on_bandage)
		_player_bindings.bind(_player.inventory.equipment_changed, _on_equipment)
		_player_bindings.bind(_player.inventory.data_replaced, _on_inventory_replaced)
		_player_bindings.bind(_player.tree_exiting, _bind_player.bind(null))
	_notify()

func equipment_ids() -> Dictionary:
	var ids := {}
	if _active():
		for slot in range(PlayerInventory.EquipmentType.CLOTHES, _player.inventory.equipment_slots.size()):
			var item: Item = _player.inventory.equipment_slots[slot]
			if Item.is_live(item):
				ids[int(slot)] = item.get_item_id()
	return ids

func unlock_context() -> Dictionary:
	if not _active() or not is_instance_valid(_world.ground) or _player.status.health <= 0.0:
		return {}
	return {"stats": to_dict(), "equipment": equipment_ids(), "days": days, "minute_of_day": TimeSystem.total_minutes,
		"difficulty": GameConfig.difficulty, "game_mode": GameConfig.game_mode, "level": _world.ground.level}

func _active() -> bool:
	return WorldActionContext.is_live(_world) and _world.is_world_ready \
		and WorldActionContext.is_live(_player) and _world.player == _player \
		and _world.is_ancestor_of(_player)

func _on_creature_killed(creature: CreatureBody, killer: Node) -> void:
	if _notifying or not _active() or killer != _player or _player.status.health <= 0.0 \
			or not is_instance_valid(creature) or creature.resource == null \
			or not _world.is_ancestor_of(creature):
		return
	var hit := creature.lethal_hit
	var weapon_id := hit.weapon_id if hit != null else DamageInfo.NO_WEAPON_ID
	var target := String(creature.resource.id)
	if target.is_empty() or not _valid_item_key(str(weapon_id), true):
		return
	_increment_map(_data.kills_by_target, target)
	_increment_map(_data.kills_by_weapon, str(weapon_id))
	if not _data.kills_by_weapon_target.has(str(weapon_id)):
		_data.kills_by_weapon_target[str(weapon_id)] = {}
	_increment_map(_data.kills_by_weapon_target[str(weapon_id)], target)
	if target in ZOMBIE_KILL_TARGETS:
		_increment("zeds_killed")
		if hit != null and hit.source == DamageInfo.Source.MELEE and hit.weapon_id == DamageInfo.NO_WEAPON_ID:
			_increment("zeds_killed_fist")
	_notify()

func _on_consumption(project_item_id: int, result: ItemUseResult) -> void:
	if _notifying or not _active() or _player.status.health <= 0.0 or result == null or result.action != &"consume":
		return
	var type := ItemCreator.get_resource(project_item_id) as NumberItemResource
	if type == null or type.consumable == null:
		return
	_increment_map(_data.consumptions_by_item, str(project_item_id))
	if type.consumable.hunger > 0.0:
		_increment("food_eaten")
	elif type.consumable.drink > 0.0 or type.consumable.fills_thirst:
		_increment("water_drunk")
	_notify()

func _on_bandage(project_item_id: int, _stopped_bleeding: bool) -> void:
	if _notifying or not _active() or _player.status.health <= 0.0:
		return
	var type := ItemCreator.get_resource(project_item_id) as NumberItemResource
	if type == null or type.bandage_seconds <= 0.0:
		return
	_increment("bleeding_stopped")
	_increment_map(_data.consumptions_by_item, str(project_item_id))
	_notify()

func _on_driven(type: VehicleResource) -> void:
	if _notifying or not _active() or _player.status.health <= 0.0 or type == null \
			or type.key not in [&"uaz", &"volga"] or _player.vehicle == null \
			or _player.vehicle.resource != type or _player.vehicle.driver != _player:
		return
	var level := str(_world.ground.level)
	if not _data.vehicles_by_level.has(level):
		_data.vehicles_by_level[level] = []
	var key := String(type.key)
	if key not in _data.vehicles_by_level[level]:
		_data.vehicles_by_level[level].append(key)
		_data.vehicles_by_level[level].sort()
		_notify()

func _on_time_advanced(_seconds: float) -> void:
	if not _notifying and _active() and _player.status.health > 0.0:
		_notify()

func _on_equipment(_slot: PlayerInventory.EquipmentType, _item: Item) -> void:
	if not _notifying and _active():
		_notify()

func _on_inventory_replaced(_inventory: InventoryData) -> void:
	if not _notifying and _active():
		_notify()

func _increment(key: String) -> void:
	_data[key] = mini(int(_data[key]) + 1, SaveRecord.MAX_SAFE_JSON_INTEGER)

func _increment_map(data: Dictionary, key: String) -> void:
	data[key] = mini(int(data.get(key, 0)) + 1, SaveRecord.MAX_SAFE_JSON_INTEGER)

func _notify() -> void:
	_notifying = true
	changed.emit()
	_notifying = false
