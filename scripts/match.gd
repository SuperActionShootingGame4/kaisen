extends Reference

const Dungeon = preload("res://scripts/dungeon.gd")
const Catalog = preload("res://scripts/catalog.gd")
# A turn ends as soon as everyone has decided, or at the latest after TURN_MS.
# MIN_TURN_MS leaves time to see the moves when all decisions are instant, as while auto-walking.
const TURN_MS = 13000
const MIN_TURN_MS = 500
const MIN_DEPTH = 8
const MAX_DEPTH = 255
const MIN_TURNS = 1200
const TURNS_PER_FLOOR = 150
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
const LOG_LINES = 8
const CPU_DETOUR = 6

var floors = []
var names = ["P1", "P2", "P3", "P4"]
var characters = [0, 1, 2, 3]
var players = []
var order = []
var inputs = {}
var resolved = {}
# Slots of disconnected players; the others do not wait for them.
var absent = {}
var rng = RandomNumberGenerator.new()
var number = 0
var turn = 1
var turn_limit = MIN_TURNS
var deadline = 0
var winner = -1
var finished = false
var next_loot = 1000
var cpu_level = CPU_DEFAULT_LEVEL


func begin(depth: int, match_number: int, cpu_slots: Array, now: int, level: int = CPU_DEFAULT_LEVEL) -> bool:
	if depth < MIN_DEPTH or depth > MAX_DEPTH:
		return false
	number = match_number
	turn_limit = int(max(MIN_TURNS, depth * TURNS_PER_FLOOR))
	cpu_level = int(clamp(level, CPU_MIN_LEVEL, CPU_MAX_LEVEL))
	rng.randomize()
	for floor_number in range(1, depth + 1):
		var zones = Dungeon.generate_private(rng, floor_number) if floor_number <= Dungeon.PRIVATE_FLOORS else [Dungeon.generate(rng, floor_number, floor_number == depth)]
		if zones.empty() or zones[0].empty():
			return false
		floors.append(zones)
	for i in range(4):
		order.append(i)
		players.append({"id": i, "cpu": cpu_slots[i], "net": 0, "held": false,
			"floor": 0, "pos": floors[0][i].entry, "hp": MAX_HP,
			"gold": 10, "packs": 1, "seen": {}, "level": 1, "xp": 0, "leveled": false, "expert_floor": -1, "expert": false,
			"weapon": Catalog.START_WEAPON, "armor": Catalog.START_ARMOR, "bag": [],
			"facing": Vector2.DOWN, "motion": MOTION_IDLE, "strike": floors[0][i].entry,
			"note": "", "log": [], "hurt": 0})
	Dungeon.rng_shuffle(order, rng)
	deadline = now + TURN_MS
	return true


func submit(slot: int, match_number: int, input_turn: int, sequence: int, action: Dictionary, now: int) -> bool:
	if finished or match_number != number or input_turn != turn or now > deadline:
		return false
	if slot < 0 or slot >= players.size() or players[slot].hp <= 0 or players[slot].cpu:
		return false
	if inputs.has(slot) and sequence <= inputs[slot].sequence:
		return false
	var kind = action.get("kind", "")
	if not kind in ["think", "wait", "move", "attack", "pickup", "buy", "heal", "stairs", "equip", "drop"]:
		return false
	if kind == "move":
		var target = action.get("pos")
		if typeof(target) != TYPE_VECTOR2 or not Dungeon.DIRECTIONS.has(target - players[slot].pos):
			return false
	if kind in ["attack", "pickup"] and typeof(action.get("id")) != TYPE_INT:
		return false
	if kind in ["equip", "drop"] and (typeof(action.get("index")) != TYPE_INT or typeof(action.get("gear")) != TYPE_STRING):
		return false
	# "think" takes back an earlier choice: the player waits this turn unless another action follows.
	var decided = kind != "think"
	inputs[slot] = {"sequence": sequence, "action": action if decided else {"kind": "wait"}, "decided": decided}
	return true


# One entry per player: whether the turn no longer has to wait for that player.
func decisions() -> Array:
	var result = []
	for player in players:
		result.append(player.cpu or player.hp <= 0 or absent.has(player.id)
			or (inputs.has(player.id) and inputs[player.id].decided))
	return result


func _turn_over(now: int) -> bool:
	if now >= deadline:
		return true
	if now < deadline - TURN_MS + MIN_TURN_MS or decisions().has(false):
		return false
	# With every person disconnected, keep the slow pace so that they can come back in time.
	var people = 0
	var gone = 0
	for player in players:
		if not player.cpu:
			people += 1
			gone += int(absent.has(player.id))
	return people == 0 or gone < people


func advance(now: int) -> bool:
	if finished or not _turn_over(now):
		return false
	for player in players:
		player.motion = MOTION_IDLE
		player.note = ""
		player.hurt = 0
		player.leveled = false
		player.held = player.net > 0
		player.net = int(max(0, player.net - 1))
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
	resolved.clear()
	for slot in order:
		_resolve(slot)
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
			actors.append({"id": other.id, "pos": other.pos, "hp": other.hp, "max_hp": _max_hp(other), "npc": false,
				"attackable": _is_rival(player, other), "facing": other.facing, "motion": motion,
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
	var traps = []
	for trap in data.traps:
		if trap.revealed and known.has(trap.pos):
			traps.append({"pos": trap.pos, "kind": trap.kind})
	var standings = []
	for other in players:
		standings.append({"id": other.id, "floor": other.floor + 1, "alive": other.hp > 0, "cpu": other.cpu, "level": other.level})
	var weapon = Catalog.gear(player.weapon)
	var armor = Catalog.gear(player.armor)
	return {"names": names, "characters": characters, "number": number, "turn": turn, "milliseconds": max(0, deadline - now),
		"turn_limit": turn_limit,
		"order": order.duplicate(), "decided": decisions(), "slot": slot, "pos": player.pos, "hp": player.hp, "gold": player.gold,
		"max_hp": _max_hp(player), "weapon": player.weapon, "armor": player.armor, "bag": player.bag.duplicate(),
		"level": player.level, "xp": player.xp, "xp_next": Catalog.xp_to_next(player.level),
		"atk": _attack_power(player), "range": weapon.range, "def": armor.def, "stealth": armor.stealth,
		"packs": player.packs, "floor": depth + 1, "depth": floors.size(), "cells": view,
		"visible": current, "actors": actors, "loot": loot, "traps": traps, "players": standings,
		"entry": data.entry if known.has(data.entry) else null,
		"exit": data.exit if known.has(data.exit) else null,
		"shop": data.shop if current.has(data.shop) else null, "stock": data.stock if current.has(data.shop) else 0,
		"boss": _boss_alive(data), "cpu_level": cpu_level, "finished": finished, "winner": winner, "note": player.note, "log": player.log.duplicate(), "hurt": player.hurt}


func _zone(player: Dictionary) -> Dictionary:
	return floors[player.floor][_zone_index(player.id, player.floor)]


func _zone_index(slot: int, floor_index: int) -> int:
	return slot if floor_index < Dungeon.PRIVATE_FLOORS else 0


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
	player.log[-1].text += "  EXP+%d" % amount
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
	_say(player, "Lv%dに上昇  最大HP+%d%s" % [player.level, hp, " 攻撃+%d" % atk if atk > 0 else ""])


func _defense(player: Dictionary) -> int:
	return Catalog.gear(player.armor).def


func _stealthy(player: Dictionary) -> bool:
	return Catalog.gear(player.armor).stealth


static func _unit(offset: Vector2) -> Vector2:
	return Vector2(sign(offset.x), sign(offset.y))


func _is_rival(player: Dictionary, target: Dictionary) -> bool:
	return player.id != target.id and target.floor == player.floor and target.hp > 0


# Runs the input of one player; a player standing in the way may have been resolved earlier in the turn.
func _resolve(slot: int) -> void:
	if resolved.has(slot):
		return
	resolved[slot] = true
	if players[slot].hp > 0 and inputs.has(slot):
		_apply(players[slot], inputs[slot].action)


func _player_at(floor_index: int, pos: Vector2) -> Dictionary:
	for player in players:
		if player.hp > 0 and player.floor == floor_index and player.pos == pos:
			return player
	return {}


# Two players never share a tile. Whoever is about to walk on goes first, and players who walk into
# each other or meet someone idle trade places, so nobody can seal a one-tile corridor.
func _move(player: Dictionary, data: Dictionary, dest: Vector2) -> void:
	if player.held:
		_say(player, "ネットに絡まって動けない")
		return
	if Dungeon.distance(player.pos, dest) != 1 or not data.cells.has(dest) or not _enemy_at(data, dest).empty():
		_say(player, "移動できない")
		return
	var other = _player_at(player.floor, dest)
	if not other.empty():
		var plan = inputs[other.id].action if inputs.has(other.id) else {"kind": "wait"}
		var waiting = plan.kind == "wait" or (plan.kind == "move" and other.held)
		if plan.kind == "move" and not other.held and not resolved.has(other.id):
			if plan.pos == player.pos:
				resolved[other.id] = true
				waiting = true
			else:
				_resolve(other.id)
				if finished:
					return
				other = _player_at(player.floor, dest)
		if not other.empty():
			if not waiting:
				_say(player, "他のプレイヤーがいて進めない", other.id)
				return
			other.facing = player.pos - dest
			other.motion = MOTION_WALK
			other.pos = player.pos
			_say(other, "%sと入れ替わった" % names[player.id], player.id)
	player.facing = dest - player.pos
	player.motion = MOTION_WALK
	player.pos = dest
	if dest == data.exit and player.floor == floors.size() - 1:
		winner = player.id
		finished = true
		return
	for trap in data.traps:
		if trap.pos == dest:
			_spring(player, data, trap)
			return


func _spring(player: Dictionary, data: Dictionary, trap: Dictionary) -> void:
	trap.revealed = true
	match trap.kind:
		Catalog.TRAP_SHOCK:
			var amount = Catalog.shock_damage(player.floor + 1)
			_say(player, "電撃床で %d ダメージ" % amount)
			_damage(player, amount)
		Catalog.TRAP_NET:
			player.net = Catalog.NET_TURNS
			_say(player, "拘束ネット  %dターン移動不可" % Catalog.NET_TURNS)
		Catalog.TRAP_WARP:
			player.pos = _landing(data, player.floor)
			player.motion = MOTION_IDLE
			_say(player, "転送装置で飛ばされた")
		Catalog.TRAP_PIT:
			player.floor += 1
			player.pos = _landing(_zone(player), player.floor)
			player.motion = MOTION_IDLE
			_say(player, "落とし穴でB%dFへ落ちた" % (player.floor + 1))
			_damage(player, Catalog.PIT_DAMAGE)


func _is_free(data: Dictionary, floor_index: int, pos: Vector2) -> bool:
	for trap in data.traps:
		if trap.pos == pos:
			return false
	return pos != data.exit and _enemy_at(data, pos).empty() and _player_at(floor_index, pos).empty()


# The entry, or the nearest free tile when other players are still standing there.
func _arrival(data: Dictionary, floor_index: int) -> Vector2:
	for pos in Dungeon.distances(data.cells, data.entry):
		if _is_free(data, floor_index, pos):
			return pos
	return data.entry


# A random free tile in the half of the floor that is farther from the exit.
func _landing(data: Dictionary, floor_index: int) -> Vector2:
	var steps = Dungeon.distances(data.cells, data.exit)
	var options = []
	for pos in steps:
		if steps[pos] * 2 >= steps[data.entry] and _is_free(data, floor_index, pos):
			options.append(pos)
	return options[rng.randi_range(0, options.size() - 1)]


func _apply(player: Dictionary, action: Dictionary) -> void:
	var data = _zone(player)
	match action.kind:
		"move":
			_move(player, data, action.pos)
		"attack":
			_attack(player, data, action.id)
		"pickup":
			_pickup(player, data, action.id)
		"buy":
			if player.pos == data.shop and data.stock > 0 and player.gold >= 8:
				player.gold -= 8
				player.packs += 1
				data.stock -= 1
				_say(player, "回復パックを購入")
			else:
				_say(player, "購入できない")
		"heal":
			if player.packs > 0 and player.hp < _max_hp(player):
				player.packs -= 1
				player.hp = min(_max_hp(player), player.hp + Catalog.pack_heal(_max_hp(player)))
				_say(player, "HPを回復")
			else:
				_say(player, "回復できない")
		"stairs":
			if player.floor < floors.size() - 1 and player.pos == data.exit:
				var arrival = _arrival(floors[player.floor + 1][_zone_index(player.id, player.floor + 1)], player.floor + 1)
				player.floor += 1
				player.pos = arrival
				_say(player, "B%dFに到着" % (player.floor + 1))
			else:
				_say(player, "ここに下り階段はない")
		"equip":
			var index = action.index
			if index >= 0 and index < player.bag.size() and player.bag[index] == action.gear:
				var item = player.bag[index]
				var slot = Catalog.gear(item).slot
				player.bag[index] = player[slot]
				player[slot] = item
				player.hp = min(player.hp, _max_hp(player))
				_say(player, "%sを装備" % Catalog.gear(item).name)
			else:
				_say(player, "装備できない")
		"drop":
			var index = action.index
			if index >= 0 and index < player.bag.size() and player.bag[index] == action.gear:
				var item = player.bag[index]
				player.bag.remove(index)
				_drop_loot(data, player.pos, "gear", 1, item)
				_say(player, "%sを捨てた" % Catalog.gear(item).name)
			else:
				_say(player, "捨てられない")


func _attack(player: Dictionary, data: Dictionary, id: int) -> void:
	var weapon = Catalog.gear(player.weapon)
	if id >= 0 and id < players.size():
		var target = players[id]
		if _is_rival(player, target):
			if Catalog.reaches(data.cells, player.pos, target.pos, weapon.range):
				_set_attack_motion(player, target.pos)
				var amount = max(1, _attack_power(player) - _defense(target))
				_log(target, "%sから %d ダメージ" % [names[player.id], amount], player.id)
				_damage(target, amount)
				_say(player, "%sに %d ダメージ" % [names[id], amount], id)
				return
		_say(player, "攻撃対象が射程外")
		return
	for enemy in data.enemies:
		if enemy.id == id and enemy.hp > 0 and Catalog.reaches(data.cells, player.pos, enemy.pos, weapon.range):
			_set_attack_motion(player, enemy.pos)
			var amount = max(1, _attack_power(player) - enemy.def)
			enemy.hp = max(0, enemy.hp - amount)
			enemy.hurt += amount
			var name = Catalog.ENEMIES[enemy.kind].name
			if enemy.hp == 0:
				_say(player, "%sを撃破" % name)
				_gain_xp(player, enemy.xp)
				_enemy_drops(data, enemy, player.floor + 1)
			else:
				_say(player, "%sに %d ダメージ" % [name, amount])
			return
	_say(player, "攻撃対象が射程外")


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
				_say(player, "回復パック ×%d を回収" % item.amount)
			elif item.kind == "gear":
				if player.bag.size() >= Catalog.BAG_LIMIT:
					_say(player, "所持品がいっぱい")
					return
				player.bag.append(item.gear)
				_say(player, "%sを回収" % Catalog.gear(item.gear).name)
			else:
				player.gold += item.amount
				_say(player, "%d G を回収" % item.amount)
			data.loot.remove(i)
			return
	_say(player, "足元に物資がない")


# The note shows the latest result in the status card; the log keeps the last few of them.
func _say(player: Dictionary, text: String, slot: int = -1) -> void:
	player.note = text
	_log(player, text, slot)


func _log(player: Dictionary, text: String, slot: int = -1) -> void:
	append_log(player.log, {"text": "T%d  %s" % [turn, text], "slot": slot})


static func append_log(entries: Array, line: Dictionary) -> void:
	entries.append(line)
	while entries.size() > LOG_LINES:
		entries.pop_front()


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
		_say(player, "脱落")
		for other in players:
			if other.id != player.id:
				_log(other, "%sが脱落" % names[player.id], player.id)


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
			var key = Vector2(player.floor, _zone_index(slot, player.floor))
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
		_say(target, "%sに %d G を盗まれた" % [info.name, taken])
	var amount = int(max(1, enemy.power - _defense(target)))
	_log(target, "%sから %d ダメージ" % [info.name, amount])
	_damage(target, amount)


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
	var steps = _cpu_costs(player, data, goal) if _cpu_expert(player) else Dungeon.distances(_cpu_cells(player, data), goal)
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


# CPU players know as much about traps as everyone else: they only avoid the revealed ones.
func _cpu_cells(player: Dictionary, data: Dictionary) -> Dictionary:
	var cells = data.cells.duplicate()
	for trap in data.traps:
		if trap.revealed and trap.pos != player.pos:
			cells.erase(trap.pos)
	return cells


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
		if not _is_rival(player, other) \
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
	var cells = _cpu_cells(player, data)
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
	var reach = Dungeon.distances(_cpu_cells(player, data), player.pos, CPU_DETOUR)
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
