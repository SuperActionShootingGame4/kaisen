extends Reference

const Book = preload("res://scripts/bestiary.gd")
const Sprites = preload("res://scripts/enemy_sprites.gd")
const Pixels = preload("res://scripts/enemy_pixels.gd")
const PALETTES = [
	["#5a2547","#cc405d","#ff9980","#ffcb51","#64faff"],
	["#172e59","#337ac5","#89eaff","#ffd272","#ff574b"],
	["#433269","#8f58da","#e7a0ff","#50e8eb","#fffa6c"],
	["#194952","#219687","#93ffd1","#ffb359","#ff4764"],
	["#763742","#e97936","#ffdc85","#f6efc1","#83faff"],
	["#353855","#767698","#d4e2ff","#e34a60","#fffa82"],
	["#15415b","#28b9c9","#affffd","#735afa","#ff7582"],
	["#54332d","#bea657","#fff4ab","#f0574c","#a7ffff"],
	["#44315d","#d54ca5","#ffa4ed","#7cf4da","#ffeb7a"],
	["#28464c","#79ad4f","#d5ff87","#e0f5fc","#ff515b"],
	["#3b2746","#704163","#e28479","#eec88c","#79fff5"],
	["#263052","#555482","#92aedf","#e4be54","#ff4458"]
]


# Front-facing bestiary art. Each primitive paints both halves directly on
# the final grid. Coordinates are inclusive, measured from the top left.
const SIZE = preload("res://scripts/enemy_model.gd").SIZE
# The palette keys that "colors" may override besides "b", the trim: shadow, body, highlight, unused, eyes.
const SHAPE_COLORS = ["d", "a", "h", "", "e"]
const PEOPLE = ["punk", "hood", "ninja", "guard", "gun", "mask", "suit", "lady",
	"fist", "bot", "samurai", "king", "queen", "rider"]

class Painter:
	var pixels = []

	func _init():
		for y in range(SIZE):
			var row = []
			for x in range(SIZE):
				row.append(".")
			pixels.append(row)

	func span(x1, x2, y, key):
		if y < 0 or y >= SIZE:
			return
		var row = pixels[y]
		for x in range(max(0, x1), min(SIZE, x2 + 1)):
			row[x] = key
			row[SIZE - 1 - x] = key

	func box(x1, y1, x2, y2, key):
		for y in range(y1, y2 + 1):
			span(x1, x2, y, key)

	func oval(x, y, rx, ry, key):
		for dy in range(-ry, ry + 1):
			var dx = round(rx * sqrt(1.0 - pow(dy / (ry + 0.25), 2)))
			span(x - dx, x + dx, y + dy, key)

	# Tapered diagonal strokes for horns, wings, claws and coat tails.
	func stroke(x, y, end_x, end_y, r, tip, key):
		var steps = max(abs(end_x - x), abs(end_y - y))
		for i in range(steps + 1):
			var t = float(i) / steps
			var cx = round(lerp(x, end_x, t))
			var cy = round(lerp(y, end_y, t))
			var radius = round(lerp(r, tip, t))
			box(cx - radius, cy - radius, cx + radius, cy + radius, key)

	func lens(x, y, r):
		oval(x, y, r + 1, r + 1, "k")
		oval(x, y, r, r, "e")
		span(x - 1, x, y - 1, "w")

	func human(shape, id):
		var royal = shape in ["king", "queen", "samurai"]
		if royal or shape in ["lady", "hood"]:
			stroke(16, 21, 7, 40, 3, 1, "b")
			stroke(17, 21, 11, 39, 3, 3, "d")
		box(16, 31, 21, 42, "d")
		box(14, 40, 21, 43, "a")
		span(15, 19, 40, "h")
		oval(22, 26, 7, 9, "a")
		box(16, 30, 22, 32, "k")
		box(21, 30, 22, 32, "b")
		stroke(16, 20, 22, 26, 1, 0, "b")
		stroke(13, 22, 11, 31, 2, 2, "d")
		oval(13, 22, 4, 3, "a")
		span(11, 15, 21, "h")
		oval(11, 32, 2, 3, "b")
		if shape in ["fist", "guard", "gun", "bot"]:
			oval(9, 29, 5, 6, "a")
			box(5, 26, 13, 28, "b")
			if shape == "gun":
				lens(9, 29, 3)
		if shape in ["queen", "ninja", "lady"]:
			stroke(16, 12, 9, 24, 3, 0, "b")
		oval(22, 13, 8, 8, "d")
		oval(22, 12, 7, 7, "a")
		oval(22, 15, 6, 4, "k")
		span(18, 20, 15, "e")
		span(19, 20, 16, "e")
		span(18, 18, 15, "w")
		if shape in ["suit", "rider", "guard"]:
			box(15, 12, 22, 15, "b")
			span(16, 22, 14, "e")
		if shape == "mask":
			oval(22, 18, 3, 3, "b")
			box(21, 17, 21, 19, "d")
		if shape == "bot":
			stroke(14, 14, 11, 6, 1, 0, "b")
			lens(11, 6, 1)
		if shape == "punk":
			stroke(21, 10, 22, 1, 3, 0, "b")
		if shape == "hood":
			stroke(14, 12, 22, 4, 2, 2, "h")
		if shape == "ninja":
			stroke(21, 21, 3, 16, 2, 0, "b")
		if royal:
			stroke(18, 10, 8 if shape == "samurai" else 14, 2, 2, 0, "b")
			box(16, 8, 22, 9, "b")
			lens(22, 8, 1)
		if shape == "rider":
			oval(22, 35, 10, 6, "d")
			box(19, 35, 22, 44, "k")
			lens(22, 33, 3)
		span(17, 18 + id % 4, 28, "h")

	func wings(shape):
		for i in range(3):
			var x = 1 + i * 2
			var y = 3 + i * 11
			stroke(15, 23 + i * 3, x, y, 3, 0, "d")
			stroke(14, 21 + i * 3, x, y, 2, 0, "b" if i == 0 else "a")
			stroke(13, 21 + i * 3, x + 1, y, 0, 0, "h")
		if shape in ["angel", "god"]:
			oval(22, 5, 10, 3, "b")
			oval(22, 5, 8, 2, ".")

	func beast(shape):
		if shape in ["dragon", "bird", "angel", "god", "demon"]:
			wings(shape)
		if shape in ["mutant", "demon", "dragon"]:
			stroke(14, 22, 6, 35, 4, 1, "a")
			stroke(10, 32, 11, 37, 1, 0, "b")
		oval(22, 29, 9, 9, "d")
		oval(22, 29, 6, 8, "a")
		stroke(15, 34, 12, 40, 3, 1, "a")
		span(11, 16, 40, "h")
		if shape in ["rat", "frog"]:
			oval(13, 15, 5, 5, "a")
			oval(13, 15, 3, 3, "b")
		else:
			stroke(16, 15, 10, 5 if shape != "dog" else 22, 4, 0, "b")
		oval(22, 20, 10, 8, "a")
		stroke(13, 16, 20, 20, 1, 1, "d")
		lens(17, 21, 2)
		if shape in ["angel", "god", "mutant"]:
			lens(22, 14, 2)
			stroke(16, 29, 22, 35, 1, 0, "b")
		elif shape == "bird":
			stroke(22, 23, 22, 29, 2, 0, "b")
		else:
			oval(22, 26, 5, 3, "b")
			span(21, 22, 24, "k")
			stroke(19, 27, 19, 30, 1, 0, "w")
			if shape in ["cat", "rat"]:
				for y in [24, 27]:
					stroke(16, 26, 5, y, 0, 0, "h")

	func machine(shape):
		if shape in ["tank", "dozer", "cart"]:
			box(3, 24, 12, 39, "k")
			for y in range(25, 40, 3):
				span(4, 11, y, "a")
			box(9, 20, 22, 36, "d")
			box(12, 29, 22, 33, "b")
			if shape == "dozer":
				box(2, 32, 22, 40, "a")
				for x in range(4, 22, 5):
					stroke(x, 39, x + 3, 33, 1, 0, "b")
		elif shape in ["jet", "drone", "heli"]:
			stroke(16, 21, 2, 30 if shape == "jet" else 19, 4, 1, "a")
			oval(6, 21, 4, 5, "d")
			lens(6, 22, 2)
			if shape == "heli":
				box(21, 8, 22, 16, "d")
				box(2, 7, 22, 8, "b")
		elif shape == "disc":
			oval(22, 27, 20, 9, "d")
			oval(22, 23, 20, 8, "a")
			span(7, 22, 30, "b")
			lens(22, 30, 2)
			return
		else:
			box(12, 18, 22, 38, "d")
			box(10, 35, 22, 39, "a")
			for y in range(27, 35, 3):
				span(14, 20, y, "b")
			if shape in ["golem", "shield", "turret", "wall"]:
				box(4, 17, 12, 33, "a")
				box(5, 19, 10, 21, "b")
				lens(8, 26, 2)
			if shape == "tower":
				box(14, 5, 15, 21, "b")
				lens(14, 5, 1)
		var wide = shape in ["screen", "box", "mimic", "wall"]
		if wide:
			box(7, 10, 22, 27, "a")
			box(9, 13, 22, 24, "k")
		else:
			oval(22, 19, 11, 8, "a")
			oval(22, 20, 9, 5, "k")
		span(14, 20, 13, "h")
		lens(17, 20, 2)
		if shape == "mimic":
			for x in range(10, 23, 4):
				stroke(x, 24, x, 21, 1, 0, "w")
		if shape in ["tank", "turret"]:
			box(20, 21, 22, 30, "a")
			lens(22, 30, 2)
		if shape == "shield":
			stroke(19, 28, 22, 43, 5, 0, "b")
			lens(22, 31, 3)

	func other(shape):
		match shape:
			"eye", "orb":
				oval(22, 23, 19, 18, "b")
				oval(22, 23, 17, 16, ".")
				oval(22, 23, 14, 10 if shape == "eye" else 14, "a")
				lens(22, 23, 8)
				oval(22, 23, 2, 6, "k")
				oval(17, 19, 1, 1, "w")
			"crystal":
				stroke(22, 21, 22, 3, 7, 0, "h")
				stroke(22, 21, 22, 42, 7, 0, "d")
				stroke(22, 24, 22, 8, 3, 0, "b")
				lens(22, 22, 3)
			"swarm":
				for p in [[9, 12], [21, 20], [6, 26], [15, 35]]:
					oval(p[0], p[1], 5, 4, "a")
					lens(p[0], p[1], 2)
			"bug", "plant":
				for i in range(3):
					var y = 12 + i * 9
					stroke(17, 23, 6, y, 2, 1, "b")
					stroke(6, y, 3, y + 8, 1, 0, "a")
					if shape == "plant":
						oval(7, y, 4, 3, "a")
				oval(22, 26, 8, 12, "d")
				stroke(19, 16, 12, 4, 1, 0, "b")
				oval(22, 17, 9, 7, "a")
				lens(17, 18, 2)
				for y in range(26, 36, 4):
					span(17, 22, y, "b")
			"worm", "jelly", "slime", "ghost":
				if shape == "worm":
					for i in range(5):
						oval(22, 37 - i * 4, 15 - i * 2, 4, "d")
						span(10 + i * 2, 22, 35 - i * 4, "a")
				elif shape == "slime":
					oval(22, 33, 19, 6, "a")
					oval(22, 27, 14, 9, "a")
				else:
					for x in [10, 15, 20]:
						stroke(x, 22, x - 4, 32, 2, 1, "d")
						stroke(x - 4, 32, x, 40 - x % 4, 1, 0, "b")
				var y = 23 if shape == "slime" else 17
				oval(22, y, 15 if shape == "jelly" else 10, 10, "a")
				span(16, 20, y - 6, "h")
				lens(18, y + 1, 2)
				if shape == "ghost":
					oval(22, y + 6, 2, 3, "k")
			_:
				assert(false)

	# Signatures for bosses sharing a body with ordinary enemies.
	func regalia(id):
		match id:
			50, 175, 250:
				if id == 50:
					box(3, 23, 11, 32, "b")
					stroke(7, 32, 7, 38, 4, 0, "b")
					lens(7, 28, 2)
				elif id == 175:
					box(3, 16, 8, 30, "d")
					for y in range(18, 29, 3):
						span(4, 7, y, "e")
					oval(8, 33, 6, 5, "a")
					lens(8, 33, 3)
				else:
					for y in [19, 27, 35]:
						stroke(3, y, 8, y - 4, 0, 0, "b")
						lens(4, y, 1)
					box(21, 23, 22, 30, "e")
			75, 150:
				if id == 75:
					stroke(9, 34, 3, 24, 2, 1, "a")
					stroke(3, 24, 7, 19, 1, 2, "a")
					lens(7, 19, 1)
					span(8, 10, 21, "e")
				else:
					for y in [18, 24, 30]:
						stroke(12, 30, 1, y, 2, 0, "b")
						stroke(11, 30, 3, y, 0, 0, "h")
			100:
				stroke(14, 12, 3, 3, 2, 0, "b")
				for y in [21, 25, 29]:
					box(4, y, 13, y + 2, "a")
					span(4, 13, y, "b")
			125:
				for y in [24, 32, 40]:
					oval(6, y, 3, 4, "b")
					lens(6, y, 1)
			180:
				box(3, 10, 10, 24, "d")
				lens(7, 18, 3)
				for y in [26, 30, 34]:
					span(4, 10, y, "b")
			200:
				for y in [12, 23, 34]:
					box(1, y - 1, 8, y + 1, "b")
					lens(6, y, 2)
			215:
				stroke(12, 17, 3, 2, 2, 0, "e")
				stroke(18, 31, 12, 43, 2, 0, "b")
				lens(22, 34, 2)
			240:
				stroke(15, 26, 4, 41, 2, 0, "w")
				stroke(22, 32, 22, 44, 3, 0, "b")
			255:
				for y in [19, 28, 37]:
					lens(5, y, 2)
				stroke(13, 35, 22, 43, 2, 0, "b")
				lens(22, 34, 3)

	func draw(shape, id, boss):
		if shape in PEOPLE:
			human(shape, id)
		elif shape in ["mutant", "demon", "dragon", "angel", "god", "bird", "rat", "cat", "dog", "frog"]:
			beast(shape)
		elif shape in ["tank", "dozer", "cart", "drone", "heli", "jet", "tower", "shield",
				"golem", "turret", "wall", "disc", "box", "screen", "mimic"]:
			machine(shape)
		else:
			other(shape)
		if boss:
			regalia(id)
			# Floating gilt crest and side jewels, clear of the face.
			stroke(16, 5, 10, 1, 1, 0, "b")
			stroke(16, 5, 22, 2, 1, 0, "b")
			lens(22, 3, 1)
			lens(5, 12, 2)
		var lines = []
		for y in range(SIZE):
			var line = ""
			for x in range(SIZE):
				var key = pixels[y][x]
				if key == "a" and (min(x, SIZE - 1 - x) + y * (1 + id % 3) + id) % 17 == 0:
					key = "b"
				line += key
			lines.append(line)
		return lines


static func spec(id: int) -> Dictionary:
	var sprite = finished_sprite(id)
	if not sprite.empty():
		return {"rows": sprite.views[0], "palette": sprite.palette}
	return shape_spec(Book.info(id))


# The finished picture of an enemy with a rendered design or hand-drawn pixels: {"palette", "views"}.
# Empty for one that is drawn from its shape.
static func finished_sprite(id: int) -> Dictionary:
	match Book.info(id).art:
		"design":
			return Sprites.SPRITES[id]
		"pixels":
			return Pixels.SPRITES[id]
	return {}


# The front view drawn from the shape, look, colors and boss parameters.
static func shape_spec(info: Dictionary) -> Dictionary:
	var id = info.look
	var lines = Painter.new().draw(info.shape, id, info.boss)
	var pixels = _outline(_light(lines))
	var style = (id * 13 + int(id / 9)) % 12
	var pal = PALETTES[7 if id in [128,150,229,255] else style].duplicate()
	var trim = info.colors.get("b", PALETTES[(id * 7 + int(id / 12)) % 12][2])
	for i in range(SHAPE_COLORS.size()):
		pal[i] = info.colors.get(SHAPE_COLORS[i], pal[i])
	var deep = Color(pal[0]).linear_interpolate(Color("#1c1030"), 0.45)
	var shine = Color(pal[2]).linear_interpolate(Color("#fff6e0"), 0.55)
	return {"rows":pixels, "palette":{"D":"#" + deep.to_html(false),"d":pal[0],"a":pal[1],"h":pal[2],
			"S":"#" + shine.to_html(false),"b":trim,"e":pal[4],"w":"#ffffff"},
		"attack":{"e":"#ffffff","b":"#ff533c","h":"#fff795","S":"#ffffff","a":pal[2]}}


# Light from the upper left: edges facing it shine, edges facing away fall into shadow.
static func _light(lines: Array) -> Array:
	var out = []
	for y in range(SIZE):
		var line = ""
		for x in range(SIZE):
			var key = lines[y][x]
			if key in ["a", "h", "b", "d"]:
				var lit = _empty(lines, x - 1, y) or _empty(lines, x, y - 1)
				var shaded = _empty(lines, x + 1, y) or _empty(lines, x, y + 1) or _empty(lines, x + 1, y + 1)
				if lit and not shaded:
					key = {"a": "h", "h": "S", "b": "h", "d": "a"}[key]
				elif shaded and not lit:
					key = {"a": "d", "h": "a", "b": "d", "d": "D"}[key]
				elif key == "d" and y > 0 and lines[y - 1][x] == "d" and (x + y) % 2 == 0 and _empty(lines, x, y + 2):
					key = "D"
			line += key
		out.append(line)
	return out


static func _empty(lines: Array, x: int, y: int) -> bool:
	return x < 0 or y < 0 or x >= SIZE or y >= SIZE or lines[y][x] == "."


# A dark line around the silhouette.
static func _outline(lines: Array) -> Array:
	var out = []
	for y in range(SIZE):
		var line = ""
		for x in range(SIZE):
			var key = lines[y][x]
			if key == ".":
				for delta in [Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT]:
					if not _empty(lines, x + int(delta.x), y + int(delta.y)) and lines[y + int(delta.y)][x + int(delta.x)] != "k":
						key = "k"
						break
			line += key
		out.append(line)
	return out
