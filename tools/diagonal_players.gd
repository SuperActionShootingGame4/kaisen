# Adds the diagonal views to every player sprite sheet in assets/players.
# Run with: godot3 --path . -s tools/diagonal_players.gd --no-window [preview.png]
#
# A sheet holds 14x14 frames: one row per pose, and the columns down, right, up, left drawn by hand.
# This script writes four more columns after them: down-right, up-right, up-left, down-left.
# Down-right joins the left half of the front view to the right half of the right view; up-right keeps
# the back of the head and turns only the body below it, where the arms and weapon show the direction. The left diagonals mirror the right ones,
# so a weapon is never held on both sides. Run it again after editing the hand-drawn columns.
extends SceneTree

const SIZE = 14
const HAND_DRAWN = 4
const FRONT_SPLIT = 7
const BACK_SPLIT = 9
# Rows of the back view kept whole in the up-right view: the head, which a seam would break up.
const HEAD_ROWS = 7
const OUTLINE = Color("#0b0c1a")


func _init():
	var args = OS.get_cmdline_args()
	var preview_path = ""
	if args.size() > 0 and args[args.size() - 1].ends_with(".png") and not args[args.size() - 1].begins_with("res://"):
		preview_path = args[args.size() - 1]
	var sheets = []
	var dir = Directory.new()
	dir.open("res://assets/players")
	dir.list_dir_begin(true)
	var name = dir.get_next()
	while name != "":
		if name.ends_with(".png"):
			sheets.append("res://assets/players/" + name)
		name = dir.get_next()
	sheets.sort()
	var results = []
	for path in sheets:
		var image = extend(path)
		image.save_png(ProjectSettings.globalize_path(path))
		results.append(image)
		print("updated ", path)
	if preview_path != "":
		save_preview(results, preview_path)
	quit()


func frame(image: Image, column: int, row: int) -> Image:
	var part = Image.new()
	part.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	part.blit_rect(image, Rect2(column * SIZE, row * SIZE, SIZE, SIZE), Vector2.ZERO)
	return part


# Columns from `from` onward come from `side`, the rest from `base`, in the rows from `top` down.
func splice(base: Image, side: Image, from: int, top: int = 0) -> Image:
	var result = base.duplicate()
	result.blit_rect(side, Rect2(from, top, SIZE - from, SIZE - top), Vector2(from, top))
	seal(result, from, top)
	return result


# Where the two halves meet, a body pixel left open to the background gets the outline color.
func seal(image: Image, seam: int, top: int) -> void:
	image.lock()
	var opaque = []
	for y in range(SIZE):
		var line = []
		for x in range(SIZE):
			line.append(image.get_pixel(x, y).a > 0.5)
		opaque.append(line)
	for y in range(top, SIZE):
		for x in [seam - 1, seam]:
			if not opaque[y][x] or image.get_pixel(x, y) == OUTLINE:
				continue
			for step in [Vector2(0, -1), Vector2(0, 1)]:
				var ny = y + int(step.y)
				if ny < 0 or ny >= SIZE or not opaque[ny][x]:
					image.set_pixel(x, y, OUTLINE)
					break
	image.unlock()


func extend(path: String) -> Image:
	var source = Image.new()
	source.load(path)
	var rows = source.get_height() / SIZE
	var sheet = Image.new()
	sheet.create(SIZE * HAND_DRAWN * 2, source.get_height(), false, Image.FORMAT_RGBA8)
	sheet.blit_rect(source, Rect2(0, 0, SIZE * HAND_DRAWN, source.get_height()), Vector2.ZERO)
	for row in range(rows):
		var front = frame(source, 0, row)
		var right = frame(source, 1, row)
		var back = frame(source, 2, row)
		var down_right = splice(front, right, FRONT_SPLIT)
		var up_right = splice(back, right, BACK_SPLIT, HEAD_ROWS)
		var up_left = up_right.duplicate()
		up_left.flip_x()
		var down_left = down_right.duplicate()
		down_left.flip_x()
		var views = [down_right, up_right, up_left, down_left]
		for i in range(views.size()):
			sheet.blit_rect(views[i], Rect2(0, 0, SIZE, SIZE), Vector2((HAND_DRAWN + i) * SIZE, row * SIZE))
	return sheet


# Every sheet side by side, enlarged, for checking the result by eye.
func save_preview(sheets: Array, path: String) -> void:
	var scale = 3
	var width = SIZE * HAND_DRAWN * 2
	var preview = Image.new()
	preview.create((width + 4) * 4 * scale, (sheets[0].get_height() + 4) * int(ceil(sheets.size() / 4.0)) * scale, false, Image.FORMAT_RGBA8)
	preview.fill(Color("#3a3a4e"))
	for i in range(sheets.size()):
		var big = sheets[i].duplicate()
		big.resize(big.get_width() * scale, big.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var at = Vector2((i % 4) * (width + 4), int(i / 4) * (sheets[0].get_height() + 4)) * scale
		preview.blend_rect(big, Rect2(Vector2.ZERO, big.get_size()), at)
	preview.save_png(path)
