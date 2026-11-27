class_name IslandBoat
extends Node2D

signal discovered_changed

const WOOD_PILES_PROJECT_ITEM_ID := 15
const DUCT_TAPE_PROJECT_ITEM_ID := 30
const GASOLINE_PROJECT_ITEM_ID := 31
const PROVISIONS := [
	{"item": WOOD_PILES_PROJECT_ITEM_ID, "name": "Wood Piles", "action": "Repair",
		"missing": "Bring %s to repair the boat.", "payment": "Use one %s to repair the boat?",
		"before": Rect2(144, 1, 82, 39), "after": Rect2(73, 53, 69, 27)},
	{"item": DUCT_TAPE_PROJECT_ITEM_ID, "name": "Duct Tape", "action": "Repair",
		"missing": "Bring %s to repair the boat.", "payment": "Use one %s to repair the boat?",
		"before": Rect2(144, 42, 70, 28), "after": Rect2(1, 53, 70, 28)},
	{"item": GASOLINE_PROJECT_ITEM_ID, "name": "Gasoline", "action": "Refuel",
		"missing": "Bring %s to refuel the boat.", "payment": "Use one %s to refuel the boat?",
		"before": Rect2(1, 1, 141, 50), "after": Rect2(1, 1, 141, 50)},
]
const BOAT_RECORD_FIELD_COUNT := 2
const COAST_END_MARGIN := 900.0
const LAND_CONTACT_OFFSET := Vector2(-40.0, 0.0)
const MOTORBOAT_OFFSET := Vector2(53.5, -3.0)

@onready var sprite: Sprite2D = $Sprite
@onready var contact: Area2D = $Contact

var world: GameWorld
var level := 0
var repaired := false
var discovered := false

func setup(value: GameWorld, island_level: int, random: RandomNumberGenerator) -> bool:
	world = value
	level = island_level
	var map_extent := WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX
	var random_y := random.randf_range(COAST_END_MARGIN, map_extent - COAST_END_MARGIN)
	var shore_position := _coastal_position(random_y, map_extent)
	if not shore_position.is_finite():
		return false
	global_position = shore_position
	_refresh_sprite()
	return true

func _coastal_position(random_y: float, map_extent: float) -> Vector2:
	var sand_layer := world.ground.sand_layer
	var water_layer := world.ground.water_layer
	var best_position := Vector2(INF, INF)
	var best_distance := INF
	for cell in sand_layer.get_used_cells():
		var candidate := sand_layer.to_global(sand_layer.map_to_local(cell))
		var local := world.ground.to_local(candidate)
		if local.x < map_extent * 0.5 or local.y < COAST_END_MARGIN or local.y > map_extent - COAST_END_MARGIN:
			continue
		if water_layer.get_cell_source_id(water_layer.local_to_map(water_layer.to_local(candidate))) >= 0:
			continue
		var approach := candidate + LAND_CONTACT_OFFSET
		var retreat := candidate + LevelChangeController.REPAIR_PUSH_WEST
		if world.ground.planting_surface_reason(approach) != &"" or not world.is_spawn_position_valid(approach) \
				or world.ground.planting_surface_reason(retreat) != &"" or not world.is_spawn_position_valid(retreat):
			continue
		var distance := absf(local.y - random_y)
		if distance < best_distance or (is_equal_approx(distance, best_distance) and candidate.y < best_position.y):
			best_position = candidate
			best_distance = distance
	return best_position

func mark_discovered() -> void:
	if not discovered:
		discovered = true
		discovered_changed.emit()

func restore_state(value: Dictionary) -> bool:
	if not valid_record(value):
		return false
	var changed := discovered != bool(value.discovered)
	repaired = value.repaired
	discovered = value.discovered
	_refresh_sprite()
	if changed:
		discovered_changed.emit()
	return true

func to_dict() -> Dictionary:
	return {"repaired": repaired, "discovered": discovered}

static func valid_record(value: Dictionary) -> bool:
	return SaveRecord.json_value(value) and value.size() == BOAT_RECORD_FIELD_COUNT \
		and value.get("repaired") is bool and value.get("discovered") is bool \
		and (not value.repaired or value.discovered)

func required_project_item_id() -> int:
	return PROVISIONS[level].item

func required_project_item_name() -> String:
	return PROVISIONS[level].name

func repair_action() -> String:
	return PROVISIONS[level].action

func repair_message(has_item: bool) -> String:
	var provision: Dictionary = PROVISIONS[level]
	return tr(provision.payment if has_item else provision.missing) % tr(provision.name)

func complete_repair() -> void:
	repaired = true
	_refresh_sprite()
	mark_discovered()

func _ready() -> void:
	contact.area_entered.connect(_on_contact)

func _on_contact(area: Area2D) -> void:
	if area is HeatProbe and WorldActionContext.is_live(world):
		world.level_change_controller.request.call_deferred(self, area.get_parent() as Player)

func _refresh_sprite() -> void:
	var provision: Dictionary = PROVISIONS[level]
	sprite.region_rect = provision.after if repaired else provision.before
	sprite.offset = MOTORBOAT_OFFSET if provision.item == GASOLINE_PROJECT_ITEM_ID else Vector2.ZERO
