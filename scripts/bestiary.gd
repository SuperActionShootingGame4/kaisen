extends Reference

# Read access to the enemy parameters in enemy_data.gd, plus checks shared by the enemy editor and the tests.
const DATA = preload("res://scripts/enemy_data.gd").ENEMIES
const SPECIES = {"生":"生物","機":"機械","電":"電脳"}


# Shared with the data file: callers must not change the result.
static func info(id: int) -> Dictionary:
	return DATA[id]


static func is_boss(id: int) -> bool:
	return DATA[id].boss


# What may stand on a floor. fixed: numbers that always do, guard first. pool: [number, weight, max] to draw
# the rest from. The enemies that start latest among those of the floor are its residents and supply the
# fixed ones, so that a boss floor keeps the residents of the floor below.
static func spawn_table(number: int, data: Dictionary = DATA) -> Dictionary:
	var pool = []
	var newest = 0
	for id in data:
		var row = data[id]
		if row.boss or number < row.from or number > row.to or (row.weight <= 0 and row.fixed <= 0):
			continue
		pool.append([id, row.weight, row.max])
		newest = max(newest, row.from)
	var fixed = []
	for entry in pool:
		if data[entry[0]].from == newest:
			for _i in range(data[entry[0]].fixed):
				fixed.append(entry[0])
	return {"fixed": fixed, "pool": pool}


# The numbers of count enemies for one floor; fewer once every candidate has reached its maximum.
static func draw_kinds(rng: RandomNumberGenerator, table: Dictionary, count: int) -> Array:
	var kinds = table.fixed.slice(0, count - 1) if not table.fixed.empty() else []
	while kinds.size() < count:
		var total = 0
		var open = []
		for entry in table.pool:
			if entry[1] > 0 and (entry[2] <= 0 or kinds.count(entry[0]) < entry[2]):
				open.append(entry)
				total += entry[1]
		if open.empty():
			break
		var roll = rng.randi_range(1, total)
		for entry in open:
			roll -= entry[1]
			if roll <= 0:
				kinds.append(entry[0])
				break
	return kinds
