extends Reference


const Catalog = preload("res://scripts/catalog.gd")
const WIDTH = 56
const Book = preload("res://scripts/bestiary.gd")
# Enemies in each walled-off quarter on 1F to 4F.
const PRIVATE_ENEMY_COUNT = 4
# The last column and row of a walled-off quarter; its mirror images leave two wall tiles in between.
const ZONE = Vector2(26, 14)
const LOOT_ID = 200
const MIN_STEPS = 40
const MAX_STEPS = 90
const TRAP_FLOOR = 2
const BOSS_ID = 190
const HEIGHT = 32
# Every player explores a walled-off quarter on these floors and meets the others right below them.
const PRIVATE_FLOORS = 4
const DIRECTIONS = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
const DIAGONALS = [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
# Walking and melee use all eight; level generation keeps to the four straight directions.
const NEIGHBORS = DIRECTIONS + DIAGONALS


static func distance(a: Vector2, b: Vector2) -> int:
	return int(abs(a.x - b.x) + abs(a.y - b.y))


# One step to a touching tile. A diagonal step may not cut a corner: both tiles beside it must be floor.
static func can_step(cells: Dictionary, from: Vector2, to: Vector2) -> bool:
	var delta = to - from
	if not NEIGHBORS.has(delta) or not cells.get(to, false):
		return false
	return delta.x == 0 or delta.y == 0 or (cells.get(Vector2(to.x, from.y), false) and cells.get(Vector2(from.x, to.y), false))


# Steps needed to walk from start to each tile in eight directions, never cutting a corner.
static func walk_distances(cells: Dictionary, start: Vector2, limit: int = 400) -> Dictionary:
	var found = {start: 0}
	var queue = [start]
	var index = 0
	while index < queue.size():
		var pos = queue[index]
		index += 1
		if found[pos] >= limit:
			continue
		for direction in NEIGHBORS:
			var next = pos + direction
			if not found.has(next) and cells.has(next) and can_step(cells, pos, next):
				found[next] = found[pos] + 1
				queue.append(next)
	return found


static func generate(rng: RandomNumberGenerator, number: int, last: bool = false) -> Dictionary:
	for _attempt in range(50):
		var floor_data = _layout(rng, number)
		if not _valid(floor_data, number):
			continue
		var locked = last or number in Book.BOSSES or number == 254
		if locked and not _place_boss(floor_data, number):
			continue
		_place_traps(rng, floor_data, number, int(min(9, 3 + number / 4)), locked)
		if number>=126 and number<=150:
			floor_data.grass = []
			for cell in floor_data.cells:
				if rng.randi_range(0,4)==0:
					floor_data.grass.append(cell)
		return floor_data
	return {}


# The boss stands on the only tile next to the gate, so it has to be defeated to escape.
static func _place_boss(data: Dictionary, number: int) -> bool:
	var doors = []
	for direction in DIRECTIONS:
		if data.cells.has(data.exit + direction):
			doors.append(data.exit + direction)
	if doors.size() != 1:
		return false
	var boss = Catalog.enemy(number, number, BOSS_ID, doors[0])
	boss.gate = true
	boss.hidden = false
	# The last two encounters occupy their own arenas.
	if number >= 254:
		data.enemies.clear()
	data.enemies.append(boss)
	if number == 254:
		for dir in DIRECTIONS:
			var pos = doors[0]+dir
			if data.cells.has(pos) and pos != data.exit:
				var twin = Catalog.enemy(254,number,BOSS_ID+1,pos)
				twin.gate = true
				data.enemies.append(twin)
				break
		if data.enemies.size() != 2:
			return false
	return true


# One zone per player. Zones of players beyond the fourth reuse a corner, but each is a separate copy
# with its own enemies and supplies, and players only meet others of the same zone.
static func generate_private(rng: RandomNumberGenerator, number: int, count: int = 4) -> Array:
	for _attempt in range(50):
		var layout = _private_layout(rng, number)
		if not _valid(layout, number, 27, 31):
			continue
		if number >= TRAP_FLOOR:
			_place_traps(rng, layout, number, 3, false)
		var zones = []
		for slot in range(count):
			zones.append(_corner_zone(layout, slot % 4))
		return zones
	return []


# Traps never cut the floor apart, so every known trap can be walked around.
static func _place_traps(rng: RandomNumberGenerator, data: Dictionary, number: int, count: int, last: bool) -> void:
	var taken = {data.shop: true}
	for item in data.loot:
		taken[item.pos] = true
	for enemy in data.enemies:
		taken[enemy.pos] = true
	var candidates = data.cells.keys()
	rng_shuffle(candidates, rng)
	var safe = data.cells.duplicate()
	for pos in candidates:
		if data.traps.size() >= count:
			return
		if taken.has(pos) or distance(pos, data.entry) < 3 or distance(pos, data.exit) < 3:
			continue
		var crowded = false
		for trap in data.traps:
			crowded = crowded or distance(trap.pos, pos) < 3
		if crowded:
			continue
		safe.erase(pos)
		if distances(safe, data.entry).size() == safe.size():
			data.traps.append({"pos": pos, "kind": Catalog.pick_trap(rng, number, last), "revealed": false})
		else:
			safe[pos] = true


# One quarter of the floor: a loop with two passages across it and a room on either side of them.
static func _private_layout(rng: RandomNumberGenerator, number: int) -> Dictionary:
	var cells = {}
	var left = rng.randi_range(3, 6)
	var right = rng.randi_range(21, 24)
	var lower = rng.randi_range(11, 13)
	var middle = rng.randi_range(12, 15)
	var exit_y = rng.randi_range(3, 7)
	var entry = Vector2(1, 1)
	var exit = Vector2(ZONE.x, exit_y)
	_carve(cells, entry, Vector2(right, 1))
	_carve(cells, Vector2(left, 1), Vector2(left, lower))
	_carve(cells, Vector2(left, lower), Vector2(right, lower))
	_carve(cells, Vector2(right, 1), Vector2(right, lower))
	_carve(cells, Vector2(right, exit_y), exit)
	for x in [rng.randi_range(left + 2, middle - 2), rng.randi_range(middle + 2, right - 2)]:
		_carve(cells, Vector2(x, 1), Vector2(x, lower))
	var room = []
	for room_x in [rng.randi_range(left + 1, middle - 4), rng.randi_range(middle + 1, right - 4)]:
		for y in [lower - 2, lower - 1]:
			for x in range(room_x, room_x + 4):
				cells[Vector2(x, y)] = true
				room.append(Vector2(x, y))
	rng_shuffle(room, rng)
	var loot = [_supply(0, room.pop_back(), "pack", 1), _supply(1, Vector2(right - 1, lower), "gold", 5),
		_supply(2, room.pop_back(), "gold", 5), _supply(3, room.pop_back(), "pack", 1)]
	# Every player receives the same starter upgrade: a weapon on 2F, armor on 3F, either on 4F.
	if number >= 2:
		var slot = {2: "weapon", 3: "armor"}.get(number, "")
		loot.append(_supply(4, Vector2(right, lower), "gear", 1,
			Catalog.pick_gear(rng, 1, slot)))
	var shop = Vector2(left, lower) if number % 2 == 0 else null
	# The floor's own resident guards the short way along the top; the others stand anywhere in the
	# quarter away from the stairs and the supplies, so that no two matches look alike.
	var guard_spots = []
	for x in range(left + 1, right):
		guard_spots.append(Vector2(x, 1))
	rng_shuffle(guard_spots, rng)
	var taken = {shop: true}
	for item in loot:
		taken[item.pos] = true
	var spots = []
	for cell in cells:
		if not taken.has(cell) and cell != guard_spots[0] and distance(cell, entry) >= 3 and distance(cell, exit) >= 2:
			spots.append(cell)
	rng_shuffle(spots, rng)
	var kinds = _private_kinds(rng, number)
	var enemies = [Catalog.enemy(kinds[0], number, 100, guard_spots[0])]
	for i in range(1, kinds.size()):
		enemies.append(Catalog.enemy(kinds[i], number, 100 + i, spots.pop_back()))
	var layout = {"cells": cells, "entry": entry, "exit": exit, "enemies": enemies,
		"loot": loot, "shop": shop, "stock": 2, "traps": []}
	# Half the time the quarter is turned upside down, which moves the entry to its other corner.
	if rng.randi_range(0, 1) == 1:
		_flip_layout(layout)
	return layout


# The enemies of a walled-off floor: the floor's own resident first, the rest drawn from the residents
# of the floors up to this one.
static func _private_kinds(rng: RandomNumberGenerator, number: int) -> Array:
	var kinds = [number]
	for _i in range(1, PRIVATE_ENEMY_COUNT):
		kinds.append(rng.randi_range(1, number))
	return kinds


# Mirrors a quarter top to bottom within its own rows, keeping the exit on the inner edge.
static func _flip_layout(layout: Dictionary) -> void:
	var flipped = {}
	for cell in layout.cells:
		flipped[_flip(cell)] = true
	layout.cells = flipped
	layout.entry = _flip(layout.entry)
	layout.exit = _flip(layout.exit)
	if layout.shop != null:
		layout.shop = _flip(layout.shop)
	for actor in layout.enemies:
		actor.pos = _flip(actor.pos)
	for item in layout.loot:
		item.pos = _flip(item.pos)


static func _flip(pos: Vector2) -> Vector2:
	return Vector2(pos.x, ZONE.y - pos.y)


static func _supply(index: int, pos: Vector2, kind: String, amount: int, gear: String = "") -> Dictionary:
	var item = {"id": LOOT_ID + index, "pos": pos, "kind": kind, "amount": amount}
	if kind == "gear":
		item.gear = gear
	return item


static func _corner_zone(layout: Dictionary, slot: int) -> Dictionary:
	var zone = layout.duplicate(true)
	zone.cells = {}
	for cell in layout.cells:
		zone.cells[_corner(cell, slot)] = true
	zone.entry = _corner(layout.entry, slot)
	zone.exit = _corner(layout.exit, slot)
	if layout.shop != null:
		zone.shop = _corner(layout.shop, slot)
	for actor in zone.enemies:
		actor.pos = _corner(actor.pos, slot)
	for item in zone.loot:
		item.pos = _corner(item.pos, slot)
	for trap in zone.traps:
		trap.pos = _corner(trap.pos, slot)
	return zone


static func _corner(pos: Vector2, slot: int) -> Vector2:
	var x = WIDTH - 1 - pos.x if slot % 2 == 1 else pos.x
	var y = HEIGHT - 1 - pos.y if slot >= 2 else pos.y
	return Vector2(x, y)


static func _layout(rng: RandomNumberGenerator, number: int) -> Dictionary:
	var vertical = rng.randi_range(0, 1) == 1
	var width = HEIGHT if vertical else WIDTH
	var height = WIDTH if vertical else HEIGHT
	var flip = rng.randi_range(0, 1) == 1
	var side = 1 if rng.randi_range(0, 1) == 1 else -1
	# Offsets of the corridors from the center line grow with the space beside it.
	var widest = int(height / 2) - 3
	var split = int(height / 5)
	var center = rng.randi_range(widest + 1, height - 2 - widest)
	var entry = Vector2(rng.randi_range(1, 2), center + rng.randi_range(-1, 1))
	var exit = Vector2(width - rng.randi_range(2, 3), center + rng.randi_range(-1, 1))
	var start = entry + Vector2(rng.randi_range(1, 2), 0)
	var finish = exit - Vector2(rng.randi_range(1, 2), 0)
	# The guarded branch stays close to the center line; the one with the supplies swings wide.
	var near = _branch(rng, start, finish, center, side, int(height / 10), split)
	var far = _branch(rng, start, finish, center, -side, split + 1, widest)
	var cells = {}
	_carve(cells, entry, start)
	_carve(cells, finish, exit)
	cells.merge(near)
	cells.merge(far)
	for _i in range(rng.randi_range(2, 3)):
		_connect(rng, cells, near, far, int(start.x) + 4, int(finish.x) - 4)
	var near_positions = _branch_interior(near, start, finish)
	var far_positions = _branch_interior(far, start, finish)
	for _i in range(2):
		cells.merge(_room(rng, near_positions, side, height))
	for _i in range(4):
		cells.merge(_room(rng, far_positions, side if rng.randi_range(0, 1) == 1 else -side, height))
	var guarded = []
	var open = []
	for pos in _branch_interior(cells, start, finish):
		if distance(pos, entry) >= 4 and distance(pos, exit) >= 2:
			if near.has(pos):
				guarded.append(pos)
			else:
				open.append(pos)
	rng_shuffle(guarded, rng)
	rng_shuffle(open, rng)
	var enemies = []
	for i in range(int(min(10, 3 + (number - 1) / 4))):
		var pos = guarded.pop_back() if i % 2 == 0 else open.pop_back()
		enemies.append(Catalog.enemy(_enemy_kind(rng, number, i), number, 100 + i,
			_orient(pos, width, vertical, flip)))
	var loot = []
	for kind in ["pack", "pack", "pack", "pack", "gold", "gold", "gold", "gear", "gear", "gear"]:
		var gear = Catalog.pick_gear(rng, Catalog.tier_for_floor(number)) if kind == "gear" else ""
		loot.append(_supply(loot.size(), _orient(open.pop_back(), width, vertical, flip), kind,
			5 if kind == "gold" else 1, gear))
	var shop = _orient(open.pop_back(), width, vertical, flip) if number % 2 == 0 else null
	var oriented_cells = {}
	for pos in cells:
		oriented_cells[_orient(pos, width, vertical, flip)] = true
	return {"cells": oriented_cells, "entry": _orient(entry, width, vertical, flip), "exit": _orient(exit, width, vertical, flip),
		"enemies": enemies, "loot": loot, "shop": shop, "stock": 2, "traps": []}


static func _enemy_kind(rng: RandomNumberGenerator, number: int, index: int) -> int:
	# The numbered resident guards the short path. Nearby earlier residents fill its block.
	var top = min(number, 253)
	while top in Book.BOSSES:
		top -= 1
	if index == 0 or (top in [82,109,179,222] and index < 3):
		return top
	var pool = []
	for id in range(max(Book.block_start(top), top - 6), top + 1):
		if not id in Book.BOSSES:
			pool.append(id)
	return pool[rng.randi_range(0, pool.size() - 1)]


# A winding corridor that keeps between min_offset and max_offset tiles to one side of the center line.
static func _branch(rng: RandomNumberGenerator, start: Vector2, finish: Vector2, center: int, side: int,
		min_offset: int, max_offset: int) -> Dictionary:
	var cells = {}
	var bends = rng.randi_range(2, 4)
	var pos = start
	for i in range(bends + 1):
		var turn = Vector2(pos.x, center + side * rng.randi_range(min_offset, max_offset))
		_carve(cells, pos, turn)
		var x = finish.x
		if i < bends:
			x = int(start.x + (finish.x - start.x) * (i + 1) / (bends + 1)) + rng.randi_range(-1, 1)
		pos = Vector2(x, turn.y)
		_carve(cells, turn, pos)
	_carve(cells, pos, finish)
	return cells


# A straight passage between the two branches.
static func _connect(rng: RandomNumberGenerator, cells: Dictionary, near: Dictionary, far: Dictionary,
		from_x: int, to_x: int) -> void:
	var x = rng.randi_range(from_x, to_x)
	var ends = []
	for branch in [near, far]:
		for pos in branch:
			if pos.x == x:
				ends.append(pos)
				break
	_carve(cells, ends[0], ends[1])


static func _branch_interior(branch: Dictionary, start: Vector2, finish: Vector2) -> Array:
	var positions = []
	for pos in branch:
		if pos.x > start.x and pos.x < finish.x:
			positions.append(pos)
	return positions


static func _room(rng: RandomNumberGenerator, positions: Array, side: int, height: int) -> Dictionary:
	var anchors = []
	for pos in positions:
		if pos.y + side >= 1 and pos.y + side < height - 1:
			anchors.append(pos)
	var room = {}
	if anchors.empty():
		return room
	var anchor = anchors[rng.randi_range(0, anchors.size() - 1)]
	# Rooms stay between the ends of the corridor and so clear of the outer wall.
	var left = anchor.x
	var right = anchor.x
	for pos in positions:
		left = min(left, pos.x)
		right = max(right, pos.x)
	var width = rng.randi_range(1, 3)
	var depth = rng.randi_range(2, 4)
	for i in range(1, depth + 1):
		var y = anchor.y + side * i
		if y < 1 or y >= height - 1:
			break
		_carve(room, Vector2(max(left, anchor.x - width), y), Vector2(min(right, anchor.x + width), y))
	return room


static func rng_shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var other = rng.randi_range(0, i)
		var item = items[i]
		items[i] = items[other]
		items[other] = item


static func _orient(pos: Vector2, width: int, vertical: bool, flip: bool) -> Vector2:
	var x = width - 1 - pos.x if flip else pos.x
	return Vector2(pos.y, x) if vertical else Vector2(x, pos.y)


static func _carve(cells: Dictionary, start: Vector2, finish: Vector2) -> void:
	cells[start] = true
	var step = (finish - start).normalized()
	while start != finish:
		start += step
		cells[start] = true


static func distances(cells: Dictionary, start: Vector2, limit: int = 400) -> Dictionary:
	var found = {start: 0}
	var queue = [start]
	var index = 0
	while index < queue.size():
		var pos = queue[index]
		index += 1
		if found[pos] >= limit:
			continue
		for direction in DIRECTIONS:
			var next = pos + direction
			if cells.has(next) and not found.has(next):
				found[next] = found[pos] + 1
				queue.append(next)
	return found


static func route(cells: Dictionary, start: Vector2, goal: Vector2) -> Array:
	if start == goal or not cells.has(goal):
		return []
	var steps = walk_distances(cells, goal)
	if not steps.has(start):
		return []
	var path = []
	var pos = start
	while pos != goal:
		# Straight steps first, so that a route only turns diagonal where that saves a step.
		for direction in NEIGHBORS:
			var next = pos + direction
			if steps.get(next, -1) == steps[pos] - 1 and can_step(cells, pos, next):
				path.append(next)
				pos = next
				break
	return path


static func _valid(data: Dictionary, number: int, min_steps: int = MIN_STEPS, max_steps: int = MAX_STEPS) -> bool:
	var cells = data.cells
	var reachable = distances(cells, data.entry)
	var steps = reachable.get(data.exit, 0)
	if steps < min_steps or steps > max_steps or reachable.size() != cells.size():
		return false
	# Removing the middle cell of the short branch must leave a longer route.
	var alternate = cells.duplicate()
	if data.enemies.empty():
		return false
	alternate.erase(data.enemies[0].pos)
	var detour = distances(alternate, data.entry).get(data.exit, 0)
	if detour <= steps or data.loot.size() < 2:
		return false
	for item in data.loot:
		if not cells.has(item.pos):
			return false
	for enemy in data.enemies:
		if enemy.gate:
			continue
		if not cells.has(enemy.pos) or distance(enemy.pos, data.entry) < 2 or distance(enemy.pos, data.exit) < 2:
			return false
	return (data.shop != null and cells.has(data.shop)) if number % 2 == 0 else data.shop == null


# Sight is BASE_SIGHT + PER / 2 steps, up to MAX_SIGHT at PER 10; more PER, as a ghost's 255, sees no farther.
const BASE_SIGHT = 2
const MAX_SIGHT = 7


static func sight_range(per: int) -> int:
	return int(min(MAX_SIGHT, BASE_SIGHT + int(per / 2)))


static func visible(cells: Dictionary, origin: Vector2, target: Vector2, sight: int) -> bool:
	if distance(origin, target) > sight:
		return false
	var dx = int(abs(target.x - origin.x))
	var dy = -int(abs(target.y - origin.y))
	var sx = int(sign(target.x - origin.x))
	var sy = int(sign(target.y - origin.y))
	var error = dx + dy
	var pos = origin
	while pos != target:
		var twice = error * 2
		var next = pos
		if twice >= dy:
			error += dy
			next.x += sx
		if twice <= dx:
			error += dx
			next.y += sy
		if next.x != pos.x and next.y != pos.y:
			if not cells.has(Vector2(next.x, pos.y)) and not cells.has(Vector2(pos.x, next.y)):
				return false
		pos = next
		if pos != target and not cells.has(pos):
			return false
	return true


static func is_trap_visible(trap: Dictionary, slot: int) -> bool:
	return trap.revealed or trap.get("owner", -1) == slot


static func zone_index(slot: int, floor_index: int) -> int:
	return slot if floor_index < PRIVATE_FLOORS else 0


static func enemy_at(data: Dictionary, pos: Vector2) -> Dictionary:
	for enemy in data.enemies:
		if enemy.hp > 0 and enemy.pos == pos:
			return enemy
	return {}


static func boss_alive(data: Dictionary) -> bool:
	for enemy in data.enemies:
		if enemy.gate and enemy.hp > 0:
			return true
	return false


static func is_rival(player: Dictionary, target: Dictionary) -> bool:
	return player.id != target.id and target.floor == player.floor and target.hp > 0 \
		and zone_index(player.id, player.floor) == zone_index(target.id, target.floor)
