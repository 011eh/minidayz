class_name BunkerDoor
extends StaticBody2D

signal opened_changed

const SLIDE_PIXELS := 100.0
const SLIDE_SECONDS := 0.6

@export var locked := false
var opened := false
var _tween: Tween
var _closed_sprite_position := Vector2.ZERO

func _ready() -> void:
	_closed_sprite_position = $Sprite.position
	_apply_opened()
	$Contact.area_entered.connect(_on_contact)

func _on_contact(sensor: Area2D) -> void:
	if sensor is HeatProbe:
		try_open(sensor.get_parent() as Player)

func try_open(actor: Player) -> bool:
	if opened or not WorldActionContext.belongs_to(self, actor) or not can_process() \
			or not actor.can_process() or actor.status.health <= 0.0 or not $Contact.overlaps_area(actor.status.heat_probe):
		return false
	if locked:
		actor.show_message(tr("Bunker door locked"))
		return false
	opened = true
	set_deferred(&"collision_layer", 0)
	$Sound.play()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property($Sprite, ^"position:y", $Sprite.position.y - SLIDE_PIXELS, SLIDE_SECONDS)
	_tween.tween_property($Sprite, ^"modulate:a", 0.0, SLIDE_SECONDS)
	opened_changed.emit()
	return true

func to_dict() -> Dictionary:
	return {"opened": opened}

func from_dict(data: Dictionary) -> bool:
	if not data.get("opened") is bool or (locked and data.opened):
		return false
	if _tween != null:
		_tween.kill()
		_tween = null
	opened = data.opened
	if is_node_ready():
		_apply_opened()
	return true

func _apply_opened() -> void:
	set_deferred(&"collision_layer", 0 if opened else PhysicsLayers.WORLD)
	$Sprite.position = _closed_sprite_position - (Vector2(0, SLIDE_PIXELS) if opened else Vector2.ZERO)
	$Sprite.modulate.a = 0.0 if opened else 1.0
