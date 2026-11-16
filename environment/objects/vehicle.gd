@tool
class_name Vehicle
extends StaticBody2D


@export
var color_count: int = 1
@export
var has_open_state: bool = false
@export var variants: Array[VehicleVariant] = []
var _color_row: int = 0
var _opened: bool = false
var _spawn_rng_applied := false

@onready var _sprite := get_node_or_null(^"Sprite") as Sprite2D


func _ready() -> void:
	if Engine.is_editor_hint():
		return

	if not _spawn_rng_applied:
		var count := _effective_color_count()
		_color_row = randi() % count if count > 1 else 0
	_update_frame()

func apply_spawn_rng(rng: RandomNumberGenerator) -> void:
	# 模板在入树前调用随机钩子，早于 @onready；首次调用先填缓存。
	if not is_node_ready() and not is_instance_valid(_sprite):
		_sprite = get_node_or_null(^"Sprite") as Sprite2D
	var count := _effective_color_count()
	_color_row = rng.randi() % count if count > 1 else 0
	_spawn_rng_applied = true
	_update_frame()

func _effective_color_count() -> int:
	if not variants.is_empty():
		return variants.size()
	return maxi(1, mini(color_count, _sprite.vframes) if is_instance_valid(_sprite) else color_count)

func get_variant() -> VehicleVariant:
	return variants[_color_row] if _color_row < variants.size() else null

func open() -> void:
	if not has_open_state or _opened:
		return
	_opened = true
	_update_frame()

func is_opened() -> bool:
	return _opened

func close() -> void:
	_opened = false
	_update_frame()

func _update_frame() -> void:
	if not is_instance_valid(_sprite):
		return
	var state_col := 1 if (_opened and has_open_state) else 0
	var variant := get_variant()
	_sprite.frame_coords = Vector2i(state_col, variant.sprite_row if variant != null else _color_row)
