extends RefCounted

static func _rectangles(area: Area2D, errors: PackedStringArray) -> Array[CollisionShape2D]:
	var result: Array[CollisionShape2D] = []
	for child in area.get_children():
		if child is CollisionPolygon2D or (child is CollisionShape2D and not child.shape is RectangleShape2D):
			errors.append("%s/%s 必须使用 RectangleShape2D" % [area.name, child.name])
		elif child is CollisionShape2D and not child.disabled and child.shape.get_rect().has_area():
			result.append(child)
	return result

static func errors(building: Building) -> PackedStringArray:
	var result: PackedStringArray = []
	var interior := _rectangles(building.interior_zone, result)
	var heat := _rectangles(building.heat_source, result)
	var roof := _rectangles(building.roof_zone, result)
	if roof.is_empty():
		result.append("屋顶区域缺少有效形状")
	var wall_body := building.get_node("Inside/StaticBody2D") as StaticBody2D
	_check_wall_overlap(roof, wall_body, "屋顶", result)
	if building.indoor_heat <= 0.0:
		if not interior.is_empty() or not heat.is_empty() or building.heat_source.is_warm_zone:
			result.append("无室内建筑不应有暖区")
		return result
	if interior.is_empty() or heat.is_empty():
		result.append("室内与热源区域必须都有形状")
	if interior.size() != heat.size():
		result.append("室内与热源矩形数量不一致")
	var unmatched := heat.duplicate()
	for rect in interior:
		var match_index := unmatched.find_custom(func(other: CollisionShape2D) -> bool:
			return other.global_transform.is_equal_approx(rect.global_transform) \
				and other.shape.get_rect().is_equal_approx(rect.shape.get_rect()))
		if match_index < 0:
			result.append("室内与热源几何不一致")
		else:
			unmatched.remove_at(match_index)
	_check_wall_overlap(interior, wall_body, "室内", result)
	_check_wall_overlap(heat, wall_body, "热源", result)
	if not is_equal_approx(building.heat_source.heat_value, building.indoor_heat) \
		or not building.heat_source.is_eave or not building.heat_source.is_warm_zone \
		or building.heat_source.kind != HeatSource.Kind.INDOOR:
		result.append("室内热值或屋檐分类不一致")
	return result

static func _check_wall_overlap(regions: Array[CollisionShape2D], body: StaticBody2D, label: String, errors: PackedStringArray) -> void:
	for region in regions:
		if not _overlaps_wall(region, body):
			errors.append("%s区域与全部墙体碰撞形状均不重叠：%s" % [label, region.name])

static func _overlaps_wall(region: CollisionShape2D, body: StaticBody2D) -> bool:
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id):
			continue
		var wall_transform := body.global_transform * body.shape_owner_get_transform(owner_id)
		for index in body.shape_owner_get_shape_count(owner_id):
			if region.shape.collide(region.global_transform, body.shape_owner_get_shape(owner_id, index), wall_transform):
				return true
	return false
