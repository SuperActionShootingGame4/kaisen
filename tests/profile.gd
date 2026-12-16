extends SceneTree

const Store = preload("res://scripts/profile_store.gd")


func _init():
	var path = "user://profile_test_%d.cfg" % OS.get_process_id()
	assert(Store.read_profile(path).empty())
	Store.write_profile("テスト", true, 2, path)
	var saved = ConfigFile.new()
	assert(saved.load(path) == OK)
	assert(saved.get_value("player", "character") == Store.Catalog.CHARACTERS[2][1])
	assert(saved.get_value("display", "monochrome"))
	var profile = Store.read_profile(path)
	assert(profile.nickname == "テスト" and profile.character == 2 and profile.monochrome)
	saved.set_value("player", "name", 123)
	assert(saved.save(path) == OK)
	assert(not Store.read_profile(path).has("nickname"))
	Store.write_profile("", false, -1, path)
	assert(Store.read_profile(path).character == -1)
	assert(Directory.new().remove(path) == OK)
	print("Profile OK")
	quit()
