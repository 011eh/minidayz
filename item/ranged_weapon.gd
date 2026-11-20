extends DurabilityItem

class_name RangedWeapon


@export_storage var round: NumberItem:
	set(value):
		if round != null and round.changed.is_connected(_on_round_changed):
			round.changed.disconnect(_on_round_changed)
		round = value
		if round != null:
			round.changed.connect(_on_round_changed)
		emit_changed()

func _on_round_changed() -> void:
	if round != null and not Item.is_live(round):
		round = null
	else:
		emit_changed()

func get_resource() -> RangedWeaponResource:
	return resource

func get_round_count() -> int:
	return round.number if _has_live_round() else 0

func get_loaded_ammo_type() -> NumberItemResource:
	return round.get_resource() if _has_live_round() else null

func can_fire() -> bool:
	return durability > 0.0 and get_round_count() > 0


func consume_round() -> bool:
	if not _has_live_round():
		round = null
		return false
	var spent := round
	if spent.number <= 1:
		round = null
	spent.number -= 1
	return true

func reload(ammo: NumberItem) -> int:
	if not accepts(ammo):
		return 0
	if not _has_live_round():
		round = null
	elif round.resource != ammo.resource:
		return 0
	var number_can_reload := mini(ammo.number, get_resource().mag_size - get_round_count())
	if number_can_reload <= 0:
		return 0
	if round != null:
		round.number += number_can_reload
	else:
		round = ammo.duplicate()
		round.number = number_can_reload
	ammo.number -= number_can_reload
	return number_can_reload

func eject() -> NumberItem:
	var ammo = round if _has_live_round() else null
	round = null
	return ammo

func _has_live_round() -> bool:
	return Item.is_live(round)

func accepts(ammo: NumberItem) -> bool:
	return Item.is_live(ammo) and get_resource().ammo_types.has(ammo.resource)

func to_dict() -> Dictionary:
	var data := super.to_dict()
	data["round"] = round.to_dict() if _has_live_round() else null
	return data

func apply_dict(data: Dictionary, database: ItemDatabase) -> bool:
	if not super.apply_dict(data, database):
		return false
	if data.get("round") == null:
		return true
	if not data.round is Dictionary:
		return false
	var ammo := database.from_dict(data.round) as NumberItem
	if not accepts(ammo) or ammo.number > get_resource().mag_size:
		return false
	round = ammo
	return true
