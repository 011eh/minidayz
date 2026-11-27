class_name Building
extends Node2D

const OCCLUDED_ROOF_ALPHA := 0.25
const INDOOR_DOOR_ALPHA := 0.25

@export var indoor_heat := 0.0

var interior_zone: PlayerRegion:
	get: return $InteriorZone as PlayerRegion
var roof_zone: OriginRegion:
	get: return $RoofZone as OriginRegion
var heat_source: HeatSource:
	get: return $HeatSource as HeatSource

var _doors: Array[Door] = []

func _ready() -> void:
	add_to_group(&"world_building")
	heat_source.heat_value = indoor_heat
	heat_source.is_warm_zone = indoor_heat > 0.0
	heat_source.kind = HeatSource.Kind.INDOOR
	for child in get_children():
		if child is Door:
			_doors.append(child)
	interior_zone.presence_changed.connect(_update_exterior_occlusion)
	roof_zone.presence_changed.connect(_update_exterior_occlusion)
	_update_exterior_occlusion()

func has_players_inside() -> bool:
	return interior_zone.has_players()

func footprint_rect() -> Rect2:
	return %Inside.transform * %Inside.get_rect()

func footprint_contains(global_point: Vector2, margin: float = 0.0) -> bool:
	return %Inside.get_rect().grow(margin).has_point(%Inside.to_local(global_point))

func _update_exterior_occlusion() -> void:
	var inside := has_players_inside()
	%Outside.self_modulate.a = 0.0 if inside else (OCCLUDED_ROOF_ALPHA if roof_zone.has_players() else 1.0)
	for segment in %Outside.get_children():
		if segment is SortSegment:
			segment.modulate.a = %Outside.self_modulate.a
	var occupied := interior_zone.occupied_shapes()
	for door in _doors:
		if is_instance_valid(door):
			door.set_fade(INDOOR_DOOR_ALPHA if _overlaps_occupied_zone(door, occupied) else 1.0)

func _overlaps_occupied_zone(door: Door, occupied: Array[CollisionShape2D]) -> bool:
	if occupied.is_empty():
		return false
	var bounds := door.visual_rect()
	if not bounds.has_area():
		return false
	var sprite_shape := RectangleShape2D.new()
	sprite_shape.size = bounds.size
	var sprite_transform := door.global_transform * Transform2D(0.0, bounds.get_center())
	for zone in occupied:
		if zone.shape.collide(zone.global_transform, sprite_shape, sprite_transform):
			return true
	return false
