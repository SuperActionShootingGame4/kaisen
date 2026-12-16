extends Reference

const Catalog = preload("res://scripts/catalog.gd")
const PROFILE_PATH = "user://player.cfg"


static func read_profile(path: String = PROFILE_PATH) -> Dictionary:
	var profile = ConfigFile.new()
	if profile.load(path) != OK:
		return {}
	var key = profile.get_value("player", "character", "")
	var character = -1
	for id in range(Catalog.CHARACTERS.size()):
		if typeof(key) == TYPE_STRING and Catalog.CHARACTERS[id][1] == key:
			character = id
			break
	var result = {"character": character,
		"monochrome": profile.get_value("display", "monochrome", false) == true}
	var nickname = profile.get_value("player", "name", "")
	if typeof(nickname) == TYPE_STRING:
		result.nickname = nickname
	return result


static func write_profile(nickname: String, monochrome: bool, character: int, path: String = PROFILE_PATH) -> void:
	var profile = ConfigFile.new()
	profile.set_value("player", "name", nickname)
	profile.set_value("display", "monochrome", monochrome)
	if character >= 0:
		profile.set_value("player", "character", Catalog.CHARACTERS[character][1])
	if profile.save(path) != OK:
		push_warning("プレイヤー設定を保存できませんでした")
