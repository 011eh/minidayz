class_name RadiationController
extends Node

const NO_EXPOSURE := -1.0
const SURFACE_RADIUS_MIN := 400
const SURFACE_RADIUS_MAX := 600
const SURFACE_SCATTER := 300.0
const INTENSITY_DISTANCE_UNIT := 100.0
const BUNKER_RADIUS_MIN := 1000
const BUNKER_RADIUS_MAX := 1500
const BUNKER_LONGITUDINAL_FRACTIONS := [0.2, 0.4, 0.7, 0.9]
const WARNING_VOLUME_DB := 0.0
const ROAD_RULE := {"chance_denominator": 10, "max_strength": 2.0}
const FOREST_SETTLEMENT_RULE := {"chance_denominator": 5, "max_strength": 2.5}
const MILITARY_RULE := {"chance_denominator": 3, "max_strength": 3.0}
const SPARSE_SETTLEMENT_RULE := {"chance_denominator": 8, "max_strength": 2.5}
const SURFACE_RULES := {
	"res://environment/location_template/road/road_h_12.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_h_bus_12.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_h_checkpoint_12.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_h_convoy_12.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_v_13.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_v_convoy_13.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_cross_14.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_cross_nato_14.tscn": ROAD_RULE,
	"res://environment/location_template/road/road_cross_sandbags_14.tscn": ROAD_RULE,
	"res://environment/location_template/gas_station/gas_station_30.tscn": ROAD_RULE,
	"res://environment/location_template/gas_station/gas_station_31.tscn": ROAD_RULE,
	"res://environment/location_template/wild/forest_1.tscn": FOREST_SETTLEMENT_RULE,
	"res://environment/location_template/wild/forest_2.tscn": FOREST_SETTLEMENT_RULE,
	"res://environment/location_template/military/military_5.tscn": MILITARY_RULE,
	"res://environment/location_template/military/military_22.tscn": MILITARY_RULE,
	"res://environment/location_template/city/city_6.tscn": FOREST_SETTLEMENT_RULE,
	"res://environment/location_template/village/village_16.tscn": FOREST_SETTLEMENT_RULE,
	"res://environment/location_template/village/village_17.tscn": FOREST_SETTLEMENT_RULE,
	"res://environment/location_template/city/city_21.tscn": SPARSE_SETTLEMENT_RULE,
	"res://environment/location_template/village/village_4.tscn": SPARSE_SETTLEMENT_RULE,
}
const SMALL_SOUNDS := [preload("res://asset/media/effect/rad_sml_1.ogg"),
	preload("res://asset/media/effect/rad_sml_2.ogg"), preload("res://asset/media/effect/rad_sml_3.ogg")]
const MEDIUM_SOUNDS := [preload("res://asset/media/effect/rad_med_1.ogg"),
	preload("res://asset/media/effect/rad_med_2.ogg")]
const HIGH_SOUNDS := [preload("res://asset/media/effect/rad_high_1.ogg"),
	preload("res://asset/media/effect/rad_high_2.ogg")]

var world: GameWorld
var actor: Player
var surface_zones: Array[Dictionary] = []
var bunker_zones: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var _sound_rng := RandomNumberGenerator.new()
var _audio := AudioStreamPlayer.new()
var _bindings := SignalBindings.new()
var _restoring := false

func setup(host_world: GameWorld) -> void:
	world = host_world
	rng.seed = hash([world.ground.world_seed, "radiation_zones"])
	_sound_rng.seed = hash([world.ground.world_seed, "radiation_audio"])
	_audio.volume_db = WARNING_VOLUME_DB
	add_child(_audio)
	for y in range(WorldGrid.SIZE_IN_BLOCKS):
		for x in range(WorldGrid.SIZE_IN_BLOCKS):
			var block := Vector2i(x, y)
			var template := world.ground.locations_root.get_node_or_null("Block_%d_%d" % [x, y])
			if template == null:
				continue
			var rule := surface_rule(template.scene_file_path)
			if rule.is_empty() or rng.randi_range(1, rule.chance_denominator) != 1:
				continue
			var center := WorldGrid.block_origin_px(block) + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5
			var point := center + Vector2(rng.randf_range(-SURFACE_SCATTER, SURFACE_SCATTER),
				rng.randf_range(-SURFACE_SCATTER, SURFACE_SCATTER))
			surface_zones.append({"block": [x, y], "position": [point.x, point.y],
				"radius": rng.randi_range(SURFACE_RADIUS_MIN, SURFACE_RADIUS_MAX),
				"strength": rng.randf_range(1.0, rule.max_strength) + world.ground.level})
	world.player_bound.connect(bind_player)
	world.bunker_host.visit_changed.connect(_sync_bunker)
	bind_player(world.player)

static func surface_rule(template_path: String) -> Dictionary:
	return SURFACE_RULES.get(template_path, {})

func bind_player(value: Player) -> void:
	if is_instance_valid(actor) and actor.status.radiation_query == intensity_at_player:
		actor.status.radiation_query = Callable()
		actor.status.radiation_active_query = Callable()
	_bindings.clear()
	_audio.stop()
	actor = value if WorldActionContext.is_live(value) and world.is_ancestor_of(value) else null
	if actor != null:
		actor.status.radiation_query = intensity_at_player
		actor.status.radiation_active_query = is_active
		_bindings.bind(actor.status.radiation_sampled, _play_sample)
		_bindings.bind(actor.died, _audio.stop)

func _sync_bunker() -> void:
	bunker_zones.clear()
	var bunker := world.bunker_host.bunker
	if not world.world_state.in_bunker or not WorldActionContext.is_live(bunker):
		return
	var random := RandomNumberGenerator.new()
	random.seed = hash([bunker.visit_seed, "radiation_zones"])
	var bounds := bunker.pixel_bounds()
	for fraction in BUNKER_LONGITUDINAL_FRACTIONS:
		var point := bounds.position + bounds.size * Vector2(fraction, 0.5)
		bunker_zones.append({"position": [point.x, point.y],
			"radius": random.randi_range(BUNKER_RADIUS_MIN, BUNKER_RADIUS_MAX),
			"strength": random.randf_range(1.0, 3.0) + world.ground.level})

func is_active() -> bool:
	if not WorldActionContext.is_live(world) or not world.is_world_ready or not world.can_process() \
			or not WorldActionContext.is_live(actor) or not world.is_ancestor_of(actor) \
			or world.player != actor or not actor.can_process() or actor.status.health <= 0.0 or not can_process():
		return false
	if world.world_state.in_bunker:
		var bunker := world.bunker_host.bunker
		return WorldActionContext.is_live(bunker) and bunker.can_process() and bunker.is_ancestor_of(actor)
	return world.ground.can_process() and world.entities.can_process() and world.entities.is_ancestor_of(actor)

func intensity_at_player() -> float:
	if not is_active():
		return NO_EXPOSURE
	if world.world_state.in_bunker:
		return intensity_at(actor.global_position, bunker_zones)
	return intensity_at(world.ground.to_local(actor.global_position), surface_zones)

static func intensity_at(point: Vector2, zones: Array[Dictionary]) -> float:
	var nearest: Dictionary = {}
	var distance := INF
	for zone in zones:
		var current := point.distance_to(Vector2(zone.position[0], zone.position[1]))
		if current < distance:
			distance = current
			nearest = zone
	if nearest.is_empty() or distance >= nearest.radius:
		return NO_EXPOSURE
	return roundi((float(nearest.radius) - distance) / INTENSITY_DISTANCE_UNIT) * float(nearest.strength)

func _play_sample(intensity: float) -> void:
	if intensity_at_player() < 0.0:
		_audio.stop()
		return
	var sounds := SMALL_SOUNDS if intensity < 4.0 else (MEDIUM_SOUNDS if intensity <= 7.0 else HIGH_SOUNDS)
	_audio.stream = sounds[_sound_rng.randi_range(0, sounds.size() - 1)]
	_audio.play()

func to_dict() -> Dictionary:
	return {"rng": SaveRecord.rng_to_dict(rng), "surface_zones": surface_zones.duplicate(true)}

static func valid_record(record: Dictionary, level: int) -> bool:
	if record.size() != 2 or not SaveRecord.json_value(record) or not SaveRecord.valid_rng(record.get("rng")) \
			or not record.get("surface_zones") is Array or record.surface_zones.size() > WorldGrid.SIZE_IN_BLOCKS ** 2:
		return false
	var seen := {}
	for zone in record.surface_zones:
		if not zone is Dictionary or zone.size() != 4 or not SaveRecord.vector(zone.get("block")) \
				or not SaveRecord.vector(zone.get("position")) \
				or not SaveRecord.integer(zone.get("radius"), SURFACE_RADIUS_MIN, SURFACE_RADIUS_MAX):
			return false
		for coordinate in zone.block:
			if not SaveRecord.integer(coordinate, 0, WorldGrid.SIZE_IN_BLOCKS - 1): return false
		var block := Vector2i(zone.block[0], zone.block[1])
		if seen.has(block) or not SaveRecord.number(zone.get("strength"), 1.0 + level, 3.0 + level):
			return false
		var center := WorldGrid.block_origin_px(block) + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5
		var offset := Vector2(zone.position[0], zone.position[1]) - center
		if absf(offset.x) > SURFACE_SCATTER or absf(offset.y) > SURFACE_SCATTER: return false
		seen[block] = true
	return true

func from_dict(record: Dictionary) -> bool:
	if _restoring or not WorldActionContext.is_live(world) or world.is_world_ready \
			or not valid_record(record, world.ground.level):
		return false
	for zone in record.surface_zones:
		var block := Vector2i(zone.block[0], zone.block[1])
		var template := world.ground.locations_root.get_node_or_null("Block_%d_%d" % [block.x, block.y])
		if template == null:
			return false
		var rule := surface_rule(template.scene_file_path)
		if rule.is_empty() or float(zone.strength) > float(rule.max_strength) + world.ground.level:
			return false
	_restoring = true
	SaveRecord.restore_rng(rng, record.rng)
	surface_zones.assign(record.surface_zones.duplicate(true))
	for zone in surface_zones:
		zone["block"] = [int(zone.block[0]), int(zone.block[1])]
		zone["radius"] = int(zone.radius)
	_restoring = false
	return true

func _exit_tree() -> void:
	_audio.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(actor) \
			and is_instance_valid(actor.status) \
			and actor.status.radiation_query == intensity_at_player:
		actor.status.radiation_query = Callable()
		actor.status.radiation_active_query = Callable()
