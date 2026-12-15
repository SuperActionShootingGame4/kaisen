extends Reference

# Draws an enemy design as 16x16 pixel art from any side. A design is a few solid parts in model space:
# x points to the enemy's left (the viewer's right when it faces the viewer), y up, z forward.
# The camera looks from slightly above, as the map does, and every view turns the model about y.

const SIZE = 16
# Degrees the enemy is turned to the viewer's right: front, front right, right, back right, back.
const VIEWS = {"front": 0.0, "front_right": 45.0, "right": 90.0, "back_right": 135.0, "back": 180.0}
const VIEW_ORDER = ["front", "front_right", "right", "back_right", "back"]
const ELEVATION = 28.0
# Light from the upper left, in front of the screen.
const LIGHT = Vector3(-0.45, 0.75, 0.5)
# Shaded materials use three keys each, dark to light. Glowing parts use one key and no shading.
const MATERIAL_KEYS = ["123", "456", "789", "ABC", "DEF"]
const GLOW_KEYS = ["e", "g", "w"]
# The ground line, in pixels from the top, where y = 0 meets the screen at z = 0.
const GROUND = 14.5


# Rows of keys for one view: "." is empty and "k" is the outline.
static func render(design: Dictionary, view: String) -> Array:
	var angle = deg2rad(VIEWS[view])
	var elevation = deg2rad(ELEVATION)
	var down = Vector3(0, -sin(elevation), -cos(elevation))
	var screen_up = Vector3(0, cos(elevation), -sin(elevation))
	var parts = expand(design)
	var keys = []
	var depth = []
	var owner = []
	for v in range(SIZE):
		keys.append([])
		depth.append([])
		owner.append([])
		for u in range(SIZE):
			var hit = _sample(parts, u, v, angle, down, screen_up)
			if hit.empty():
				keys[v].append(".")
				depth[v].append(INF)
				owner[v].append(-1)
			else:
				keys[v].append(_shade(hit, angle))
				depth[v].append(hit.t)
				owner[v].append(hit.part)
	_ink_edges(keys, depth, owner, design.get("edges", 2.5))
	var rows = []
	for v in range(SIZE):
		var line = ""
		for u in range(SIZE):
			var key = keys[v][u]
			if key == "." and _touches(keys, u, v):
				key = "k"
			line += key
		rows.append(line)
	return rows


# Four rays per pixel. A pixel is filled when at least two of them hit, or when one hits a light,
# so that eyes and lamps smaller than a pixel still show.
static func _sample(parts: Array, u: int, v: int, angle: float, down: Vector3, screen_up: Vector3) -> Dictionary:
	var hits = []
	var glow = {}
	for offset in [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]:
		var sx = u + offset.x - SIZE / 2.0
		var sy = GROUND - (v + offset.y)
		var origin = Vector3(sx, 0, 0) + screen_up * sy - down * 40.0
		var hit = _cast(parts, _to_model(origin, angle), _to_model(down, angle))
		if not hit.empty():
			hits.append(hit)
			if typeof(hit.material) == TYPE_STRING and (glow.empty() or hit.t < glow.t):
				glow = hit
	if not glow.empty():
		return glow
	if hits.size() < 2:
		return {}
	var nearest = hits[0]
	for hit in hits:
		if hit.t < nearest.t:
			nearest = hit
	return nearest


# A design with "human" gets a person's body before its own parts: legs, torso, arms, hands, head and eyes.
# Keys of "human": skin, top, legs, shoes and arms (materials; arms default to top, shoes to legs),
# width and height (scales), eyes (a glow key, or "" for none). The head center is (0, 10.4 * height, 0.2).
static func expand(design: Dictionary) -> Array:
	if not design.has("human"):
		return design.parts
	var body = design.human
	var w = body.get("width", 1.0)
	var h = body.get("height", 1.0)
	var top = body.top
	var arms = body.get("arms", top)
	var parts = []
	for side in [1, -1]:
		parts.append(["box", [side * 1.3 * w, 0.5, 0.4], [1.0 * w, 0.5, 1.3], body.get("shoes", body.legs)])
		parts.append(["cyly", [side * 1.3 * w, 2.6 * h, 0], [1.05 * w, 2.1 * h, 1.05], body.legs])
		parts.append(["cyly", [side * 3.7 * w, 6.2 * h, 0], [0.9, 2.2 * h, 0.9], arms])
		parts.append(["ball", [side * 3.7 * w, 3.7 * h, 0.3], [0.85, 0.85, 0.85], body.skin])
	parts.append(["box", [0, 6.4 * h, 0], [2.8 * w, 2.2 * h, 1.7], top])
	parts.append(["ball", [0, 10.4 * h, 0.2], [2.4, 2.4, 2.3], body.skin])
	var eyes = body.get("eyes", "w")
	if eyes != "":
		for side in [1, -1]:
			parts.append(["box", [side * 0.9, 10.6 * h, 2.4], [0.35, 0.45, 0.2], eyes])
	return parts + design.get("parts", [])


static func _to_model(world: Vector3, angle: float) -> Vector3:
	return Vector3(world.x * cos(angle) - world.z * sin(angle), world.y, world.x * sin(angle) + world.z * cos(angle))


static func _to_world(model: Vector3, angle: float) -> Vector3:
	return Vector3(model.x * cos(angle) + model.z * sin(angle), model.y, -model.x * sin(angle) + model.z * cos(angle))


static func _cast(parts: Array, origin: Vector3, direction: Vector3) -> Dictionary:
	var best = {}
	for i in range(parts.size()):
		var hit = _intersect(parts[i], origin, direction)
		if not hit.empty() and (best.empty() or hit.t < best.t):
			hit.part = i
			hit.material = parts[i][3]
			best = hit
	return best


# Parts: [shape, center, size, material]. Size holds half extents (radii) on each axis.
# Shapes: box, ball, cylx, cyly, cylz (round across the other two axes), cone (point up), cup (point down).
static func _intersect(part: Array, origin: Vector3, direction: Vector3) -> Dictionary:
	var center = Vector3(part[1][0], part[1][1], part[1][2])
	var half = Vector3(part[2][0], part[2][1], part[2][2])
	var o = origin - center
	match part[0]:
		"box":
			return _box(o, direction, half)
		"ball":
			return _ball(o, direction, half)
		"cylx", "cyly", "cylz":
			return _cylinder(o, direction, half, part[0].substr(3))
		"cone", "cup":
			return _cone(o, direction, half, part[0] == "cone")
	return {}


static func _box(o: Vector3, d: Vector3, half: Vector3) -> Dictionary:
	var near = -INF
	var far = INF
	var normal = Vector3.ZERO
	for axis in range(3):
		if abs(d[axis]) < 0.00001:
			if abs(o[axis]) > half[axis]:
				return {}
			continue
		var t1 = (-half[axis] - o[axis]) / d[axis]
		var t2 = (half[axis] - o[axis]) / d[axis]
		var side = -1.0
		if t1 > t2:
			var swap = t1
			t1 = t2
			t2 = swap
			side = 1.0
		if t1 > near:
			near = t1
			normal = Vector3.ZERO
			normal[axis] = side
		far = min(far, t2)
	if near > far or far < 0:
		return {}
	return {"t": near, "normal": normal}


static func _ball(o: Vector3, d: Vector3, half: Vector3) -> Dictionary:
	var os = o / half
	var ds = d / half
	var a = ds.dot(ds)
	var b = 2.0 * os.dot(ds)
	var c = os.dot(os) - 1.0
	var disc = b * b - 4.0 * a * c
	if disc < 0:
		return {}
	var t = (-b - sqrt(disc)) / (2.0 * a)
	if t < 0:
		return {}
	var p = o + d * t
	return {"t": t, "normal": (p / (half * half)).normalized()}


static func _cylinder(o: Vector3, d: Vector3, half: Vector3, axis_name: String) -> Dictionary:
	var axis = {"x": 0, "y": 1, "z": 2}[axis_name]
	var other = [0, 1, 2]
	other.erase(axis)
	var best = {}
	# The round side.
	var ox = o[other[0]] / half[other[0]]
	var oy = o[other[1]] / half[other[1]]
	var dx = d[other[0]] / half[other[0]]
	var dy = d[other[1]] / half[other[1]]
	var a = dx * dx + dy * dy
	if a > 0.000001:
		var b = 2.0 * (ox * dx + oy * dy)
		var c = ox * ox + oy * oy - 1.0
		var disc = b * b - 4.0 * a * c
		if disc >= 0:
			var t = (-b - sqrt(disc)) / (2.0 * a)
			var p = o + d * t
			if t >= 0 and abs(p[axis]) <= half[axis]:
				var n = Vector3.ZERO
				n[other[0]] = p[other[0]] / (half[other[0]] * half[other[0]])
				n[other[1]] = p[other[1]] / (half[other[1]] * half[other[1]])
				best = {"t": t, "normal": n.normalized()}
	# The flat ends.
	if abs(d[axis]) > 0.000001:
		for side in [-1.0, 1.0]:
			var t = (side * half[axis] - o[axis]) / d[axis]
			var p = o + d * t
			var r = pow(p[other[0]] / half[other[0]], 2) + pow(p[other[1]] / half[other[1]], 2)
			if t >= 0 and r <= 1.0 and (best.empty() or t < best.t):
				var n = Vector3.ZERO
				n[axis] = side
				best = {"t": t, "normal": n}
	return best


# A cone stands on its base, from -half.y to +half.y; a cup has its point at the bottom.
static func _cone(o: Vector3, d: Vector3, half: Vector3, up: bool) -> Dictionary:
	var best = {}
	var steps = 48
	# Small enough to march: find the first sample inside, then refine.
	var t0 = max(0.0, o.length() - half.length() * 1.5)
	var t1 = o.length() + half.length() * 1.5
	var inside_previous = false
	var previous = t0
	for i in range(steps + 1):
		var t = lerp(t0, t1, float(i) / steps)
		var p = o + d * t
		if _in_cone(p, half, up):
			var lo = previous
			var hi = t
			for _j in range(8):
				var mid = (lo + hi) * 0.5
				if _in_cone(o + d * mid, half, up):
					hi = mid
				else:
					lo = mid
			p = o + d * hi
			var level = (p.y + half.y) / (2.0 * half.y)
			var spread = half.x / (2.0 * half.y)
			var n = Vector3(p.x / max(0.001, half.x), spread * (1.0 if up else -1.0), p.z / max(0.001, half.z))
			if abs(p.y + half.y) < 0.15 and up:
				n = Vector3.DOWN
			return {"t": hi, "normal": n.normalized()}
		previous = t
	return best


static func _in_cone(p: Vector3, half: Vector3, up: bool) -> bool:
	if p.y < -half.y or p.y > half.y:
		return false
	var level = (p.y + half.y) / (2.0 * half.y)
	var scale = 1.0 - level if up else level
	if scale <= 0:
		return false
	return pow(p.x / (half.x * scale), 2) + pow(p.z / (half.z * scale), 2) <= 1.0


static func _shade(hit: Dictionary, angle: float) -> String:
	var material = hit.material
	if typeof(material) == TYPE_STRING:
		return material
	var normal = _to_world(hit.normal, angle)
	var light = normal.dot(LIGHT.normalized())
	var keys = MATERIAL_KEYS[material]
	if light > 0.62:
		return keys[2]
	if light > 0.12:
		return keys[1]
	return keys[0]


# Where one part stands well in front of another, the farther pixel becomes a dark seam.
static func _ink_edges(keys: Array, depth: Array, owner: Array, gap: float) -> void:
	if gap <= 0:
		return
	var marks = []
	for v in range(SIZE):
		for u in range(SIZE):
			if owner[v][u] < 0:
				continue
			for delta in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
				var x = u + int(delta.x)
				var y = v + int(delta.y)
				if x < 0 or y < 0 or x >= SIZE or y >= SIZE or owner[y][x] < 0:
					continue
				if owner[y][x] != owner[v][u] and depth[v][u] - depth[y][x] > gap:
					marks.append(Vector2(u, v))
					break
	for at in marks:
		var key = keys[at.y][at.x]
		# Glowing details stay visible.
		if not key in GLOW_KEYS:
			keys[at.y][at.x] = "k"


static func _touches(keys: Array, u: int, v: int) -> bool:
	for delta in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
		var x = u + int(delta.x)
		var y = v + int(delta.y)
		if x >= 0 and y >= 0 and x < SIZE and y < SIZE and keys[y][x] != "." and keys[y][x] != "k":
			return true
	return false


# Palette from a design: three tones per material and one per glow key.
static func palette(design: Dictionary) -> Dictionary:
	var result = {}
	for i in range(design.materials.size()):
		for j in range(3):
			result[MATERIAL_KEYS[i][j]] = design.materials[i][j]
	for key in design.get("glow", {}):
		result[key] = design.glow[key]
	return result


static func mirror(rows: Array) -> Array:
	var result = []
	for row in rows:
		var line = ""
		for i in range(row.length() - 1, -1, -1):
			line += row[i]
		result.append(line)
	return result
