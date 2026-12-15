# Makes the player sheets that are drawn from another character's sheet.
# Run with: godot3 --path . -s tools/make_characters.gd --no-window
# then:     godot3 --path . -s tools/diagonal_players.gd --no-window
#
# Each recipe takes the four hand-drawn columns (down, right, up, left) of a base sheet, swaps its
# colors, and paints marks such as a visor or an apron. A mark names rows and columns of the idle frame;
# in the other poses it follows the head, which may sit a pixel or two off. Marks never paint the
# background, nor the outline unless they say so. Run it again after editing a base sheet or a recipe.
extends SceneTree

const SIZE = 14
const HAND_DRAWN = 4
const OUTLINE = "0b0c1a"

# cols: the hand-drawn columns a mark applies to (0 down, 1 right, 2 up, 3 left).
# only: the colors, after the swap, that the mark may cover; any body color when left out.
# outline: true lets the mark cover outline pixels too, such as the eyes.
# A base named "bases/x" is read from tools/bases, which keeps the old art of a character whose own
# sheet this tool replaces.
# idle: new art for the idle frame of each column, one letter a pixel, named in letters. In every pose a
# pixel that shows the base's idle head or body, shifted as the pose shifts it, takes the new art from the
# same spot; anything else, such as a blade or a raised arm, keeps the base pixel with its colors swapped.
const RECIPES = {
	# A red ninja drawn anew over the old ninja's motion: see "idle" below.
	"ninja": {"base": "bases/ninja", "colors": {
			"201c41": "5a0a16", "443c78": "5a0a16", "7e66bf": "b3182b", "8478d6": "e8453c",
			"ec3753": "e8453c", "39405c": "1a1016", "ce805c": "1a1016", "ffd198": "1a1016"},
		"letters": {"a": "0b0c1a", "r": "b3182b", "R": "5a0a16", "l": "e8453c", "k": "1a1016",
			"o": "f2c14e", "y": "ff7a2e", "m": "9aa0ad", "M": "5c6170"},
		"idle": [
			[
				"...arrrrrra...",
				"..arllllrrra..",
				"..arlrrrrrRa..",
				".akkkkookkkka.",
				".aRayykkyyaRa.",
				".aRammmmmmma..",
				".aRRMMMMMRa...",
				"allRRllllRRa..",
				"alrrkkkokrrra.",
				".arrRrrRRrrra.",
				".arkRraarrrka.",
				".akkRRRRRRkka.",
				"..aaRkkaRkka..",
				"...aaaaaaaaa.."],
			[
				"...arrrrrra...",
				"..arllllrrra..",
				"..arlrrrrrRa..",
				".akkkkkkkoka..",
				".aRrrrryyaaa..",
				".aRrrrrmmma...",
				".aRRrrrMMRa...",
				"allRRRRllRRa..",
				"allakkkokra...",
				".aaaRrrRrra...",
				"...arrkarkRa..",
				"...aRkkRkkRa..",
				"...aakkRakkRa.",
				"...aaaaaaaaaa."],
			[
				"...arrrrrra...",
				"..arllllrrra..",
				"..arlrrrrrRa..",
				".akkkkkkkkkka.",
				".arrrrkkrrrRa.",
				".arrrkrkraaa..",
				".aRRRRRRRRa...",
				"allRRllRRRRa..",
				"alrrrrrrrrrra.",
				".akkkkkkkkkka.",
				".akrrrrrrrrka.",
				".akRrrrrrrRka.",
				"..aaRkkaRkka..",
				"...aaaaaaaaa.."],
			[
				"...arrrrrra...",
				"..arrrllllra..",
				"..aRrrrrrlra..",
				".akokkkkkkkka.",
				".aaayyrrrrrRa.",
				"..ammmrrrrrRa.",
				"...aRMMrrrRRa.",
				"..aRRllRRRRlla",
				"...akokkkkalla",
				"...arrRrrRaaa.",
				"..aRkrakrra...",
				"..aRkkRkkRa...",
				".aRkkaRkkaa...",
				".aaaaaaaaaa..."]]},
	"security": {"base": "police", "colors": {
			"354c8b": "3d4450", "4274c8": "8b96a3", "162443": "1c1f26", "ffcb42": "d9dde2"},
		"marks": [
			# A reflective band across the chest.
			{"cols": [0, 2], "y": 9, "x": [2, 11], "color": "d6ff3a", "only": ["8b96a3", "3d4450"]},
			{"cols": [1, 3], "y": 9, "x": [3, 10], "color": "d6ff3a", "only": ["8b96a3", "3d4450"]}]},
	"concafe": {"base": "schoolgirl", "colors": {
			"392338": "ff7eb6", "67405a": "ffc2dd", "34468a": "2a2230", "ec3753": "ff4f9a"},
		"marks": [
			# A white frilled headdress over the pink hair.
			{"cols": [0, 1, 2, 3], "y": 1, "x": [2, 11], "color": "fffaf0", "only": ["ff7eb6", "ffc2dd"]},
			{"cols": [0], "y": 0, "x": [4, 9], "color": "fffaf0", "only": ["ff7eb6", "ffc2dd"]},
			# The apron over the black dress.
			{"cols": [0], "y": 9, "x": [4, 9], "color": "fffaf0", "only": ["2a2230"]},
			{"cols": [0], "y": 10, "x": [4, 9], "color": "fffaf0", "only": ["2a2230"]},
			{"cols": [1], "y": 9, "x": [6, 9], "color": "fffaf0", "only": ["2a2230"]},
			{"cols": [1], "y": 10, "x": [6, 9], "color": "fffaf0", "only": ["2a2230"]}]},
	"netrunner": {"base": "punk", "colors": {
			"ff2473": "36e2ff", "681c53": "1d1830", "30253b": "2b2140", "84f8ff": "36e2ff"},
		"marks": [
			# A glowing visor across the eyes, and its strap behind the head.
			{"cols": [0], "y": 5, "x": [3, 10], "color": "ff3df0", "outline": true},
			{"cols": [1], "y": 5, "x": [7, 10], "color": "ff3df0", "outline": true},
			{"cols": [1], "y": 5, "x": [2, 6], "color": "5a5a6e"},
			{"cols": [2, 3], "y": 5, "x": [2, 11], "color": "5a5a6e"}]},
	"p3_mechanic": {"base": "otaku", "colors": {
			"e34c3f": "6f7a3a", "eab537": "c0c4c8", "ec3753": "6f7a3a"},
		"marks": [
			# Work goggles pushed up on the forehead: a strap with two cyan lenses in front.
			{"cols": [0, 1, 2, 3], "y": 2, "x": [2, 11], "color": "5a5a6e"},
			{"cols": [0], "y": 2, "x": [4, 5], "color": "58e0ff"},
			{"cols": [0], "y": 2, "x": [8, 9], "color": "58e0ff"},
			{"cols": [1], "y": 2, "x": [9, 10], "color": "58e0ff"}]},
}


func _init():
	for name in RECIPES:
		var path = "res://assets/players/%s.png" % name
		make(RECIPES[name]).save_png(ProjectSettings.globalize_path(path))
		print("made ", path)
	quit()


func frame(image: Image, column: int, row: int) -> Image:
	var part = Image.new()
	part.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	part.blit_rect(image, Rect2(column * SIZE, row * SIZE, SIZE, SIZE), Vector2.ZERO)
	part.lock()
	return part


func key(image: Image, x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
		return ""
	var color = image.get_pixel(x, y)
	return "" if color.a < 0.5 else color.to_html(false)


# How far the head (rows 0 to 6) or the body (rows 7 to 13) of a pose sits from the idle frame.
func head_offset(idle: Image, pose: Image, top := 0, bottom := 7) -> Vector2:
	var best = Vector2.ZERO
	var best_score = -1
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var score = 0
			for y in range(top, bottom):
				for x in range(SIZE):
					var color = key(idle, x, y)
					if color != "" and color == key(pose, x + dx, y + dy):
						score += 1
			if score > best_score or (score == best_score and Vector2(dx, dy).length() < best.length()):
				best_score = score
				best = Vector2(dx, dy)
	return best


func make(recipe: Dictionary) -> Image:
	var base = Image.new()
	if recipe.base.begins_with("bases/"):
		base.load("res://tools/%s.png" % recipe.base)
	else:
		base.load("res://assets/players/%s.png" % recipe.base)
	base.convert(Image.FORMAT_RGBA8)
	var rows = base.get_height() / SIZE
	var sheet = Image.new()
	sheet.create(SIZE * HAND_DRAWN, base.get_height(), false, Image.FORMAT_RGBA8)
	for column in range(HAND_DRAWN):
		var idle = frame(base, column, 0)
		for row in range(rows):
			var pose = frame(base, column, row)
			var offset = head_offset(idle, pose)
			var result = pose.duplicate()
			result.lock()
			if recipe.has("idle"):
				redraw(result, idle, pose, recipe, column, offset, head_offset(idle, pose, 7, SIZE))
				result.unlock()
				sheet.blit_rect(result, Rect2(0, 0, SIZE, SIZE), Vector2(column * SIZE, row * SIZE))
				continue
			for y in range(SIZE):
				for x in range(SIZE):
					var color = key(pose, x, y)
					if recipe.colors.has(color):
						result.set_pixel(x, y, Color(recipe.colors[color]))
			for mark in recipe.marks:
				if not column in mark.cols:
					continue
				var y = mark.y + int(offset.y)
				for x0 in range(mark.x[0], mark.x[1] + 1):
					var x = x0 + int(offset.x)
					var color = key(result, x, y)
					if color == "" or (color == OUTLINE and not mark.get("outline", false)) or (mark.has("only") and not color in mark.only):
						continue
					result.set_pixel(x, y, Color(mark.color))
			result.unlock()
			sheet.blit_rect(result, Rect2(0, 0, SIZE, SIZE), Vector2(column * SIZE, row * SIZE))
	return sheet


# Paints the recipe's new idle art over one pose, following the head and the body of the base.
func redraw(result: Image, idle: Image, pose: Image, recipe: Dictionary, column: int, head: Vector2,
		body: Vector2) -> void:
	var art = recipe.idle[column]
	for y in range(SIZE):
		for x in range(SIZE):
			var color = key(pose, x, y)
			var source = null
			for part in [[head, 0, 7], [body, 7, SIZE]]:
				var from = Vector2(x, y) - part[0]
				if from.y >= part[1] and from.y < part[2] and key(idle, int(from.x), int(from.y)) == color:
					source = from
					break
			if source == null and recipe.colors.has(color):
				result.set_pixel(x, y, Color(recipe.colors[color]))
			elif source != null and from_inside(source):
				var letter = art[int(source.y)][int(source.x)]
				result.set_pixel(x, y, Color(0, 0, 0, 0) if letter == "." else Color(recipe.letters[letter]))


func from_inside(at: Vector2) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < SIZE and at.y < SIZE
