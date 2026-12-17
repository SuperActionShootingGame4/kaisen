extends SceneTree

const Art = preload("res://scripts/pixel_art.gd")
const ThemeData = preload("res://scripts/ui_theme.gd")
const Pixels = preload("res://scripts/player_pixels.gd")
const Catalog = preload("res://scripts/catalog.gd")


func check_views(views, palette, check_edges = false):
	assert(views.size() == Art.EnemyModel.VIEW_ORDER.size())
	for rows in views:
		assert(rows.size() == 46)
		var filled = false
		for y in range(rows.size()):
			var row = rows[y]
			assert(row.length() == 46)
			for x in range(row.length()):
				var key = row[x]
				if check_edges and (x == 0 or y == 0 or x == 45 or y == 45):
					assert(key == "." or key == "k")
				if key != ".":
					assert(key == "k" or palette.has(key))
					filled = true
		assert(filled)


func _init():
	assert(ThemeData.ACTOR_SIZE == Vector2(46, 46))
	# The players are drawn on a grid of big pixels, doubled to the native size.
	assert(Pixels.GRID * Pixels.PIXEL == ThemeData.ACTOR_SIZE.x)
	for character in Catalog.CHARACTERS:
		assert(Pixels.JOBS.has(character[0]))
		var sprite = Art.PlayerSprites.SPRITES[character[1]]
		assert(sprite.frames.size() == Pixels.POSES.size())
		for views in sprite.frames:
			check_views(views, sprite.palette, true)
	for sprite in Art.EnemyArt.Sprites.SPRITES.values():
		check_views(sprite.views, sprite.palette)
	print("Native 46x46 character frames OK")
	quit()
