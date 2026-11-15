class_name FishNestSlot
extends Node2D

const NEST_SCENE := preload("res://environment/objects/fishing/fish_nest.tscn")
const REENTRY_DISTANCE := 2000.0
const CHECK_INTERVAL := 1.0

@export var candidate_positions := PackedVector2Array([Vector2(150, 480), Vector2(810, 480), Vector2(480, 150), Vector2(480, 810)])
@export var pond_center := Vector2(480, 480)

var rng: RandomNumberGenerator
var nest: FishNest
var position_index := -1
var _outside := true
var _remaining := CHECK_INTERVAL

func _ready() -> void:
	_initialize.call_deferred()

func _initialize() -> void:
	if not WorldActionContext.is_retained(self) or is_instance_valid(nest):
		return
	if rng == null:
		rng = RandomNumberGenerator.new()
		var service := LootProvider.service_for(self) if is_inside_tree() else null
		var source := service.get("rng") as RandomNumberGenerator if service != null else null
		var parent := get_parent()
		rng.seed = hash([source.seed if source != null else 0, position if parent == null else global_position,
			parent.scene_file_path if parent != null else "", "pond_fish"])
	_create_nest()

func apply_spawn_rng(random: RandomNumberGenerator) -> void:
	if random == null or nest != null:
		return
	rng = RandomNumberGenerator.new()
	# Derive an independent stream without changing existing template choices.
	rng.seed = hash([random.seed, random.state, position, "pond_fish"])

func _create_nest() -> void:
	if candidate_positions.is_empty():
		return
	position_index = rng.randi_range(0, candidate_positions.size() - 1)
	_instantiate_nest()

func _instantiate_nest() -> void:
	nest = NEST_SCENE.instantiate() as FishNest
	nest.name = "FishNest"
	nest.position = candidate_positions[position_index]
	add_child(nest)

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not WorldActionContext.is_live(self):
		return
	_initialize()
	_remaining -= delta
	if _remaining > 0.0 or not is_instance_valid(nest):
		return
	_remaining = fposmod(_remaining, CHECK_INTERVAL)
	if _remaining == 0.0:
		_remaining = CHECK_INTERVAL
	var actors := _players()
	if actors.is_empty():
		return
	var nearby := false
	for actor in actors:
		if to_global(pond_center).distance_to(actor.global_position) <= REENTRY_DISTANCE:
			nearby = true
			break
	if nearby and _outside and not nest.present:
		position_index = rng.randi_range(0, candidate_positions.size() - 1)
		nest.position = candidate_positions[position_index]
		nest.present = true
	_outside = not nearby

func _players() -> Array[Node2D]:
	var result: Array[Node2D] = []
	var service := LootProvider.service_for(self)
	var actors: Array = service.get("players") if service != null else get_tree().get_nodes_in_group(&"player")
	for actor in actors:
		if is_instance_valid(actor) and actor is Node2D and FishNest._live(actor) and actor.can_process() \
				and WorldActionContext.belongs_to(self, actor):
			result.append(actor)
	return result

func to_dict() -> Dictionary:
	_initialize()
	if not is_instance_valid(nest) or rng == null:
		return {}
	return {"present": nest.present if is_instance_valid(nest) else false, "position_index": position_index,
		"outside": _outside, "remaining": _remaining, "rng_seed": str(rng.seed), "rng_state": str(rng.state)}

func valid_record(data: Dictionary) -> bool:
	if not data.get("present") is bool or not data.get("outside") is bool \
			or not SaveRecord.integer(data.get("position_index"), 0, candidate_positions.size() - 1) \
			or not Item.valid_number(data.get("remaining"), 0.0, CHECK_INTERVAL) \
			or not SaveRecord.integer_text(data.get("rng_seed")) or not SaveRecord.integer_text(data.get("rng_state")):
		return false
	return not is_instance_valid(nest) or nest.valid_record({"present": data.present, "kind": FishNest.Kind.POND})

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	position_index = int(data.position_index)
	if rng == null:
		rng = RandomNumberGenerator.new()
	rng.seed = data.rng_seed.to_int()
	rng.state = data.rng_state.to_int()
	if not is_instance_valid(nest):
		_instantiate_nest()
	nest.from_dict({"present": data.present, "kind": FishNest.Kind.POND})
	nest.position = candidate_positions[position_index]
	_outside = data.outside
	_remaining = float(data.remaining)
	return true
