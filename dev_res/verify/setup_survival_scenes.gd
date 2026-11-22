extends SceneTree

const Source = preload("res://dev_res/verify/loot_source_data.gd")
const EXISTING_SCENES := ["res://world.tscn", "res://character/player/player.tscn", "res://environment/building/building.tscn"]
const NEW_NODE_NAMES := ["DayNightModulate", "Atmosphere", "TimeUI", "HeatProbe", "Shape", "HeatSource"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var fire := Node2D.new()
	fire.name = "TestHeat"
	var sprite := Sprite2D.new()
	sprite.name = "Fire"
	sprite.texture = load("res://asset/images/item/campfire_kit_deployed.png")
	fire.add_child(sprite)
	sprite.owner = fire
	var source := HeatSource.new()
	source.name = "HeatSource"
	source.heat_value = 15.0
	source.kind = HeatSource.Kind.CAMPFIRE
	source.provides_light = true
	fire.add_child(source)
	source.owner = fire
	var collision := CollisionShape2D.new()
	collision.name = "WarmthRange"
	var shape := CircleShape2D.new()
	shape.radius = 100.0
	collision.shape = shape
	source.add_child(collision)
	collision.owner = fire
	var scene := PackedScene.new()
	var errors := int(scene.pack(fire) != OK)
	errors += int(Source.save_generated(scene,"res://test/heat_source_test.tscn") != OK)
	fire.free()
	var holder := Node.new()
	for index in range(256):
		var child := Node.new()
		holder.add_child(child)
		child.owner = holder
	var identity_scene := PackedScene.new()
	identity_scene.pack(holder)
	var temporary := "res://dev_res/verify/out/survival_node_ids.tscn"
	ResourceSaver.save(identity_scene,temporary)
	holder.free()
	var ids: Array[String] = []
	for match in Source._regex("unique_id=([0-9]+)").search_all(FileAccess.get_file_as_string(temporary)):
		ids.append(match.get_string(1))
	if ids.size() < NEW_NODE_NAMES.size():
		push_error("引擎生成的节点身份不足")
		quit(1)
		return
	for path in EXISTING_SCENES:
		var text := FileAccess.get_file_as_string(path).replace("\r\n","\n")
		for match in Source._regex("(?m)^\\[node [^\\n]+\\]$").search_all(text):
			var header := match.get_string()
			var node_name := Source._regex("name=\"([^\"]+)\"").search(header).get_string(1)
			if node_name in NEW_NODE_NAMES and not "unique_id=" in header and "type=" in header:
				text = text.replace(header,header.trim_suffix("]") + " unique_id=%s]" % ids.pop_back())
		for match in Source._regex("(?m)^\\[ext_resource type=\"Script\" path=\"([^\"]+)\" id=\"([^\"]+)\"\\]$").search_all(text):
			var uid := ResourceUID.id_to_text(ResourceLoader.get_resource_uid(match.get_string(1)))
			text = text.replace(match.get_string(),"[ext_resource type=\"Script\" uid=\"%s\" path=\"%s\" id=\"%s\"]" % [uid,match.get_string(1),match.get_string(2)])
		FileAccess.open(path,FileAccess.WRITE).store_string(text)
	print("SURVIVAL_SCENES=4 ERRORS=%d" % errors)
	quit(int(errors > 0))
