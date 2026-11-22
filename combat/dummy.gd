class_name CombatDummy
extends CharacterBody2D

## Test target on the enemy body layer: records every DamageInfo it receives.

signal damaged(info: DamageInfo)

const HIT_FLASH_SECONDS := 0.15

var received: Array[DamageInfo] = []
var total_damage := 0.0

func take_damage(info: DamageInfo) -> void:
	if info == null:
		return
	received.append(info)
	# The dummy stands in for a zombie, so headshot extras count.
	total_damage += info.zombie_damage()
	damaged.emit(info)
	var sprite := get_node_or_null("Sprite2D") as CanvasItem
	if sprite != null and is_inside_tree():
		sprite.modulate = Color(1.0, 0.4, 0.4) if not info.is_crit else Color(1.0, 0.9, 0.2)
		var flash := sprite.create_tween()
		flash.tween_interval(HIT_FLASH_SECONDS)
		flash.tween_property(sprite, ^"modulate", Color.WHITE, 0.0)

func clear() -> void:
	received.clear()
	total_damage = 0.0
