extends SceneTree

const OUTPUT := "res://dev_res/verify/out/building_node_ids.tscn"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var holder := Node.new()
	for index in 1500:
		var child := Node.new()
		holder.add_child(child)
		child.owner = holder
	var packed := PackedScene.new()
	packed.pack(holder)
	DirAccess.make_dir_recursive_absolute(OUTPUT.get_base_dir())
	ResourceSaver.save(packed, OUTPUT)
	holder.free()
	var pattern := RegEx.new()
	pattern.compile("unique_id=([0-9]+)")
	var ids: Array[String] = []
	for match in pattern.search_all(FileAccess.get_file_as_string(OUTPUT)):
		ids.append(match.get_string(1))
	var assigned := 0
	pattern.compile("(?m)^\\[node [^\\n]+\\]$")
	for file in DirAccess.get_files_at("res://environment/building"):
		if not file.ends_with(".tscn"):
			continue
		var path := "res://environment/building/" + file
		var text := FileAccess.get_file_as_string(path)
		for match in pattern.search_all(text):
			var header := match.get_string()
			if not "unique_id=" in header and ("parent=\"InteriorZone\"" in header \
				or "parent=\"HeatSource\"" in header or "parent=\"RoofZone\"" in header):
				if ids.is_empty():
					quit(1)
					return
				text = text.replace(header, header.trim_suffix("]") + " unique_id=%s]" % ids.pop_back())
				assigned += 1
		var origin_path := "res://environment/components/origin_region.gd"
		text = text.replace("[ext_resource type=\"Script\" path=\"" + origin_path + "\"", \
			"[ext_resource type=\"Script\" uid=\"" + ResourceUID.path_to_uid(origin_path) + "\" path=\"" + origin_path + "\"")
		FileAccess.open(path, FileAccess.WRITE).store_string(text)
	print("BUILDING_NODE_IDS_ASSIGNED=%d" % assigned)
	quit(0)
