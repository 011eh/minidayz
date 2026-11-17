class_name PlacementRules
extends RefCounted

const MAX_DISTANCE := 100.0
const QUERY_LIMIT := 256
const PLAYER_CLEARANCE := Vector2(10, 10)

static func check(actor: Node2D, entry: DeployableResource, variant_index: int, position: Vector2,
		angle := 0.0, surface_query: Callable = Callable(), restricted_query: Callable = Callable()) -> StringName:
	if not WorldActionContext.is_live(actor) or entry == null or variant_index < 0 \
			or variant_index >= entry.variants.size() or entry.variants[variant_index] == null \
			or not entry.variants[variant_index].is_valid() \
			or not position.is_finite() or not is_finite(angle):
		return &"invalid_context"
	if restricted_query.is_valid() and restricted_query.call(actor, position):
		return &"restricted_location"
	if entry.placement == DeployableResource.Placement.AT_FEET:
		return &""
	if entry.placement == DeployableResource.Placement.PREVIEW \
			and actor.global_position.distance_to(position) > MAX_DISTANCE:
		return &"too_far"
	var variant := entry.variants[variant_index]
	var transform := Transform2D(angle, position) * variant.footprint_transform
	if surface_query.is_valid():
		var reason: StringName = surface_query.call(variant.footprint, transform)
		if reason != &"":
			return reason
	var foot_probe := RectangleShape2D.new()
	foot_probe.size = PLAYER_CLEARANCE
	if variant.footprint.collide(transform, foot_probe, Transform2D(0.0, actor.global_position)):
		return &"player_overlap"
	var bounds := transform * variant.footprint.get_rect()
	for node in actor.get_tree().get_nodes_in_group(&"world_building"):
		if node is Building and WorldActionContext.belongs_to(node, actor) \
				and (node.global_transform * node.footprint_rect()).intersects(bounds):
			return &"building_interior"
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = variant.footprint
	query.transform = transform
	query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.PLAYER | PhysicsLayers.ENVIRONMENT
	query.collide_with_areas = true
	var own_colliders: Array[RID] = []
	if actor is CollisionObject2D:
		own_colliders.append(actor.get_rid())
	for child in actor.get_children():
		if child is CollisionObject2D:
			own_colliders.append(child.get_rid())
	query.exclude = own_colliders
	var hits := actor.get_world_2d().direct_space_state.intersect_shape(query, QUERY_LIMIT)
	for hit in hits:
		var collider: Object = hit.collider
		if collider is Node and not WorldActionContext.is_live(collider):
			continue
		if collider is HeatSource:
			if entry.blocks_warm_zones and collider.is_available() and collider.is_warm_zone:
				return &"warm_zone"
		elif collider is CollisionObject2D:
			if collider.collision_layer & PhysicsLayers.PLAYER:
				return &"player_overlap"
			if collider.collision_layer & PhysicsLayers.WORLD or collider.is_in_group(&"deployment_footprint"):
				return &"occupied"
		elif collider is TileMapLayer:
			return &"occupied"
	return &"occupied" if hits.size() == QUERY_LIMIT else &""
