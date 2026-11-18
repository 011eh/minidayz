class_name BunkerWorld
extends Node2D

const ZED_CHECK_SECONDS := 3.0
const ZED_NEAR_DISTANCE := 800.0
const ZED_FAR_DISTANCE := 1500.0
const ZED_SPREAD := Vector2(200, 100)
const ZED_PLACEMENT_ATTEMPTS := 32
const FAST_ZED := preload("res://creature/resources/zed_fast.tres")
const MILITARY_ZED := preload("res://creature/resources/zed_army.tres")
const SHOOTER_ZED := preload("res://creature/resources/zed_shooter.tres")
const TANK_ZED := preload("res://creature/resources/zed_tank.tres")
const ZED_GROUPS := [
	[FAST_ZED, FAST_ZED, FAST_ZED, FAST_ZED, FAST_ZED],
	[MILITARY_ZED, MILITARY_ZED, MILITARY_ZED, MILITARY_ZED, MILITARY_ZED, MILITARY_ZED, MILITARY_ZED],
	[SHOOTER_ZED, SHOOTER_ZED, SHOOTER_ZED],
	[SHOOTER_ZED, MILITARY_ZED, MILITARY_ZED, MILITARY_ZED, MILITARY_ZED],
	[TANK_ZED],
]
const ZED_GROUP_WEIGHTS := [0, 1, 2, 3, 0, 1, 2, 3, 4]

@export_range(1, 3) var depth := 1
@onready var entities: Node2D = $Entities
@onready var loot_service: LootService = $LootSystem
@onready var creature_spawner: CreatureSpawner = $CreatureSpawner
var player: Player
var visit_seed := 0
var spent_points: Array[int] = []
var _check_elapsed := 0.0
var _check_error := 0.0

func _enter_tree() -> void:
	$LootSystem.world_root = self
	$LootSystem.entities_root = $Entities

func initialize(seed_value: int, noise_bus: NoiseBus = null) -> void:
	visit_seed = seed_value
	loot_service.bind_world(self, entities, [], hash([seed_value, "bunker_loot"]))
	creature_spawner.noise_bus = noise_bus
	creature_spawner.set_physics_process(false)
	creature_spawner.bind(entities, null, pixel_bounds(), hash([seed_value, "bunker_creatures"]))
	var random := RandomNumberGenerator.new()
	random.seed = hash([seed_value, "bunker_decorations"])
	for crate in $Crates.get_children():
		var sprite := crate.get_node("Sprite") as Sprite2D
		var frames: Array = crate.get_meta(&"frames")
		var index := random.randi_range(0, frames.size() - 1)
		sprite.texture = frames[index]
		sprite.position = crate.get_meta(&"offsets")[index]
		(crate.get_node("Shape") as CollisionPolygon2D).polygon = crate.get_meta(&"polygons")[index]

func bind_player(actor: Player) -> void:
	player = actor if WorldActionContext.is_live(actor) and is_ancestor_of(actor) else null
	var players: Array[Node2D] = []
	if player != null:
		players.append(player)
	loot_service.set_players(players)
	creature_spawner.set_player(player)

func spawn_position() -> Vector2:
	return $PlayerSpawn.global_position

func pixel_bounds() -> Rect2:
	var floor_layer := $Shell/Floor as TileMapLayer
	var used := floor_layer.get_used_rect()
	var tile_size := Vector2(floor_layer.tile_set.tile_size)
	return Rect2(to_global(Vector2(used.position) * tile_size), Vector2(used.size) * tile_size)

func _physics_process(seconds: float) -> void:
	advance(seconds)

func advance(seconds: float) -> void:
	if not WorldActionContext.is_live(self) or not can_process() or not is_instance_valid(player) or not WorldActionContext.is_live(player) \
			or not player.can_process() or player.status.health <= 0.0 or seconds <= 0.0 or not is_finite(seconds):
		return
	var adjusted := seconds - _check_error
	var end := _check_elapsed + adjusted
	_check_error = (end - _check_elapsed) - adjusted
	_check_elapsed = end
	while _check_elapsed >= ZED_CHECK_SECONDS:
		_check_elapsed -= ZED_CHECK_SECONDS
		check_zed_points()

func check_zed_points() -> void:
	if not is_instance_valid(player) or not WorldActionContext.is_live(player) or not can_process() or not player.can_process() or player.status.health <= 0.0:
		return
	for point in $ZedPoints.get_children():
		var index := point.get_index()
		var distance: float = point.global_position.distance_to(player.global_position)
		if spent_points.has(index) or distance <= ZED_NEAR_DISTANCE or distance > ZED_FAR_DISTANCE:
			continue
		var rng := creature_spawner.rng
		var saved_rng := rng.state
		var selected: int = ZED_GROUP_WEIGHTS[rng.randi_range(0, ZED_GROUP_WEIGHTS.size() - 1)]
		var members: Array[CreatureBody] = []
		for resource: CreatureResource in ZED_GROUPS[selected]:
			var creature := _spawn_member(resource, point.global_position)
			if creature == null:
				break
			members.append(creature)
		if members.size() == ZED_GROUPS[selected].size():
			spent_points.append(index)
		else:
			for creature in members:
				creature.remove_quietly()
			rng.state = saved_rng

func _spawn_member(resource: CreatureResource, origin: Vector2) -> CreatureBody:
	var rng := creature_spawner.rng
	for attempt in ZED_PLACEMENT_ATTEMPTS:
		var offset := Vector2(rng.randf_range(-ZED_SPREAD.x, ZED_SPREAD.x), rng.randf_range(-ZED_SPREAD.y, ZED_SPREAD.y))
		var creature := creature_spawner.spawn(resource, origin + offset, true)
		if creature != null:
			return creature
	# A bounded lattice covers narrow clear areas when random scatter repeatedly hits scenery.
	var step := int(CreatureSpawner.SPAWN_CLEARANCE_RADIUS * 2.0)
	for y in range(-int(ZED_SPREAD.y), int(ZED_SPREAD.y) + 1, step):
		for x in range(-int(ZED_SPREAD.x), int(ZED_SPREAD.x) + 1, step):
			var creature := creature_spawner.spawn(resource, origin + Vector2(x, y), true)
			if creature != null:
				return creature
	return null

func to_dict() -> Dictionary:
	var doors: Array[Dictionary] = []
	var boxes: Array[Dictionary] = []
	for door in $Doors.get_children():
		doors.append(door.to_dict())
	for box in $Boxes.get_children():
		boxes.append(box.to_dict())
	return {"depth": depth, "visit_seed": visit_seed, "doors": doors, "boxes": boxes, "spent_points": spent_points.duplicate(),
		"check_elapsed": _check_elapsed, "check_error": _check_error,
		"loot_rng": str(loot_service.rng.state), "creature_rng": str(creature_spawner.rng.state)}
