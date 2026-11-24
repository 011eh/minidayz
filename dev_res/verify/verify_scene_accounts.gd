extends "res://dev_res/verify/verify_scenes.gd"

func _run() -> void:
	var account_path := OS.get_environment("VERIFY_SCENE_ACCOUNT")
	var roster := root.get_node("CharacterRoster")
	roster.bind_stats(null)
	if account_path.is_empty() or roster.load_profile(account_path) != OK:
		_error("无法加载独立场景账号夹具。")
		_finish()
		return
	print("DEFAULT_ACCOUNT_PATH=%s" % ProjectSettings.globalize_path(roster.PROFILE_PATH))
	await super._run()
