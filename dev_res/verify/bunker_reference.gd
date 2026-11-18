extends RefCounted

enum OriginalObject { FLOOR = 779, WALLS = 781, DOOR = 782, SPAWN = 791, CRATE = 792, BOX = 793 }
enum InstanceField { WORLD, TYPE, PROPERTIES = 5 }
enum WorldField { WIDTH = 3, HEIGHT, TILEMAP = 13 }
enum TilemapField { WIDTH, HEIGHT, RUNS }
enum PropertyField { TILE_WIDTH = 1, TILE_HEIGHT }
enum SpriteField { ANIMATIONS = 7, FRAMES = 7, X = 2, Y, WIDTH, HEIGHT }
const ORIGINAL_POOL_KEYS := {51: &"bunker_supplies", 52: &"bunker_equipment", 53: &"bunker_special"}
const ORIGINAL_WALL_POLYGONS := 13
const USER_SUPPLIES := [
	[".45 ACP Ammo", ".357 Ammo", "9mm Ammo", "9x18 Ammo"],
	["7.62x39 Ammo", "5.45x39 Ammo", "5.56x45 Ammo", "7.62 Ammo", "7.62 Ammo", "7.62x39 Ammo"],
	["7.62 Ammo", "7.62 Ammo", "7.62x39 Ammo", "7.62x39 Ammo", "5.45x39 Ammo", "5.45x39 Ammo"],
	["Vitamins", "Bandage"], ["Duct Tape", "Duct Tape", "Cleaning Kit"], ["Sewing Kit", "Duct Tape"],
	["Landmine", "F1 Grenade", "Landmine"], ["Canteen", "Flare"], ["Gorka Helmet", "Tactical Bacon"],
	["Army Helmet", "Tactical Bacon"], ["Heat Pack", "Matches", "Whiskey"], ["Bulletproof Vest"], ["Press Vest"],
]
const USER_EQUIPMENT := [
	["Tetracycline", "Saline Bag"], ["Vitamins", "Blood Bag"], ["Cleaning Kit", "Duct Tape", "Sewing Kit"],
	["Canteen", "Canteen", "Army Knife"], ["RDS Scope"], ["PU Scope"], ["PSO-1 Scope"],
	["12cal Ammo", "Bandolier", "12cal Ammo"], ["SVD", "7.62 Ammo", "7.62 Ammo"],
	["Army Helmet", "Assault Vest"], ["High Capacity Vest"], ["Bulletproof Vest", "Army Helmet"],
	["Hunter Backpack"], ["Tortilla Backpack"], ["AUG", "5.56x45 Ammo", "5.56x45 Ammo"],
	["Saiga-12", "12cal Ammo", "12cal Ammo"], ["MAC-10", "9mm Ammo", "9mm Ammo"],
	["VSS", "9x39 Ammo", "9x39 Ammo"], ["SV-98", "7.62 Ammo", "7.62 Ammo"], ["MRE Ration 1"], ["Claymore", "Claymore"],
]
const SPECIAL := [
	["Silencer 5.45", "5.45x39 Ammo"], ["Silencer 5.56", "5.56x45 Ammo"], ["Radio"], ["Long Range Scope"],
	["Kevlar Vest"], ["Mountain Backpack"], ["Gorka Pants", "Gorka Jacket"],
	["FN CAL", "5.56x45 Ammo", "5.56x45 Ammo"], ["RPK", "7.62x39 Ammo", "7.62x39 Ammo"],
	["Magpul"], ["Choke"], ["MRE Ration 1", "MRE Ration 1", "MRE Ration 1"],
]

static func pool_choices(key: StringName) -> Array[PackedInt32Array]:
	var names: Array = {&"bunker_supplies": USER_SUPPLIES, &"bunker_equipment": USER_EQUIPMENT, &"bunker_special": SPECIAL}[key]
	var mapping := LootSourceData.read_mapping()
	var result: Array[PackedInt32Array] = []
	for bundle in names:
		var ids := PackedInt32Array()
		for item_name in bundle:
			var index := mapping.project_names.find(item_name)
			ids.append(mapping.project_ids[index] if index >= 0 else -1)
		result.append(ids)
	return result

static func tilemaps() -> Dictionary:
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://origin/original_docs/data.js"))
	var result := {}
	_collect_tilemaps(original.project, result)
	var walls: Array = JSON.parse_string(FileAccess.get_file_as_string("res://origin/others/文档/datajs_export/objects/object_781.json"))
	result.wall_polygons = walls[ORIGINAL_WALL_POLYGONS]
	return result

static func door_region(frame_index: int) -> Rect2:
	var original: Array = JSON.parse_string(FileAccess.get_file_as_string("res://origin/others/文档/datajs_export/objects/object_782.json"))
	var frame: Array = original[SpriteField.ANIMATIONS][0][SpriteField.FRAMES][frame_index]
	return Rect2(frame[SpriteField.X], frame[SpriteField.Y], frame[SpriteField.WIDTH], frame[SpriteField.HEIGHT])

static func _collect_tilemaps(value: Variant, result: Dictionary) -> void:
	if not value is Array:
		return
	if value.size() > InstanceField.PROPERTIES and value[InstanceField.TYPE] is float \
			and int(value[InstanceField.TYPE]) in [OriginalObject.FLOOR, OriginalObject.WALLS] and value[InstanceField.WORLD] is Array:
		var world: Array = value[InstanceField.WORLD]
		var properties: Array = value[InstanceField.PROPERTIES]
		var raw: Array = world[WorldField.TILEMAP]
		var tiles := PackedInt32Array()
		for run in str(raw[TilemapField.RUNS]).split(","):
			var pair := run.split("x")
			var count := pair[0].to_int() if pair.size() == 2 else 1
			var tile := pair[pair.size() - 1].to_int()
			for repeat in count:
				tiles.append(tile)
		result["Floor" if int(value[InstanceField.TYPE]) == OriginalObject.FLOOR else "Walls"] = {
			"stride": int(raw[TilemapField.WIDTH]), "rows": int(raw[TilemapField.HEIGHT]), "tiles": tiles,
			"width": ceili(world[WorldField.WIDTH] / properties[PropertyField.TILE_WIDTH]),
			"height": ceili(world[WorldField.HEIGHT] / properties[PropertyField.TILE_HEIGHT]),
		}
	for child in value:
		_collect_tilemaps(child, result)

static func layout(depth: int) -> Dictionary:
	var result := {"Doors": [], "Crates": [], "Boxes": [], "ZedPoints": []}
	var source := FileAccess.get_file_as_string(LootSourceData.ORIGINAL_EVENTS)
	var start := source.find('CompareParam(0, =, %d)' % depth, source.find('OnFunction("Bunker_generate")'))
	var end := source.find('CompareParam(0, =, %d)' % (depth + 1), start) if depth < 3 else source.find('CompareVar(Difficulty,', start)
	var create := RegEx.new()
	create.compile('CreateObject\\(t(\\d+), "items_on_ground", \\(HotspotX \\+ (\\d+)\\), \\(HotspotY \\+ (\\d+)\\)\\)')
	var pool := RegEx.new()
	pool.compile('t%d\\.Sprite:act.SetInstanceVar\\(iv\\[0\\], (\\d+)\\)' % OriginalObject.BOX)
	var kinds := {OriginalObject.DOOR: "Doors", OriginalObject.CRATE: "Crates", OriginalObject.BOX: "Boxes", OriginalObject.SPAWN: "ZedPoints"}
	var entry := {}
	for line in source.substr(start, end - start).split("\n"):
		var matched := create.search(line)
		if matched != null:
			entry = {"position": Vector2(matched.get_string(2).to_int(), matched.get_string(3).to_int()), "frame": 0, "locked": false}
			result[kinds[matched.get_string(1).to_int()]].append(entry)
		if line.contains('t%d.Sprite:act.SetAnimFrame(1)' % OriginalObject.DOOR):
			entry.frame = 1
		if line.contains('t%d.Sprite:act.SetBoolInstanceVar(iv[1], combo#1)' % OriginalObject.DOOR):
			entry.locked = true
		matched = pool.search(line)
		if matched != null:
			entry.pool_key = ORIGINAL_POOL_KEYS[matched.get_string(1).to_int()]
	return result
