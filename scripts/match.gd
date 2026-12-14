extends Reference

const Dungeon = preload("res://scripts/dungeon.gd")
const Catalog = preload("res://scripts/catalog.gd")
const TURN_MS = 1000
const MIN_DEPTH = 8
const MAX_DEPTH = 255
const PVP_FLOOR = 5
const MAX_HP = Catalog.BASE_HP
const CPU_MIN_LEVEL = 1
const CPU_MAX_LEVEL = 16
const CPU_DEFAULT_LEVEL = 3
# Up to 8 stars the CPU hesitates less and less; from 9 stars on it never hesitates and plays smarter.
const CPU_MOVE_CHANCES = [35, 45, 55, 65, 75, 85, 93, 100]
const CPU_EXPERT_LEVEL = 9
# Per extra star from 9 to 16: the chance to play a whole floor like an expert, and packs to stock.
const CPU_EXPERT_CHANCES = [12, 25, 37, 50, 62, 75, 87, 100]
const CPU_EXPERT_PACKS = [2, 2, 2, 3, 3, 3, 4, 4]
const MOTION_IDLE = 0
const MOTION_WALK = 1
const MOTION_ATTACK = 2
const DETECT_RANGE = 4
const STEALTH_RANGE = 2
const CPU_DETOUR = 6

var floors = []
var players = []
var order = []
var inputs = {}
var rng = RandomNumberGenerator.new()
var number = 0
var turn = 1
var turn_limit = 300
var deadline = 0
var winner = -1
var finished = false
var next_loot = 1000
var cpu_level = CPU_DEFAULT_LEVEL


func begin(depth: int, match_number: int, cpu_count: int, now: int, level: int = CPU_DEFAULT_LEVEL) -> bool:
	if depth < MIN_DEPTH or depth > MAX_DEPTH:
		return false
	number = match_number
	turn_limit = int(max(300, depth * 30))
	cpu_level = int(clamp(level, CPU_MIN_LEVEL, CPU_MAX_LEVEL))
	rng.randomize()
	for floor_number in range(1, depth + 1):
		var zones = Dungeon.generate_private(rng, floor_number) if floor_number <= Dungeon.PRIVATE_FLOORS else [Dungeon.generate(rng, floor_number, floor_number == depth)]
		if zones.empty() or zones[0].empty():
			return false
		floors.append(zones)
	for i in range(4):
		order.append(i)
		players.append({"id": i, "cpu": cpu_count > 0 and i >= 4 - cpu_count,
			"floor": 0, "pos": floors[0][i].entry, "hp": MAX_HP,
			"gold": 10, "packs": 1, "seen": {}, "level": 1, "xp": 0, "leveled": false, "expert_floor": -1, "expert": false,
			"weapon": Catalog.START_WEAPON, "armor": Catalog.START_ARMOR, "bag": [],
			"facing": Vector2.DOWN, "motion": MOTION_IDLE, "strike": floors[0][i].entry,
			"note": "", "hurt": 0})
	Dungeon.rng_shuffle(order, rng)
	deadline = now + TURN_MS
	return true


func submit(slot: int, match_number: int, input_turn: int, sequence: int, action: Dictionary, now: int) -> void:
	if finished or match_number != number or input_turn != turn or now > deadline:
		return
	if slot < 0 or slot >= players.size() or players[slot].hp <= 0 or players[slot].cpu:
		return
	if inputs.has(slot) and sequence <= inputs[slot].sequence:
		return
	var kind = action.get("kind", "")
	if not kind in ["wait", "move", "attack", "pickup", "buy", "heal", "stairs", "equip", "drop"]:
		return
	if kind == "move":
		var target = action.get("pos")
		if typeof(target) != TYPE_VECTOR2 or not Dungeon.DIRECTIONS.has(target - players[slot].pos):
			return
	if kind in ["attack", "pickup"] and typeof(action.get("id")) != TYPE_INT:
		return
	if kind in ["equip", "drop"] and (typeof(action.get("index")) != TYPE_INT or typeof(action.get("gear")) != TYPE_STRING):
		return
	inputs[slot] = {"sequence": sequence, "action": action}


func advance(now: int) -> bool:
	if finished or now < deadline:
		return false
	for player in players:
		player.motion = MOTION_IDLE
		player.note = ""
		player.hurt = 0
		player.leveled = false
	for zones in floors:
		for zone in zones:
			for enemy in zone.enemies:
				enemy.motion = MOTION_IDLE
				enemy.from = enemy.pos
				enemy.hurt = 0
	for slot in order:
		var player = players[slot]
		if player.cpu and player.hp > 0:
			inputs[slot] = {"action": _cpu_action(player)}
	for slot in order:
		var player = players[slot]
		if player.hp <= 0 or not inputs.has(slot):
			continue
		_apply(player, inputs[slot].action)
		if finished:
			return true
	_enemy_phase()
	if _alive_count() == 0 or turn >= turn_limit:
		finished = true
		return true
	turn += 1
	order.append(order.pop_front())
	inputs.clear()
	deadline = now + TURN_MS
	return true


func floor_view(slot: int, now: int) -> Dictionary:
	var player = players[slot]
	var depth = player.floor
	var data = _zone(player)
	if not player.seen.has(depth):
		player.seen[depth] = {}
	var known = player.seen[depth]
	var view = {}
	var current = {}
	for y in range(Dungeon.HEIGHT):
		for x in range(Dungeon.WIDTH):
			var cell = Vector2(x, y)
			if Dungeon.visible(data.cells, player.pos, cell):
				current[cell] = true
				known[cell] = data.cells.has(cell)
			if known.has(cell):
				view[cell] = known[cell]
	var actors = []
	for other in players:
		if other.hp > 0 and other.floor == depth and data.cells.has(other.pos) and current.has(other.pos):
			var motion = other.motion
			if motion == MOTION_WALK and not current.has(other.pos - other.facing):
				motion = MOTION_IDLE
			actors.append({"id": other.id, "pos": other.pos, "hp": other.hp, "npc": false,
				"attackable": _pvp_allowed(player, other), "facing": other.facing, "motion": motion,
				"strike": other.strike, "weapon": other.weapon, "armor": other.armor, "hurt": other.hurt,
				"level": other.level, "leveled": other.leveled})
	for enemy in data.enemies:
		# Enemies destroyed this turn stay in the snapshot once so clients can show the explosion.
		if (enemy.hp > 0 or enemy.hurt > 0) and current.has(enemy.pos):
			var info = Catalog.ENEMIES[enemy.kind]
			actors.append({"id": enemy.id, "pos": enemy.pos, "hp": enemy.hp, "npc": true,
				"kind": enemy.kind, "max_hp": enemy.max_hp, "power": enemy.power, "def": enemy.def, "xp": enemy.xp,
				"attackable": enemy.hp > 0, "dead": enemy.hp <= 0, "facing": enemy.facing,
				"motion": enemy.motion, "from": enemy.from, "strike": enemy.strike, "hurt": enemy.hurt,
				"resting": info.slow and turn % 2 == 1})
	var loot = []
	for item in data.loot:
		if current.has(item.pos):
			loot.append(item)
	var standings = []
	for other in players:
		standings.append({"id": other.id, "floor": other.floor + 1, "alive": other.hp > 0, "cpu": other.cpu, "level": other.level})
	var weapon = Catalog.gear(player.weapon)
	var armor = Catalog.gear(player.armor)
	return {"number": number, "turn": turn, "milliseconds": max(0, deadline - now),
		"turn_limit": turn_limit,
		"order": order.duplicate(), "slot": slot, "pos": player.pos, "hp": player.hp, "gold": player.gold,
		"max_hp": _max_hp(player), "weapon": player.weapon, "armor": player.armor, "bag": player.bag.duplicate(),
		"level": player.level, "xp": player.xp, "xp_next": Catalog.xp_to_next(player.level),
		"atk": _attack_power(player), "range": weapon.range, "def": armor.def, "stealth": armor.stealth,
		"packs": player.packs, "floor": depth + 1, "depth": floors.size(), "cells": view,
		"visible": current, "actors": actors, "loot": loot, "players": standings,
		"entry": data.entry if known.has(data.entry) else null,
		"exit": data.exit if known.has(data.exit) else null,
		"shop": data.shop if current.has(data.shop) else null, "stock": data.stock if current.has(data.shop) else 0,
		"boss": _boss_alive(data), "cpu_level": cpu_level, "finished": finished, "winner": winner, "note": player.note, "hurt": player.hurt}


func _zone(player: Dictionary) -> Dictionary:
	var slot = player.id if player.floor < Dungeon.PRIVATE_FLOORS else 0
	return floors[player.floor][slot]


func _max_hp(player: Dictionary) -> int:
	return MAX_HP + Catalog.gear(player.armor).hp + Catalog.level_hp(player.level)


func _attack_power(player: Dictionary) -> int:
	return Catalog.gear(player.weapon).atk + Catalog.level_atk(player.level)


func _gain_xp(player: Dictionary, amount: int) -> void:
	if player.level >= Catalog.MAX_LEVEL:
		return
	var before = player.level
	player.xp += amount
	player.note += "  EXP+%d" % amount
	while player.level < Catalog.MAX_LEVEL and player.xp >= Catalog.xp_to_next(player.level):
		player.xp -= Catalog.xp_to_next(player.level)
		player.level += 1
	if player.level == Catalog.MAX_LEVEL:
		player.xp = 0
	if player.level == before:
		return
	var hp = Catalog.level_hp(player.level) - Catalog.level_hp(before)
	var atk = Catalog.level_atk(player.level) - Catalog.level_atk(before)
	player.hp += hp
	player.leveled = true
	player.note = "Lv%dに上昇  最大HP+%d" % [player.level, hp]
	if atk > 0:
		player.note += " 攻撃+%d" % atk


func _defense(player: Dictionary) -> int:
	return Catalog.gear(player.armor).def


func _stealthy(player: Dictionary) -> bool:
	return Catalog.gear(player.armor).stealth


static func _unit(offset: Vector2) -> Vector2:
	return Vector2(sign(offset.x), sign(offset.y))


func _pvp_allowed(player: Dictionary, target: Dictionary) -> bool:
	return player.id != target.id and player.floor + 1 >= PVP_FLOOR and target.floor == player.floor and target.hp > 0


func _apply(player: Dictionary, action: Dictionary) -> void:
	var data = _zone(player)
	match action.kind:
		"move":
			var dest = action.pos
			if Dungeon.distance(player.pos, dest) == 1 and data.cells.has(dest) and _enemy_at(data, dest).empty():
				player.facing = dest - player.pos
				player.motion = MOTION_WALK
				player.pos = dest
				if dest == data.exit and player.floor == floors.size() - 1:
					winner = player.id
					finished = true
			else:
				player.note = "移動できない"
		"attack":
			_attack(player, data, action.id)
		"pickup":
			_pickup(player, data, action.id)
		"buy":
			if player.pos == data.shop and data.stock > 0 and player.gold >= 8:
				player.gold -= 8
				player.packs += 1
				data.stock -= 1
				player.note = "回復パックを購入"
			else:
				player.note = "購入できない"
		"heal":
			if player.packs > 0 and player.hp < _max_hp(player):
				player.packs -= 1
				player.hp = min(_max_hp(player), player.hp + Catalog.pack_heal(_max_hp(player)))
				player.note = "HPを回復"
			else:
				player.note = "回復できない"
		"stairs":
			if player.floor < floors.size() - 1 and player.pos == data.exit:
				player.floor += 1
				player.pos = _zone(player).entry
				player.note = "B%dFに到着" % (player.floor + 1)
			else:
				player.note = "ここに下り階段はない"
		"equip":
			var index = action.index
			if index >= 0 and index < player.bag.size() and player.bag[index] == action.gear:
				var item = player.bag[index]
				var slot = Catalog.gear(item).slot
				player.bag[index] = player[slot]
				player[slot] = item
				player.hp = min(player.hp, _max_hp(player))
				player.note = "%sを装備" % Catalog.gear(item).name
			else:
				player.note = "装備できない"
		"drop":
			var index = action.index
			if index >= 0 and index < player.bag.size() and player.bag[index] == action.gear:
				var item = player.bag[index]
				player.bag.remove(index)
				_drop_loot(data, player.pos, "gear", 1, item)
				player.note = "%sを捨てた" % Catalog.gear(item).name
			else:
				player.note = "捨てられない"


func _attack(player: Dictionary, data: Dictionary, id: int) -> void:
	var weapon = Catalog.gear(player.weapon)
	if id >= 0 and id < players.size():
		var target = players[id]
		if _pvp_allowed(player, target):
			if Catalog.reaches(data.cells, player.pos, target.pos, weapon.range):
				_set_attack_motion(player, target.pos)
				var amount = max(1, _attack_power(player) - _defense(target))
				_damage(target, amount)
				player.note = "P%dに %d ダメージ" % [id + 1, amount]
				return
		player.note = "対人攻撃はB5Fから" if player.floor + 1 < PVP_FLOOR else "攻撃対象が射程外"
		return
	for enemy in data.enemies:
		if enemy.id == id and enemy.hp > 0 and Catalog.reaches(data.cells, player.pos, enemy.pos, weapon.range):
			_set_attack_motion(player, enemy.pos)
			var amount = max(1, _attack_power(player) - enemy.def)
			enemy.hp = max(0, enemy.hp - amount)
			enemy.hurt += amount
			var name = Catalog.ENEMIES[enemy.kind].name
			if enemy.hp == 0:
				player.note = "%sを撃破" % name
				_gain_xp(player, enemy.xp)
				_enemy_drops(data, enemy, player.floor + 1)
			else:
				player.note = "%sに %d ダメージ" % [name, amount]
			return
	player.note = "攻撃対象が射程外"


func _set_attack_motion(player: Dictionary, target: Vector2) -> void:
	if target != player.pos:
		player.facing = _unit(target - player.pos)
	player.strike = target
	player.motion = MOTION_ATTACK


func _drop_loot(data: Dictionary, pos: Vector2, kind: String, amount: int, gear_id: String = "") -> void:
	var item = {"id": next_loot, "pos": pos, "kind": kind, "amount": amount}
	if kind == "gear":
		item.gear = gear_id
	data.loot.append(item)
	next_loot += 1


func _enemy_drops(data: Dictionary, enemy: Dictionary, floor_number: int) -> void:
	var info = Catalog.ENEMIES[enemy.kind]
	# Stolen gold is always returned; the extra G drop is a coin flip unless the enemy stole something.
	var gold = enemy.stolen
	if info.gold > 0 and (enemy.stolen > 0 or rng.randi_range(0, 1) == 1):
		gold += info.gold
	if gold > 0:
		_drop_loot(data, enemy.pos, "gold", gold)
	if info.gear > 0 and rng.randi_range(1, 100) <= info.gear:
		_drop_loot(data, enemy.pos, "gear", 1, Catalog.pick_gear(rng, Catalog.tier_for_floor(floor_number)))


func _pickup(player: Dictionary, data: Dictionary, id: int) -> void:
	for i in range(data.loot.size()):
		var item = data.loot[i]
		if item.pos == player.pos and item.id == id:
			if item.kind == "pack":
				player.packs += item.amount
				player.note = "回復パック ×%d を回収" % item.amount
			elif item.kind == "gear":
				if player.bag.size() >= Catalog.BAG_LIMIT:
					player.note = "所持品がいっぱい"
					return
				player.bag.append(item.gear)
				player.note = "%sを回収" % Catalog.gear(item.gear).name
			else:
				player.gold += item.amount
				player.note = "%d G を回収" % item.amount
			data.loot.remove(i)
			return
	player.note = "足元に物資がない"


func _damage(player: Dictionary, amount: int) -> void:
	player.hp = max(0, player.hp - amount)
	player.hurt += amount
	if player.hp == 0:
		var data = _zone(player)
		for item in [["pack", player.packs], ["gold", player.gold]]:
			if item[1] > 0:
				_drop_loot(data, player.pos, item[0], item[1])
		for gear_id in player.bag:
			_drop_loot(data, player.pos, "gear", 1, gear_id)
		for slot in ["weapon", "armor"]:
			if Catalog.gear(player[slot]).tier > 0:
				_drop_loot(data, player.pos, "gear", 1, player[slot])
		player.bag = []
		player.weapon = Catalog.START_WEAPON
		player.armor = Catalog.START_ARMOR
		player.packs = 0
		player.gold = 0
		player.note = "脱落"


func _alive_count() -> int:
	var total = 0
	for player in players:
		if player.hp > 0:
			total += 1
	return total


func _enemy_at(data: Dictionary, pos: Vector2) -> Dictionary:
	for enemy in data.enemies:
		if enemy.hp > 0 and enemy.pos == pos:
			return enemy
	return {}


func _boss_alive(data: Dictionary) -> bool:
	for enemy in data.enemies:
		if enemy.kind == Catalog.BOSS and enemy.hp > 0:
			return true
	return false


func _enemy_phase() -> void:
	var groups = {}
	for slot in order:
		var player = players[slot]
		if player.hp > 0:
			var key = Vector2(player.floor, slot if player.floor < Dungeon.PRIVATE_FLOORS else 0)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(player)
	for active in groups.values():
		var data = _zone(active[0])
		for enemy in data.enemies:
			if enemy.hp > 0:
				_enemy_action(data, enemy, active)


func _enemy_action(data: Dictionary, enemy: Dictionary, active: Array) -> void:
	var info = Catalog.ENEMIES[enemy.kind]
	if info.slow and turn % 2 == 1:
		return
	if info.move == 0:
		_turret_action(data, enemy, active, info)
		return
	for _step in range(info.move):
		if not _enemy_step(data, enemy, active, info):
			return


# Returns true when the enemy moved and may continue with another step.
func _enemy_step(data: Dictionary, enemy: Dictionary, active: Array, info: Dictionary) -> bool:
	var walkable = data.cells.duplicate()
	walkable.erase(data.entry)
	walkable.erase(data.exit)
	for other in data.enemies:
		if other.hp > 0 and other.id != enemy.id:
			walkable.erase(other.pos)
	for player in active:
		if player.hp > 0:
			walkable.erase(player.pos)
	var limit = DETECT_RANGE + 1
	var closest = limit
	var target = {}
	var path = {}
	for player in active:
		var gap = Dungeon.distance(enemy.pos, player.pos)
		if player.hp <= 0 or gap >= closest or (_stealthy(player) and gap > STEALTH_RANGE):
			continue
		var route = Dungeon.distances(walkable, player.pos, closest - 1)
		var length = route.get(enemy.pos, limit)
		if length < closest:
			closest = length
			target = player
			path = route
	if closest == 1:
		_enemy_strike(enemy, target, info)
	elif closest < limit:
		for direction in Dungeon.DIRECTIONS:
			var next = enemy.pos + direction
			if walkable.has(next) and path.get(next, limit) == closest - 1:
				enemy.facing = direction
				enemy.pos = next
				enemy.motion = MOTION_WALK
				return true
	return false


func _turret_action(data: Dictionary, enemy: Dictionary, active: Array, info: Dictionary) -> void:
	var target = {}
	var closest = info.range + 1
	for player in active:
		var gap = Dungeon.distance(enemy.pos, player.pos)
		if player.hp <= 0 or gap >= closest or (_stealthy(player) and gap > STEALTH_RANGE):
			continue
		if Catalog.reaches(data.cells, enemy.pos, player.pos, info.range):
			closest = gap
			target = player
	if not target.empty():
		_enemy_strike(enemy, target, info)


func _enemy_strike(enemy: Dictionary, target: Dictionary, info: Dictionary) -> void:
	enemy.motion = MOTION_ATTACK
	enemy.facing = _unit(target.pos - enemy.pos)
	enemy.strike = target.pos
	if info.steal > 0 and target.gold > 0:
		var taken = int(min(info.steal, target.gold))
		target.gold -= taken
		enemy.stolen += taken
		target.note = "%sに %d G を盗まれた" % [info.name, taken]
	_damage(target, max(1, enemy.power - _defense(target)))


func _cpu_action(player: Dictionary) -> Dictionary:
	var data = _zone(player)
	if player.packs > 0 and _cpu_should_heal(player, data):
		return {"kind": "heal"}
	for i in range(player.bag.size()):
		var item = player.bag[i]
		if Catalog.score(item) > Catalog.score(player[Catalog.gear(item).slot]):
			return {"kind": "equip", "index": i, "gear": item}
	# Every better item was equipped above, so a full bag only holds spares.
	if player.bag.size() >= Catalog.BAG_LIMIT:
		return {"kind": "drop", "index": 0, "gear": player.bag[0]}
	for item in data.loot:
		if item.pos == player.pos and (item.kind == "gold" or _cpu_wants(player, item)):
			return {"kind": "pickup", "id": item.id}
	if player.pos == data.exit and player.floor < floors.size() - 1:
		return {"kind": "stairs"}
	if player.pos == data.shop and data.stock > 0 and player.gold >= 8 and player.packs < (_cpu_pack_goal(player) if _cpu_expert(player) else 1):
		return {"kind": "buy"}
	# CPU opponents learn a route for the demo and prefer clearing only enemies in their path.
	var goal = _cpu_goal(player, data)
	var rival = _cpu_rival(player, data)
	if rival >= 0:
		return {"kind": "attack", "id": rival}
	var steps = _cpu_costs(player, data, goal) if _cpu_expert(player) else Dungeon.distances(data.cells, goal)
	var weapon = Catalog.gear(player.weapon)
	if weapon.range > 1:
		for enemy in data.enemies:
			if enemy.hp > 0 and steps.get(enemy.pos, 999) < steps[player.pos] \
					and Catalog.reaches(data.cells, player.pos, enemy.pos, weapon.range):
				return {"kind": "attack", "id": enemy.id}
	var options = Dungeon.DIRECTIONS.duplicate()
	if player.id % 2 == 0:
		options.invert()
	if _cpu_expert(player):
		options = _cpu_best_first(options, player.pos, steps)
	for direction in options:
		var next = player.pos + direction
		if steps.get(next, 999) < steps[player.pos]:
			var enemy = _enemy_at(data, next)
			if enemy.empty():
				if _cpu_wait_before_move(player, data):
					return {"kind": "wait"}
				return {"kind": "move", "pos": next}
			return {"kind": "attack", "id": enemy.id}
	return {"kind": "wait"}


# Rolled once per floor so that a CPU sticks to one plan while it crosses the floor.
func _cpu_expert(player: Dictionary) -> bool:
	if cpu_level < CPU_EXPERT_LEVEL:
		return false
	if player.expert_floor != player.floor:
		player.expert_floor = player.floor
		player.expert = rng.randi_range(1, 100) <= CPU_EXPERT_CHANCES[cpu_level - CPU_EXPERT_LEVEL]
	return player.expert


func _cpu_pack_goal(player: Dictionary) -> int:
	return CPU_EXPERT_PACKS[cpu_level - CPU_EXPERT_LEVEL] if _cpu_expert(player) else 2


func _cpu_should_heal(player: Dictionary, data: Dictionary) -> bool:
	var weak = player.hp <= _max_hp(player) / 2
	if not _cpu_expert(player):
		return weak
	# Experts keep fighting while they can survive two more rounds, and heal once nobody can hit them.
	var threat = 0
	for enemy in data.enemies:
		if enemy.hp <= 0:
			continue
		var info = Catalog.ENEMIES[enemy.kind]
		if Catalog.reaches(data.cells, enemy.pos, player.pos, info.range):
			threat += max(1, enemy.power - _defense(player))
	return weak if threat == 0 else player.hp <= threat * 2


# Attacking costs a turn, so experts only finish off rivals or stop one who is about to take the open gate.
func _cpu_rival(player: Dictionary, data: Dictionary) -> int:
	if not _cpu_expert(player):
		return -1
	var gate_open = player.floor == floors.size() - 1 and not _boss_alive(data)
	var steps = Dungeon.distances(data.cells, data.exit)
	# Never hand over the gate when one more step wins the match.
	if gate_open and steps[player.pos] == 1:
		return -1
	for other in players:
		if not _pvp_allowed(player, other) \
				or not Catalog.reaches(data.cells, player.pos, other.pos, Catalog.gear(player.weapon).range):
			continue
		var deadly = other.hp <= max(1, _attack_power(player) - _defense(other))
		if deadly or (gate_open and steps[other.pos] < steps[player.pos]):
			return other.id
	return -1


# Turns needed to reach the goal from each tile, counting the turns spent destroying enemies on the way.
func _cpu_costs(player: Dictionary, data: Dictionary, goal: Vector2) -> Dictionary:
	var fights = {}
	for enemy in data.enemies:
		if enemy.hp > 0:
			fights[enemy.pos] = int(ceil(float(enemy.hp) / max(1, _attack_power(player) - enemy.def)))
	var costs = {goal: 0}
	var queue = [goal]
	while not queue.empty():
		var pos = queue.pop_front()
		var step = costs[pos] + 1 + fights.get(pos, 0)
		for direction in Dungeon.DIRECTIONS:
			var next = pos + direction
			if data.cells.has(next) and step < costs.get(next, 99999):
				costs[next] = step
				queue.append(next)
	return costs


func _cpu_best_first(options: Array, pos: Vector2, steps: Dictionary) -> Array:
	var best = options[0]
	for direction in options:
		if steps.get(pos + direction, 99999) < steps.get(pos + best, 99999):
			best = direction
	var sorted = options.duplicate()
	sorted.erase(best)
	sorted.push_front(best)
	return sorted


func _cpu_wants(player: Dictionary, item: Dictionary) -> bool:
	if item.kind == "pack":
		return player.packs < _cpu_pack_goal(player)
	return item.kind == "gear" and Catalog.score(item.gear) > Catalog.score(player[Catalog.gear(item.gear).slot])


# The exit, unless useful loot lies within a short walk.
func _cpu_goal(player: Dictionary, data: Dictionary) -> Vector2:
	var goal = data.exit
	var reach = Dungeon.distances(data.cells, player.pos, CPU_DETOUR)
	var closest = CPU_DETOUR + 1
	for item in data.loot:
		if reach.get(item.pos, closest) < closest and _cpu_wants(player, item):
			closest = reach[item.pos]
			goal = item.pos
	return goal


func _cpu_wait_before_move(player: Dictionary, data: Dictionary) -> bool:
	if cpu_level >= CPU_MOVE_CHANCES.size():
		return false
	for enemy in data.enemies:
		if enemy.hp > 0 and Dungeon.distance(player.pos, enemy.pos) == 1:
			return false
	return rng.randi_range(1, 100) > CPU_MOVE_CHANCES[cpu_level - CPU_MIN_LEVEL]
