class_name BunkerLootbox
extends Area2D

signal opened_changed

const OPEN_HOLD_SECONDS := 2.0
const OPEN_FADE_SECONDS := 1.0

@export var pool_key: StringName = LootTable.BUNKER_SUPPLIES
@export var closed_texture: Texture2D
@export var opened_texture: Texture2D
var opened := false
var _fade: Tween

func _ready() -> void:
	area_entered.connect(_on_sensor_entered)
	_refresh()
	$Sprite.modulate.a = 0.0 if opened else 1.0

func _on_sensor_entered(sensor: Area2D) -> void:
	if sensor is HeatProbe:
		# Ground-item areas must be created after the physics server finishes contact queries.
		call_deferred("try_open", sensor.get_parent() as Player)

func try_open(actor: Player) -> bool:
	if opened or not WorldActionContext.belongs_to(self, actor) or not can_process() \
			or not actor.can_process() or actor.status.health <= 0.0 or not overlaps_area(actor.status.heat_probe):
		return false
	var service := LootProvider.service_for(self) as LootService
	if service == null or not service.players.has(actor) or not service.can_spawn_for(self) \
			or service.table == null or not service.table.pools.has(pool_key):
		return false
	var state := service.rng.state
	var selection := service.table.roll_bundle_selection(service.table.pools[pool_key], service.rng)
	var bundle: PackedInt32Array = selection.get("project_item_ids", PackedInt32Array())
	var offsets: PackedVector2Array = selection.get("drop_offsets", PackedVector2Array())
	if bundle.is_empty() or (not offsets.is_empty() and offsets.size() != bundle.size()):
		service.rng.state = state
		return false
	for offset in offsets:
		if not offset.is_finite():
			service.rng.state = state
			return false
	for project_item_id in bundle:
		if ItemCreator.get_resource(project_item_id) == null:
			service.rng.state = state
			return false
	opened = true
	_refresh()
	for index in bundle.size():
		var offset := offsets[index] if not offsets.is_empty() else Vector2(index * 10.0, 5.0)
		service.spawn_item_at(global_position + offset, bundle[index], self)
	opened_changed.emit()
	if WorldActionContext.is_live(self):
		_fade = create_tween()
		_fade.tween_interval(OPEN_HOLD_SECONDS)
		_fade.tween_property($Sprite, "modulate:a", 0.0, OPEN_FADE_SECONDS)
	return true

func _refresh() -> void:
	$Sprite.texture = opened_texture if opened else closed_texture

func to_dict() -> Dictionary:
	return {"opened": opened}

func from_dict(data: Dictionary) -> bool:
	if not data.get("opened") is bool:
		return false
	opened = data.opened
	if is_node_ready():
		if _fade != null and _fade.is_valid():
			_fade.kill()
		_refresh()
		$Sprite.modulate.a = 0.0 if opened else 1.0
	return true
