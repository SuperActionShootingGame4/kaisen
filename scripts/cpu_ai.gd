extends Reference

const Stats = preload("res://scripts/player_stats.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Dungeon = preload("res://scripts/dungeon.gd")
const Rules = preload("res://scripts/enemy_rules.gd")
const Book = preload("res://scripts/bestiary.gd")

# Up to 8 stars the CPU hesitates less and less; from 9 stars on it never hesitates and plays smarter.
const CPU_MOVE_CHANCES = [35, 45, 55, 65, 75, 85, 93, 100]
const CPU_EXPERT_LEVEL = 9
# Per extra star from 9 to 16: the chance to play a whole floor like an expert, and packs to stock.
const CPU_EXPERT_CHANCES = [12, 25, 37, 50, 62, 75, 87, 100]
const CPU_EXPERT_PACKS = [2, 2, 2, 3, 3, 3, 4, 4]
const CPU_DETOUR = 6

var turn: int
var cpu_level: int
var rng: RandomNumberGenerator


func choose(player: Dictionary, data: Dictionary, players: Array, last_floor: int,
		current_turn: int, level: int, random: RandomNumberGenerator) -> Dictionary:
	turn = current_turn
	cpu_level = level
	rng = random
	if player.skill == "aid" and player.sp >= Catalog.SKILLS.aid.sp and not Rules.has(player,"noheal",turn) \
			and player.hp <= Stats.max_hp(player, turn) / 2:
		return {"kind": "skill", "dir": player.facing}
	if player.packs > 0 and not Rules.has(player,"noheal",turn) and _should_heal(player, data):
		return {"kind": "heal"}
	for i in range(player.bag.size()):
		var item = player.bag[i]
		if Stats.upgrade(player, item):
			return {"kind": "equip", "index": i, "gear": item}
	# Every better item was equipped above, so a full bag only holds spares.
	if player.bag.size() >= Catalog.BAG_LIMIT:
		return {"kind": "drop", "index": 0, "gear": player.bag[0]}
	for item in data.loot:
		if item.pos == player.pos and (item.kind == "gold" or _wants(player, item)):
			return {"kind": "pickup", "id": item.id}
	if player.pos == data.exit and player.floor < last_floor and not Dungeon.boss_alive(data):
		return {"kind": "stairs"}
	if player.pos == data.shop and data.stock > 0 and player.gold >= Catalog.pack_price(player.wil) and player.packs < (_pack_goal(player) if _expert(player) else 1):
		return {"kind": "buy"}
	# CPU opponents learn a route for the demo and prefer clearing only enemies in their path.
	var goal = _goal(player, data)
	if Dungeon.boss_alive(data) and (player.get("hunt",-1)==player.floor or Dungeon.distance(player.pos, data.exit) < 9):
		player.hunt = player.floor
		for guard in data.enemies:
			if guard.hp > 0 and guard.gate:
				goal = guard.pos if data.cells.has(guard.pos) else data.exit
				for ally in data.enemies:
					if ally.hp > 0 and ally.owner == guard.id and guard.ability in [50,184]:
						goal = ally.pos
						break
				break
	var rival = _rival(player, data, players, last_floor)
	if rival >= 0:
		return {"kind": "attack", "id": rival}
	var steps = _costs(player, data, goal) if _expert(player) else Dungeon.distances(_cells(player, data), goal)
	var weapon = Catalog.gear(player.weapon)
	if weapon.range > 1:
		for enemy in data.enemies:
			if enemy.hp > 0 and steps.get(enemy.pos, 999) < steps.get(player.pos,998) \
					and Catalog.reaches(data.cells, player.pos, enemy.pos, weapon.range):
				return {"kind": "attack", "id": enemy.id}
	var options = Dungeon.DIRECTIONS.duplicate()
	if player.id % 2 == 0:
		options.invert()
	if _expert(player):
		options = _best_first(options, player.pos, steps)
	for direction in options:
		var next = player.pos + direction
		if steps.get(next, 999) < steps.get(player.pos,998):
			var enemy = Dungeon.enemy_at(data, next)
			if enemy.empty():
				if _wait_before_move(player, data):
					return {"kind": "wait"}
				return {"kind": "move", "pos": next}
			return {"kind": "attack", "id": enemy.id}
	return {"kind": "wait"}


# CPU players know as much about traps as everyone else: they avoid the revealed ones and their own mines.
func _cells(player: Dictionary, data: Dictionary) -> Dictionary:
	var cells = data.cells.duplicate()
	for trap in data.traps:
		if Dungeon.is_trap_visible(trap, player.id) and trap.pos != player.pos:
			cells.erase(trap.pos)
	return cells


# Rolled once per floor so that a CPU sticks to one plan while it crosses the floor.
func _expert(player: Dictionary) -> bool:
	if cpu_level < CPU_EXPERT_LEVEL:
		return false
	if player.expert_floor != player.floor:
		player.expert_floor = player.floor
		player.expert = rng.randi_range(1, 100) <= CPU_EXPERT_CHANCES[cpu_level - CPU_EXPERT_LEVEL]
	return player.expert


func _pack_goal(player: Dictionary) -> int:
	return CPU_EXPERT_PACKS[cpu_level - CPU_EXPERT_LEVEL] if _expert(player) else 2


func _should_heal(player: Dictionary, data: Dictionary) -> bool:
	var weak = player.hp <= Stats.max_hp(player, turn) / 2
	if not _expert(player):
		return weak
	# Experts keep fighting while they can survive two more rounds, and heal once nobody can hit them.
	var threat = 0
	for enemy in data.enemies:
		if enemy.hp <= 0:
			continue
		var info = Book.info(enemy.kind)
		if Catalog.reaches(data.cells, enemy.pos, player.pos, info.range):
			threat += max(1, enemy.power - Stats.defense(player, turn))
	return weak if threat == 0 else player.hp <= threat * 2


# Attacking costs a turn, so experts only finish off rivals or stop one who is about to take the open gate.
func _rival(player: Dictionary, data: Dictionary, players: Array, last_floor: int) -> int:
	if not _expert(player):
		return -1
	var gate_open = player.floor == last_floor and not Dungeon.boss_alive(data)
	var steps = Dungeon.distances(data.cells, data.exit)
	# Never hand over the gate when one more step wins the match.
	if gate_open and steps[player.pos] == 1:
		return -1
	for other in players:
		if not Dungeon.is_rival(player, other) \
				or not Catalog.reaches(data.cells, player.pos, other.pos, Catalog.gear(player.weapon).range):
			continue
		var deadly = other.hp <= max(1, Stats.attack_power(player, turn) - Stats.defense(other, turn))
		if deadly or (gate_open and steps[other.pos] < steps[player.pos]):
			return other.id
	return -1


# Turns needed to reach the goal from each tile, counting the turns spent destroying enemies on the way.
func _costs(player: Dictionary, data: Dictionary, goal: Vector2) -> Dictionary:
	var fights = {}
	for enemy in data.enemies:
		if enemy.hp > 0:
			fights[enemy.pos] = int(ceil(float(enemy.hp) / max(1, Stats.attack_power(player, turn) - enemy.def)))
	var cells = _cells(player, data)
	var costs = {goal: 0}
	var queue = [goal]
	while not queue.empty():
		var pos = queue.pop_front()
		var step = costs[pos] + 1 + fights.get(pos, 0)
		for direction in Dungeon.DIRECTIONS:
			var next = pos + direction
			if cells.has(next) and step < costs.get(next, 99999):
				costs[next] = step
				queue.append(next)
	return costs


func _best_first(options: Array, pos: Vector2, steps: Dictionary) -> Array:
	var best = options[0]
	for direction in options:
		if steps.get(pos + direction, 99999) < steps.get(pos + best, 99999):
			best = direction
	var sorted = options.duplicate()
	sorted.erase(best)
	sorted.push_front(best)
	return sorted


func _wants(player: Dictionary, item: Dictionary) -> bool:
	if item.kind == "pack":
		return player.packs < _pack_goal(player)
	return item.kind == "gear" and Stats.can_carry(player, item.gear, turn) and Stats.upgrade(player, item.gear)


# The exit, unless useful loot lies within a short walk.
func _goal(player: Dictionary, data: Dictionary) -> Vector2:
	var goal = data.exit
	var reach = Dungeon.distances(_cells(player, data), player.pos, CPU_DETOUR)
	var closest = CPU_DETOUR + 1
	for item in data.loot:
		if reach.get(item.pos, closest) < closest and _wants(player, item):
			closest = reach[item.pos]
			goal = item.pos
	return goal


func _wait_before_move(player: Dictionary, data: Dictionary) -> bool:
	if cpu_level >= CPU_MOVE_CHANCES.size():
		return false
	for enemy in data.enemies:
		if enemy.hp > 0 and Dungeon.distance(player.pos, enemy.pos) == 1:
			return false
	return rng.randi_range(1, 100) > CPU_MOVE_CHANCES[cpu_level - 1]
