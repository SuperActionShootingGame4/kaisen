extends SceneTree

# The loading screen makes every sprite, then opens the game with them.
const Catalog = preload("res://scripts/catalog.gd")


func _init() -> void:
	call_deferred("run")


func run() -> void:
	assert(ProjectSettings.get_setting("application/run/main_scene") == "res://scripts/loading.tscn")
	var loading = load("res://scripts/loading.tscn").instance()
	root.add_child(loading)
	var art = loading.art
	var left = art.sprites_left()
	assert(left == Catalog.CHARACTERS.size() + Catalog.Book.DATA.size())
	var steps = 0
	while is_instance_valid(loading) and not loading.is_queued_for_deletion():
		assert(art.sprites_left() <= left)
		if art.sprites_left() < left:
			steps += 1
		left = art.sprites_left()
		yield(self, "idle_frame")
	assert(left == 0 and steps > 5)
	assert(current_scene.filename == "res://main.tscn" and current_scene.art == art)
	assert(art.player_sprites.size() == Catalog.CHARACTERS.size())
	for kind in Catalog.Book.DATA:
		assert(art.enemy_sprites.has(kind))
	yield(self, "idle_frame")
	print("Loading OK")
	quit()
