class_name Campfire
extends Node2D

signal state_changed

const MAX_CHARGES := 3
const BURN_SECONDS := 180.0
const LIGHT_FADE_SECONDS := 10.0
const QUERY_LIMIT := 256

var charges: int:
	get: return _charges
var burn_remaining: float:
	get: return _burn_remaining
var state_revision: int:
	get: return _state_revision

var _charges := MAX_CHARGES
var _burn_remaining := 0.0
var _state_revision := 0
var _busy := false

@onready var heat_source := $HeatSource as HeatSource
@onready var light := $Light as PointLight2D
@onready var flame := $Flame as AnimatedSprite2D
@onready var sound := $BurnSound as AudioStreamPlayer2D

func _ready() -> void:
	_sync_state()
	if _charges == 0:
		queue_free()

func _exit_tree() -> void:
	if is_instance_valid(heat_source):
		heat_source.active = false
	if is_instance_valid(sound):
		sound.stop()
	request_ready()

func is_available(burning: bool) -> bool:
	return WorldActionContext.is_live(self) and can_process() and _charges > 0 \
		and (_burn_remaining > 0.0) == burning

func ignite() -> bool:
	if _busy or not is_available(false):
		return false
	_busy = true
	_burn_remaining = BURN_SECONDS
	_state_revision += 1
	_sync_state()
	state_changed.emit()
	_busy = false
	return true

func _physics_process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	if _busy or not is_finite(delta) or delta <= 0.0 or not is_available(true):
		return
	_busy = true
	_burn_remaining = maxf(0.0, _burn_remaining - delta)
	if _burn_remaining == 0.0:
		_charges -= 1
		_state_revision += 1
		_sync_state()
		state_changed.emit()
		if _charges == 0:
			queue_free()
	else:
		light.energy = minf(1.0, _burn_remaining / LIGHT_FADE_SECONDS)
	_busy = false

func _sync_state() -> void:
	var burning := _burn_remaining > 0.0 and _charges > 0
	heat_source.active = burning
	light.enabled = burning
	light.energy = minf(1.0, _burn_remaining / LIGHT_FADE_SECONDS)
	if burning:
		flame.play(&"on")
		if not sound.playing:
			sound.play()
	else:
		flame.stop()
		flame.animation = &"off"
		sound.stop()

func to_dict() -> Dictionary:
	return {"scene": scene_file_path, "position": [position.x, position.y],
		"charges": _charges, "burn_remaining": _burn_remaining}

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	_busy = true
	_charges = int(data.charges)
	_burn_remaining = float(data.burn_remaining)
	_state_revision += 1
	if is_node_ready():
		_sync_state()
		state_changed.emit()
		if _charges == 0:
			queue_free()
	_busy = false
	return true

func valid_record(data: Dictionary) -> bool:
	return not _busy and WorldActionContext.is_retained(self) \
		and SaveRecord.integer(data.get("charges"), 0, MAX_CHARGES) \
		and SaveRecord.number(data.get("burn_remaining"), 0.0, BURN_SECONDS) \
		and (data.charges != 0 or data.burn_remaining == 0.0)

static func find_for(actor: Node, burning: bool) -> Campfire:
	if not WorldActionContext.is_live(actor) or not actor is Node2D or not actor.can_process():
		return null
	var actor_2d := actor as Node2D
	var probe := actor.get_node_or_null(^"HeatProbe/Shape") as CollisionShape2D
	if not WorldActionContext.is_live(probe) or probe.disabled or probe.shape == null:
		return null
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe.shape
	query.transform = probe.global_transform
	query.collision_mask = PhysicsLayers.ENVIRONMENT
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hits := actor_2d.get_world_2d().direct_space_state.intersect_shape(query, QUERY_LIMIT)
	if hits.size() == QUERY_LIMIT:
		return null
	var selected: Campfire
	for hit in hits:
		var area := hit.collider as Area2D
		if not WorldActionContext.is_live(area) or not area.is_in_group(&"campfire_interaction"):
			continue
		var candidate := area.get_parent() as Campfire
		if candidate == null or not candidate.is_available(burning) or not WorldActionContext.belongs_to(candidate, actor):
			continue
		var contact := area.get_node_or_null(^"Shape") as CollisionShape2D
		# Shape queries may still return the previous physics transform in this frame.
		if not WorldActionContext.is_live(contact) or contact.disabled or contact.shape == null \
				or not probe.shape.collide(probe.global_transform, contact.shape, contact.global_transform):
			continue
		var distance := actor_2d.global_position.distance_squared_to(candidate.global_position)
		var selected_distance := actor_2d.global_position.distance_squared_to(selected.global_position) if selected != null else INF
		if selected == null or distance < selected_distance \
				or (distance == selected_distance and String(candidate.get_path()) < String(selected.get_path())):
			selected = candidate
	return selected

static func find_burning(actor: Node) -> Campfire:
	return find_for(actor, true)
