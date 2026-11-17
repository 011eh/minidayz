class_name AcidExposure
extends Node

var _puddles: Array[AcidPuddle] = []
var _elapsed := 0.0

static func for_body(body: Node2D) -> AcidExposure:
	for child in body.get_children():
		if child is AcidExposure:
			return child
	var exposure := new()
	exposure.name = "AcidExposure"
	body.add_child(exposure)
	return exposure

func enter(puddle: AcidPuddle) -> void:
	if not _puddles.has(puddle):
		_puddles.append(puddle)

func leave(puddle: AcidPuddle) -> void:
	_puddles.erase(puddle)

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	for index in range(_puddles.size() - 1, -1, -1):
		if not is_instance_valid(_puddles[index]) or not _puddles[index].is_inside_tree() \
				or _puddles[index].is_queued_for_deletion():
			_puddles.remove_at(index)
	var active: AcidPuddle
	for puddle in _puddles:
		if puddle.is_active():
			active = puddle
			break
	if active == null:
		return
	_elapsed += delta
	while _elapsed >= 1.0 - 0.000001:
		_elapsed -= 1.0
		var body := get_parent()
		if body.has_method(&"take_damage"):
			body.take_damage(DamageInfo.new(AcidPuddle.DAMAGE, DamageInfo.Source.ACID, active))
		var status = body.get(&"status")
		if status != null and active.rng.randf() < AcidPuddle.INFECTION_CHANCE:
			status.infect()
