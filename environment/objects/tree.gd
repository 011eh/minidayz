@tool
class_name ChoppableTree
extends Node2D


@export
var chops_to_fell: int = 5
@export var fall_sound: AudioStream
@export var wood_piles: int = 1
@export var wood_stick_stacks: int = 2
@export var ashwood_sticks: int = 0
@export var wood_pile_type: ItemResource = preload("res://item/res/number_item/wood_piles.tres")
@export var wood_stick_type: ItemResource = preload("res://item/res/number_item/wood_sticks.tres")
@export var ashwood_stick_type: ItemResource = preload("res://item/res/number_item/ashwood_stick.tres")
@export var loot_service: LootProvider

const DROP_HALF_WIDTH := 30.0
const DROP_DEPTH := 10.0

var _felled: bool = false
var _hp: int

@onready var _sprite := get_node_or_null(^"Sprite") as Sprite2D
@onready var _trunk_shape := get_node_or_null(^"Trunk/TrunkShape") as CollisionShape2D


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_hp = chops_to_fell
	_update_frame()


func chop() -> void:
	if _felled:
		return
	_hp = maxi(_hp - 1, 0)
	if _hp == 0:
		_fell()


func is_felled() -> bool:
	return _felled

func to_dict() -> Dictionary:
	return {"hp": _hp, "felled": _felled}

func valid_record(data: Dictionary) -> bool:
	return SaveRecord.integer(data.get("hp"), 0, chops_to_fell) and data.get("felled") is bool \
		and data.felled == (data.hp == 0)

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	_hp = int(data.hp)
	_felled = data.felled
	_update_frame()
	if is_instance_valid(_trunk_shape):
		_trunk_shape.set_deferred("disabled", _felled)
	return true


func _fell() -> void:
	_felled = true
	_update_frame()

	if fall_sound != null:
		var sound := AudioStreamPlayer2D.new()
		sound.name = "FallSound"
		sound.stream = fall_sound
		var vorbis := fall_sound as AudioStreamOggVorbis
		if vorbis != null and vorbis.loop:
			# 现有音效导入开启了循环，使用副本单次播放以触发结束释放。
			var one_shot := vorbis.duplicate() as AudioStreamOggVorbis
			one_shot.loop = false
			sound.stream = one_shot
		sound.finished.connect(sound.queue_free)
		add_child(sound)
		sound.play()

	# 砍倒后躯干变为可穿行，玩家可越过倒木
	if is_instance_valid(_trunk_shape):
		_trunk_shape.set_deferred("disabled", true)
	_drop_wood()

func _drop_wood() -> void:
	var service := loot_service if is_instance_valid(loot_service) else LootPoint.service_for(self)
	if not is_instance_valid(service) or not service.can_spawn_for(self):
		return
	var rng := service.rng_for(self)
	for drop in [[wood_pile_type.id, wood_piles], [wood_stick_type.id, wood_stick_stacks],
			[ashwood_stick_type.id, ashwood_sticks]]:
		for repeat in range(maxi(0, drop[1])):
			var offset := Vector2(rng.randf_range(-DROP_HALF_WIDTH, DROP_HALF_WIDTH), rng.randf_range(0.0, DROP_DEPTH))
			service.spawn_item_at(to_global(offset), drop[0], self, rng)


func _update_frame() -> void:
	if is_instance_valid(_sprite):
		_sprite.frame = 1 if _felled else 0
