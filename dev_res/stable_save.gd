extends RefCounted

## ResourceSaver run from a -s script omits UIDs. Saves keep the file's previous UID (or create one)
## and write the UIDs of external references, so regenerated files only change when content does.

static func save(resource: Resource, path: String) -> Error:
	var uid := _previous_uid(path)
	var error := ResourceSaver.save(resource, path)
	if error != OK:
		return error
	error = ResourceSaver.set_uid(path, uid)
	if error != OK:
		return error
	var pattern := RegEx.create_from_string('\\[ext_resource type="([^"]+)"(?: uid="[^"]+")? path="([^"]+)" id="([^"]+)"\\]')
	var text := FileAccess.get_file_as_string(path)
	for match in pattern.search_all(text):
		var reference_uid := ResourceLoader.get_resource_uid(match.get_string(2))
		var uid_text := ' uid="%s"' % ResourceUID.id_to_text(reference_uid) if reference_uid != ResourceUID.INVALID_ID else ""
		text = text.replace(match.get_string(), '[ext_resource type="%s"%s path="%s" id="%s"]' % [
			match.get_string(1), uid_text, match.get_string(2), match.get_string(3)])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	return OK

static func _previous_uid(path: String) -> int:
	if FileAccess.file_exists(path):
		var found := RegEx.create_from_string('uid="([^"]+)"').search(FileAccess.get_file_as_string(path).get_slice("\n", 0))
		if found != null:
			return ResourceUID.text_to_id(found.get_string(1))
	return ResourceUID.create_id()
