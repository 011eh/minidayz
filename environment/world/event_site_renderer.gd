class_name EventSiteRenderer
extends RefCounted

const HELICOPTER := preload("res://environment/objects/heli_crash.tscn")
const ARMORED_HORIZONTAL := preload("res://environment/objects/hammer_crash_h.tscn")
const ARMORED_VERTICAL := preload("res://environment/objects/hammer_crash_v.tscn")
const ENTRANCE := preload("res://bunker/bunker_entrance.tscn")
const CLEARANCE := 12.0
const VERTICAL_ROADS: Array[WorldGrid.BlockType] = [
	WorldGrid.BlockType.ROAD_V, WorldGrid.BlockType.ROAD_V_LEFT, WorldGrid.BlockType.ROAD_V_RIGHT,
]

static func install(grid: WorldGrid, locations: Node2D,
		profile: EventSiteProfile = EventSitePlacer.DEFAULT_PROFILE) -> Array[Node2D]:
	var result: Array[Node2D] = []
	if grid == null or not WorldActionContext.is_live(locations) or profile == null or not profile.is_valid():
		return result
	for entry in grid.feature_snapshot():
		var block: Vector2i = entry.block
		var feature := grid.get_feature(block)
		var template := locations.get_node_or_null("Block_%d_%d" % [block.x, block.y]) as LocationTemplate
		if not WorldActionContext.is_live(template):
			continue
		var existing := template.get_node_or_null("EventSite") as Node2D
		if existing != null:
			result.append(existing)
			continue
		var scene := scene_for(feature, grid.get_block(block))
		var rule := profile.rule_for(feature)
		if scene == null or rule == null:
			continue
		var site := scene.instantiate() as Node2D
		site.name = &"EventSite"
		site.position = rule.offset
		template.add_child(site)
		prune_overlaps(template.get_node_or_null("Slots"), site)
		result.append(site)
	return result

static func scene_for(feature: WorldGrid.Feature, type: WorldGrid.BlockType) -> PackedScene:
	match feature:
		WorldGrid.Feature.HELI_WRECK: return HELICOPTER
		WorldGrid.Feature.HAMMER_WRECK: return ARMORED_VERTICAL if type in VERTICAL_ROADS else ARMORED_HORIZONTAL
		WorldGrid.Feature.BUNKER_ENTRANCE: return ENTRANCE
	return null

static func prune_overlaps(slots: Node, site: Node2D) -> void:
	if slots == null:
		return
	var clearance := bounds_of(site).grow(CLEARANCE)
	for object in slots.get_children():
		if object is Node2D and clearance.intersects(bounds_of(object), true):
			slots.remove_child(object)
			object.queue_free()

static func bounds_of(root: Node2D) -> Rect2:
	var bounds := Rect2(root.global_position, Vector2.ZERO)
	var nodes: Array[Node] = [root]
	while not nodes.is_empty():
		var node := nodes.pop_back() as Node
		if node is Sprite2D and node.texture != null:
			bounds = bounds.merge(node.global_transform * node.get_rect())
		elif node is CollisionShape2D and node.shape != null and not node.disabled \
				and node.get_parent() is PhysicsBody2D:
			bounds = bounds.merge(node.global_transform * node.shape.get_rect())
		elif node is CollisionPolygon2D and not node.disabled and node.get_parent() is PhysicsBody2D:
			for point in node.polygon:
				bounds = bounds.expand(node.to_global(point))
		nodes.append_array(node.get_children())
	return bounds
