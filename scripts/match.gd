extends Reference

const Dungeon = preload("res://scripts/dungeon.gd")
const Catalog = preload("res://scripts/catalog.gd")
# A turn ends as soon as everyone has decided, or at the latest after turn_ms.
# The time is chosen before each match in steps of TURN_STEP_SECONDS.
const MIN_TURN_SECONDS = 5
const MAX_TURN_SECONDS = 255
const TURN_STEP_SECONDS = 5
const DEFAULT_TURN_SECONDS = 25
# MIN_TURN_MS leaves time to see the moves when all decisions are instant, as while auto-walking.
const MIN_TURN_MS = 500
const MIN_PLAYERS = 1
const MAX_PLAYERS = 16
const DEFAULT_PLAYERS = 4
const MIN_DEPTH = 8
const MAX_DEPTH = 255
const MIN_TURNS = 1200
const TURNS_PER_FLOOR = 150
const Rules = preload("res://scripts/enemy_rules.gd")
const Book = preload("res://scripts/bestiary.gd")
const MAX_HP = Catalog.BASE_HP
const STAT_ROLL = 200
const SEARCH_RADIUS = 2
const REGEN_INTERVAL = 20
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
var names = []
var characters = range(MAX_PLAYERS)
var players = []
var order = []
var rotation = []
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
var turn_ms = DEFAULT_TURN_SECONDS * 1000


static func valid_turn_seconds(seconds) -> bool:
	return typeof(seconds) == TYPE_INT and seconds >= MIN_TURN_SECONDS and seconds <= MAX_TURN_SECONDS \
		and seconds % TURN_STEP_SECONDS == 0


func begin(depth: int, match_number: int, cpu_slots: Array, now: int, level: int = CPU_DEFAULT_LEVEL,
		turn_seconds: int = DEFAULT_TURN_SECONDS) -> bool:
	if depth < MIN_DEPTH or depth > MAX_DEPTH:
		return false
	var count = cpu_slots.size()
	if count < MIN_PLAYERS or count > MAX_PLAYERS:
		return false
	number = match_number
	while names.size() < count:
		names.append("P%d" % (names.size() + 1))
	turn_limit = int(max(MIN_TURNS, depth * TURNS_PER_FLOOR))
	cpu_level = int(clamp(level, CPU_MIN_LEVEL, CPU_MAX_LEVEL))
	turn_ms = (turn_seconds if valid_turn_seconds(turn_seconds) else DEFAULT_TURN_SECONDS) * 1000
	rng.randomize()
	for floor_number in range(1, depth + 1):
		var zones = Dungeon.generate_private(rng, floor_number, count) if floor_number <= Dungeon.PRIVATE_FLOORS else [Dungeon.generate(rng, floor_number, floor_number == depth)]
		if zones.empty() or zones[0].empty():
			return false
		floors.append(zones)
	for i in range(count):
		rotation.append(i)
		players.append({"id": i, "cpu": cpu_slots[i], "net": 0, "held": false, "fear_turn": 0,
			"floor": 0, "pos": floors[0][i].entry, "hp": MAX_HP,
			"str": 1, "int": 1, "con": 1, "wil": 1,
			"agi": 1, "dex": 1, "luck": 1, "per": 1,
			"gold": 10, "packs": 1, "effects":{}, "kills":[], "rust":0, "wear":0, "seen": {}, "level": 1, "xp": 0, "leveled": false, "expert_floor": -1, "expert": false,
			"weapon": Catalog.START_WEAPON, "armor": Catalog.START_ARMOR, "bag": [],
			"facing": Vector2.DOWN, "motion": MOTION_IDLE, "strike": floors[0][i].entry,
			"note": "", "log": [], "hurt": 0, "points": 0, "hp_growth": 0, "max_sp": Catalog.MAX_SP,
			"sp": Catalog.MAX_SP, "skill": Catalog.SKILL_IDS[rng.randi_range(0, Catalog.SKILL_IDS.size() - 1)]})
		# Character creation: the bonus points land on random stats, and a higher CON starts with more HP.
		var player = players[-1]
		var bonus = {}
		for _point in range(Catalog.BONUS_POINTS):
			var key = Catalog.STAT_KEYS[rng.randi_range(0, Catalog.STAT_KEYS.size() - 1)]
			player[key] += 1
			bonus[key] = bonus.get(key, 0) + 1
		player.hp = _max_hp(player)
		var parts = []
		for key in Catalog.STAT_KEYS:
			if bonus.has(key):
				parts.append("%s+%d" % [key.to_upper(), bonus[key]])
		_log(player, "初期ボーナス  " + PoolStringArray(parts).join(" "))
	Dungeon.rng_shuffle(rotation, rng)
	_set_initiative()
	deadline = now + turn_ms
	return true


# Keep the rotating tie-break order independent of the initiative rolls.
func _set_initiative() -> void:
	var first = []
	var rest = []
	for slot in rotation:
		var player = players[slot]
		if player.hp > 0 and _roll(Catalog.dodge_roll(_stat(player,"agi"))):
			first.append(slot)
		else:
			rest.append(slot)
	order = first + rest


func submit(slot: int, match_number: int, input_turn: int, sequence: int, action: Dictionary, now: int) -> bool:
	if finished or match_number != number or input_turn != turn or now > deadline:
		return false
	if slot < 0 or slot >= players.size() or players[slot].hp <= 0 or players[slot].cpu:
		return false
	if inputs.has(slot) and sequence <= inputs[slot].sequence:
		return false
	var kind = action.get("kind", "")
	if not kind in ["think", "wait", "move", "attack", "pickup", "buy", "heal", "stairs", "equip", "drop", "sell", "craft", "disarm", "skill"]:
		return false
	if kind == "skill" and not (typeof(action.get("dir")) == TYPE_VECTOR2 and Dungeon.NEIGHBORS.has(action.dir)):
		return false
	if kind in ["move", "disarm"]:
		var target = action.get("pos")
		var directions = Dungeon.NEIGHBORS if kind == "move" else Dungeon.DIRECTIONS
		if typeof(target) != TYPE_VECTOR2 or not directions.has(target - players[slot].pos):
			return false
	if kind in ["attack", "pickup"] and typeof(action.get("id")) != TYPE_INT:
		return false
	if kind in ["equip", "drop", "sell", "craft"] and (typeof(action.get("index")) != TYPE_INT or typeof(action.get("gear")) != TYPE_STRING):
		return false
	# "think" takes back an earlier choice: the player waits this turn unless another action follows.
	var decided = kind != "think"
	inputs[slot] = {"sequence": sequence, "action": action if decided else {"kind": "wait"}, "decided": decided}
	return true


# One entry per player: whether the turn no longer has to wait for that player.
func decisions() -> Array:
	var result = []
	for player in players:
		# A player with stat points to spend is not done until they are spent.
		result.append(player.cpu or player.hp <= 0 or absent.has(player.id)
			or (inputs.has(player.id) and inputs[player.id].decided and player.points == 0))
	return result


func _turn_over(now: int) -> bool:
	if now >= deadline:
		return true
	if now < deadline - turn_ms + MIN_TURN_MS or decisions().has(false):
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
	# Points still unspent when the turn ends go to random stats.
	for player in players:
		if player.hp > 0:
			_grow_randomly(player, "時間切れ  ")
	for player in players:
		player.motion = MOTION_IDLE
		player.note = ""
		player.hurt = 0
		if _is_ghost(player) and turn >= player.ghost_until:
			_vanish(player)
		player.leveled = false
		for key in player.effects.keys():
			if player.effects[key] < turn:
				player.effects.erase(key)
		if player.hp > 0:
			Rules.new(self,_zone(player)).start_turn(player)
			# Draining enemies stop the regeneration while their effect lasts.
			if turn % Catalog.SP_INTERVAL == 0 and not Rules.has(player,"drain",turn):
				player.sp = int(min(player.max_sp, player.sp + 1))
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
	if turn % REGEN_INTERVAL == 0:
		for player in players:
			if player.hp > 0 and player.hp < _max_hp(player) and not Rules.has(player,"noheal",turn):
				var restored = int(min(_max_hp(player) - player.hp, Catalog.regen(player.con)))
				player.hp += restored
				_log(player, "自然回復 HP+%d" % restored)
	if _alive_count() == 0 or turn >= turn_limit:
		finished = true
		return true
	turn += 1
	rotation.append(rotation.pop_front())
	_set_initiative()
	inputs.clear()
	deadline = now + turn_ms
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
	var rules = Rules.new(self,data)
	var sight = _sight(player)
	for y in range(Dungeon.HEIGHT):
		for x in range(Dungeon.WIDTH):
			var cell = Vector2(x, y)
			if Dungeon.visible(data.cells, player.pos, cell, sight):
				current[cell] = true
				known[cell] = data.cells.has(cell)
			if known.has(cell):
				view[cell] = known[cell]
	var actors = []
	for other in players:
		if other.hp > 0 and other.floor == depth and _zone_index(other.id, depth) == _zone_index(slot, depth) \
				and data.cells.has(other.pos) and current.has(other.pos):
			var motion = other.motion
			if motion == MOTION_WALK and not current.has(other.pos - other.facing):
				motion = MOTION_IDLE
			actors.append({"id": other.id, "pos": other.pos, "hp": other.hp, "max_hp": _max_hp(other), "npc": false,
				"attackable": _is_rival(player, other), "facing": other.facing, "motion": motion,
				"strike": other.strike, "weapon": other.weapon, "armor": other.armor, "hurt": other.hurt,
				"level": other.level, "leveled": other.leveled, "ghost": _is_ghost(other)})
	for enemy in data.enemies:
		# Enemies destroyed this turn stay in the snapshot once so clients can show the explosion.
		if (enemy.hp > 0 or enemy.hurt > 0) and current.has(enemy.pos):
			if not rules.reveal(player,enemy) and not enemy.gate:
				continue
			var info = Book.info(enemy.kind)
			actors.append({"id": enemy.id, "pos": enemy.pos, "hp": enemy.hp, "npc": true,
				"kind": enemy.kind, "max_hp": enemy.max_hp, "power": enemy.power, "def": rules.defense(enemy), "xp": enemy.xp,
				"attackable": enemy.hp > 0, "dead": enemy.hp <= 0, "facing": enemy.facing,
				"motion": enemy.motion, "from": enemy.from, "strike": enemy.strike, "hurt": enemy.hurt,
				"gate": enemy.gate, "agi": rules.enemy_agi(enemy), "ranged": info.range > 1})
	var loot = []
	for item in data.loot:
		if current.has(item.pos):
			loot.append(item)
	var traps = []
	for trap in data.traps:
		if (trap.revealed or trap.get("owner", -1) == slot) and known.has(trap.pos):
			traps.append({"pos": trap.pos, "kind": trap.kind})
	var fields = []
	for patch in data.get("areas",[]):
		if patch.until >= turn:
			for cell in current:
				if data.cells.has(cell) and Dungeon.distance(patch.pos,cell)<=patch.radius:
					fields.append({"pos":cell,"kind":patch.kind})
	for e in data.enemies:
		if e.hp<=0:
			continue
		if e.charge>0 and e.has("aim") and current.has(e.aim):
			fields.append({"pos":e.aim,"kind":"warning"})
		if e.hidden and current.has(e.pos) and e.kind in [32,190] and not e.gate:
			fields.append({"pos":e.pos,"kind":"vendor" if e.kind==32 else "bait"})
	for blast in data.get("blasts", []):
		if blast.until >= turn:
			for cell in blast.cells:
				if current.has(cell):
					fields.append({"pos": cell, "kind": "blast"})
	for pos in data.get("grass",[]):
		if current.has(pos):
			fields.append({"pos":pos,"kind":"grass"})
	var standings = []
	for other in players:
		standings.append({"id": other.id, "floor": other.floor + 1, "alive": other.hp > 0, "cpu": other.cpu, "level": other.level})
	var weapon = Catalog.gear(player.weapon)
	return {"names": names, "characters": characters, "number": number, "turn": turn, "milliseconds": max(0, deadline - now),
		"turn_ms": turn_ms, "turn_limit": turn_limit,
		"order": order.duplicate(), "decided": decisions(), "slot": slot, "pos": player.pos, "hp": player.hp, "gold": player.gold,
		"max_hp": _max_hp(player), "weapon": player.weapon, "armor": player.armor, "bag": player.bag.duplicate(),
		"level": player.level, "xp": player.xp, "xp_next": Catalog.xp_to_next(player.level),
		"str": player.str, "int": player.int, "con": player.con, "wil": player.wil,
		"weight": _weight(player), "capacity": _capacity(player), "price": Catalog.pack_price(player.wil),
		"accuracy": _accuracy(player), "critical": _critical(player), "melee": _melee_bonus(player),
		"agi": player.agi, "dex": player.dex, "luck": player.luck, "per": player.per,
		"atk": _attack_power(player), "range": weapon.range, "def": _defense(player), "stealth": _stealthy(player),
		"packs": player.packs, "floor": depth + 1, "depth": floors.size(), "cells": view,
		"sp": player.sp, "max_sp": player.max_sp, "skill": player.skill, "guard": Rules.has(player,"guard",turn), "points": player.points,
		"ghost": player.ghost_until - turn if _is_ghost(player) else 0,
		"sight": sight, "fields":fields, "hack":_hack(player), "visible": current, "actors": actors, "loot": loot, "traps": traps, "players": standings,
		"entry": data.entry if known.has(data.entry) else null,
		"exit": data.exit if known.has(data.exit) else null,
		"shop": data.shop if current.has(data.shop) else null, "stock": data.stock if current.has(data.shop) else 0,
		"boss": _boss_alive(data), "cpu_level": cpu_level, "finished": finished, "winner": winner, "note": player.note, "log": player.log.duplicate(), "hurt": player.hurt}


func _zone(player: Dictionary) -> Dictionary:
	return floors[player.floor][_zone_index(player.id, player.floor)]


func _zone_index(slot: int, floor_index: int) -> int:
	return slot if floor_index < Dungeon.PRIVATE_FLOORS else 0


func _stat(p, key):
	var value = Rules.stat(p,key,turn)
	if Rules.has(p,"curse",turn):
		value = int(value/2)
	return int(value*(100-p.get("erosion",0))/100)


func _sight(player):
	if Rules.has(player,"blind",turn):
		return 1
	return int(max(1, Dungeon.sight_range(_stat(player,"per")) - (2 if Rules.has(player,"spam",turn) else 0)))


# The chance in percent that the hack skill succeeds.
func _hack(p):
	if Rules.has(p,"nohack",turn):
		return 0
	return int(clamp(Catalog.hack_chance(_stat(p,"int")) - (10 if Rules.has(p,"noise",turn) else 0), 0, 100))


func _weight(player: Dictionary) -> int:
	var total = Catalog.weight(player.weapon) + Catalog.weight(player.armor)
	for id in player.bag:
		total += Catalog.weight(id)
	return total * (2 if Rules.has(player,"heavy",turn) else 1)


func _capacity(player: Dictionary) -> int:
	return Catalog.capacity(player.str)


func _can_carry(player: Dictionary, id: String) -> bool:
	return player.bag.size() < Catalog.BAG_LIMIT and _weight(player) + Catalog.weight(id) <= _capacity(player)


func _melee_bonus(player: Dictionary) -> int:
	return Catalog.melee_bonus(player.str)


func _accuracy(player: Dictionary) -> int:
	if Rules.has(player,"smoke",turn):
		return 50
	var penalty = 30 if Rules.has(player,"paper",turn) else 0
	return Catalog.accuracy(_stat(player,"dex")) - penalty


func _critical(player: Dictionary) -> int:
	return 0 if player.fear_turn == turn else Catalog.critical_roll(_stat(player,"dex"), _stat(player,"wil"))


func _max_hp(player: Dictionary) -> int:
	if _is_ghost(player):
		return Catalog.GHOST_HP
	return MAX_HP + Catalog.hp_bonus(player.con) + (0 if Rules.has(player,"emp",turn) else Catalog.gear(player.armor).hp) + player.hp_growth


func _attack_power(player: Dictionary) -> int:
	var weapon = Catalog.gear(player.weapon)
	var base = 0 if Rules.has(player,"weapon",turn) or Rules.has(player,"emp",turn) else weapon.atk
	var power = base + Catalog.level_atk(player.level) + (0 if weapon.fx == "shot" else _melee_bonus(player))
	return int(max(1,power-player.wear-(2 if Rules.has(player,"weak_atk",turn) else 0)))


func _gain_xp(player: Dictionary, amount: int) -> void:
	if player.level >= Catalog.MAX_LEVEL:
		return
	var before = player.level
	var old_hp = _max_hp(player)
	var old_atk = _attack_power(player)
	player.xp += amount
	player.note += "  EXP+%d" % amount
	player.log[-1].text += "  EXP+%d" % amount
	var sp_gain = 0
	while player.level < Catalog.MAX_LEVEL and player.xp >= Catalog.xp_to_next(player.level):
		player.xp -= Catalog.xp_to_next(player.level)
		player.level += 1
		# The stats as they stand decide how much HP and SP the level adds.
		player.hp_growth += Catalog.level_hp_gain(_stat(player, "con"))
		sp_gain += Catalog.level_sp_gain(_stat(player, "int"), _stat(player, "wil"))
	player.max_sp += sp_gain
	player.sp += sp_gain
	if player.level == Catalog.MAX_LEVEL:
		player.xp = 0
	if player.level == before:
		return
	# Stat points wait for the player's pick; CPUs pick at random at once.
	player.points += player.level - before
	if player.cpu:
		_grow_randomly(player, "")
	var hp = _max_hp(player) - old_hp
	var atk = _attack_power(player) - old_atk
	player.hp += hp
	player.leveled = true
	_say(player, "Lv%dに上昇  最大HP+%d%s%s%s" % [player.level, hp, " 最大SP+%d" % sp_gain if sp_gain > 0 else "",
		" 攻撃+%d" % atk if atk > 0 else "",
		"  上げる能力を選択" if player.points > 0 else ""])


# Spends one of the player's stat points on a stat. Takes no turn; the player's own pick comes through here.
func grow(slot: int, match_number: int, key: String) -> bool:
	if finished or match_number != number or slot < 0 or slot >= players.size():
		return false
	var player = players[slot]
	if player.hp <= 0 or player.points <= 0 or not key in Catalog.STAT_KEYS:
		return false
	_raise(player, key, "")
	return true


func _raise(player: Dictionary, key: String, reason: String) -> void:
	var old_hp = _max_hp(player)
	player[key] += Catalog.LEVEL_POINTS
	player.points -= 1
	# A higher CON raises the maximum HP, and the current HP with it.
	player.hp += int(max(0, _max_hp(player) - old_hp))
	_log(player, "%s%s+%d" % [reason, key.to_upper(), Catalog.LEVEL_POINTS])


func _grow_randomly(player: Dictionary, reason: String) -> void:
	while player.points > 0:
		_raise(player, Catalog.STAT_KEYS[rng.randi_range(0, Catalog.STAT_KEYS.size() - 1)], reason)


func _defense(player: Dictionary) -> int:
	return 0 if Rules.has(player,"emp",turn) else int(max(0,Catalog.gear(player.armor).def-player.rust))


func _stealthy(player: Dictionary) -> bool:
	return not Rules.has(player,"emp",turn) and Catalog.gear(player.armor).stealth


static func _unit(offset: Vector2) -> Vector2:
	return Vector2(sign(offset.x), sign(offset.y))


func _is_rival(player: Dictionary, target: Dictionary) -> bool:
	return player.id != target.id and target.floor == player.floor and target.hp > 0 \
		and _zone_index(player.id, player.floor) == _zone_index(target.id, target.floor)


# Runs the input of one player; a player standing in the way may have been resolved earlier in the turn.
func _resolve(slot: int) -> void:
	if resolved.has(slot):
		return
	resolved[slot] = true
	if players[slot].hp > 0 and inputs.has(slot):
		_apply(players[slot], inputs[slot].action)


# The living player on that tile in the zone the given slot uses on that floor.
func _player_at(floor_index: int, pos: Vector2, slot: int) -> Dictionary:
	var zone = _zone_index(slot, floor_index)
	for player in players:
		if player.hp > 0 and player.floor == floor_index and player.pos == pos and _zone_index(player.id, floor_index) == zone:
			return player
	return {}


# Two players never share a tile. Whoever is about to walk on goes first, and players who walk into
# each other or meet someone idle trade places, so nobody can seal a one-tile corridor.
func _move(player: Dictionary, data: Dictionary, dest: Vector2) -> void:
	if player.held:
		_say(player, "ネットに絡まって動けない")
		return
	if dest == data.exit and _boss_alive(data):
		_say(player, "★の敵を倒すと出口が開く")
		return
	var blocker = _enemy_at(data,dest)
	if not blocker.empty() and blocker.hidden:
		Rules.new(self,data).contact(blocker,player)
		return
	if not Dungeon.can_step(data.cells, player.pos, dest) or not blocker.empty():
		_say(player, "移動できない")
		return
	var other = _player_at(player.floor, dest, player.id)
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
				other = _player_at(player.floor, dest, player.id)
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
			break
	if player.hp > 0:
		_search_traps(player)


func _roll(stat: int) -> bool:
	return rng.randi_range(1, STAT_ROLL) <= stat


func _search_traps(player: Dictionary) -> void:
	var data = _zone(player)
	for trap in data.traps:
		var distance = Dungeon.distance(player.pos, trap.pos)
		if trap.revealed or distance == 0 or distance > SEARCH_RADIUS:
			continue
		if Dungeon.visible(data.cells, player.pos, trap.pos, SEARCH_RADIUS) and _roll(Catalog.notice_roll(_stat(player,"per"))):
			trap.revealed = true
			_log(player, "PER！%sを発見" % Catalog.TRAPS[trap.kind].name)


func _spring(player: Dictionary, data: Dictionary, trap: Dictionary) -> void:
	trap.revealed = true
	var lucky = _roll(Catalog.luck_roll(_stat(player,"luck")))
	if lucky and trap.kind != Catalog.TRAP_PIT:
		_say(player, "LUCK！%sを回避" % Catalog.TRAPS[trap.kind].name)
		return
	match trap.kind:
		"snare","seeker":
			data.traps.erase(trap)
			if trap.kind=="snare":
				player.net = 1
			_say(player,Catalog.TRAPS[trap.kind].name+"が作動")
			_damage(player,1 if trap.kind=="snare" else 8)
		"mine":
			# A mine leaves a quarter of the HP, rounded down: at 3 HP or less it is fatal.
			data.traps.erase(trap)
			var amount = player.hp - int(player.hp / 4)
			_say(player, "地雷が爆発  %dダメージ" % amount)
			if trap.has("owner") and trap.owner != player.id:
				_log(players[trap.owner], "%sが地雷を踏んだ" % names[player.id], player.id)
			_damage(player, amount)
		Catalog.TRAP_SHOCK:
			var amount = Catalog.shock_damage(player.floor + 1)
			if Rules.has(player,"wet",turn) or Rules.new(self,data).area_at(player.pos,"wet"):
				amount *= 2
			_say(player, "電撃床で %d ダメージ" % amount)
			_damage(player, amount)
		Catalog.TRAP_NET:
			if _roll(Catalog.resist_roll(_stat(player,"con"))):
				_say(player, "CON！拘束に抵抗")
				return
			player.net = Catalog.NET_TURNS
			_say(player, "拘束ネット  %dターン移動不可" % Catalog.NET_TURNS)
		Catalog.TRAP_WARP:
			player.pos = _landing(data, player.floor, player.id)
			player.motion = MOTION_IDLE
			_say(player, "転送装置で飛ばされた")
		Catalog.TRAP_PIT:
			player.floor += 1
			player.rust = 0
			player.wear = 0
			player.pos = _landing(_zone(player), player.floor, player.id)
			player.motion = MOTION_IDLE
			if lucky:
				_say(player, "LUCK！暴走リフトで無傷で%dFへ" % (player.floor + 1))
			else:
				_say(player, "暴走リフトで%dFへ突き上げられた" % (player.floor + 1))
				_damage(player, Catalog.PIT_DAMAGE)
		Catalog.TRAP_HOLE:
			# Holes never appear on 1F, so there is always a floor below.
			player.floor = max(0, player.floor - 1)
			player.rust = 0
			player.wear = 0
			player.pos = _landing(_zone(player), player.floor, player.id)
			player.motion = MOTION_IDLE
			_say(player, "落とし穴で%dFへ落ちた" % (player.floor + 1))
			_damage(player, Catalog.HOLE_DAMAGE)


func _is_free(data: Dictionary, floor_index: int, pos: Vector2, slot: int) -> bool:
	for trap in data.traps:
		if trap.pos == pos:
			return false
	return pos != data.exit and _enemy_at(data, pos).empty() and _player_at(floor_index, pos, slot).empty()


# The entry, or the nearest free tile when other players are still standing there.
func _arrival(data: Dictionary, floor_index: int, slot: int) -> Vector2:
	for pos in Dungeon.distances(data.cells, data.entry):
		if _is_free(data, floor_index, pos, slot):
			return pos
	return data.entry


# A random free tile in the half of the floor that is farther from the exit.
func _landing(data: Dictionary, floor_index: int, slot: int) -> Vector2:
	var steps = Dungeon.distances(data.cells, data.exit)
	var options = []
	for pos in steps:
		if steps[pos] * 2 >= steps[data.entry] and _is_free(data, floor_index, pos, slot):
			options.append(pos)
	if options.empty():
		return _arrival(data,floor_index,slot)
	return options[rng.randi_range(0, options.size() - 1)]


func _apply(player: Dictionary, action: Dictionary) -> void:
	var data = _zone(player)
	if Rules.new(self,data).intercept(player,action):
		return
	match action.kind:
		"move":
			_move(player, data, action.pos)
		"attack":
			_attack(player, data, action.id)
		"pickup":
			_pickup(player, data, action.id)
		"skill":
			_use_skill(player, data, action.dir)
		"disarm":
			for trap in data.traps:
				if (trap.revealed or trap.get("owner", -1) == player.id) and trap.pos == action.pos \
						and Dungeon.distance(player.pos, trap.pos) == 1:
					if _roll(Catalog.disarm_roll(_stat(player,"dex"))):
						data.traps.erase(trap)
						_say(player, "罠を解除")
					else:
						_say(player, "罠の解除に失敗")
					return
			_say(player, "解除できる罠がない")
		"sell", "craft":
			var index = action.index
			if player.pos != data.shop or index < 0 or index >= player.bag.size() or player.bag[index] != action.gear:
				_say(player, "取引できない")
				return
			if action.kind == "craft":
				if not _roll(Catalog.craft_roll(_stat(player,"int"))):
					_say(player, "作成失敗。素材は残った")
					return
				player.packs += 1
				_say(player, "%sから回復パックを作成" % Catalog.gear(action.gear).name)
			else:
				var value = Catalog.sell_price(action.gear, player.wil)
				player.gold += value
				_say(player, "%sを%d Gで売却" % [Catalog.gear(action.gear).name, value])
			player.bag.remove(index)
		"buy":
			if player.pos == data.shop and data.stock > 0 and player.gold >= Catalog.pack_price(player.wil):
				player.gold -= Catalog.pack_price(player.wil)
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
			if player.floor < floors.size() - 1 and player.pos == data.exit and not _boss_alive(data):
				var arrival = _arrival(floors[player.floor + 1][_zone_index(player.id, player.floor + 1)], player.floor + 1, player.id)
				player.floor += 1
				player.pos = arrival
				player.rust = 0
				player.wear = 0
				_say(player, "%dFに到着" % (player.floor + 1))
			else:
				_say(player, "ここに上り階段はない")
		"equip":
			var index = action.index
			if index >= 0 and index < player.bag.size() and player.bag[index] == action.gear:
				var item = player.bag[index]
				if player.str < Catalog.required_str(item):
					_say(player, "装備にはSTR%dが必要" % Catalog.required_str(item))
					return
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


func _hit(player: Dictionary, defense: int) -> Dictionary:
	var critical = _roll(_critical(player))
	var damage = int(max(1, _attack_power(player) - defense))
	return {"amount": damage * 2 if critical else damage, "prefix": "会心！" if critical else ""}


func _missed(player: Dictionary, pos: Vector2) -> bool:
	_set_attack_motion(player, pos)
	if (Rules.has(player,"spam",turn) and _roll(40)) or (Catalog.gear(player.weapon).fx == "shot" and not _roll(_accuracy(player) * 2)):
		_say(player, "射撃が外れた")
		return true
	return false


func _attack(player: Dictionary, data: Dictionary, id: int) -> void:
	var weapon = Catalog.gear(player.weapon)
	if id >= 0 and id < players.size():
		var target = players[id]
		if _is_rival(player, target):
			if Catalog.reaches(data.cells, player.pos, target.pos, min(weapon.range,_sight(player))):
				_strike_rival(player, target)
				return
		_say(player, "攻撃対象が射程外")
		return
	for enemy in data.enemies:
		if enemy.id == id and enemy.hp > 0 and Dungeon.visible(data.cells,player.pos,enemy.pos,_sight(player)) and Catalog.reaches(data.cells, player.pos, enemy.pos, weapon.range):
			Rules.new(self,data).attack(player,enemy)
			return
	_say(player, "攻撃対象が射程外")


# One attack on another player, already known to be in reach.
func _strike_rival(player: Dictionary, target: Dictionary) -> void:
	if _missed(player, target.pos):
		_log(target, "%sの射撃が外れた" % names[player.id], player.id)
		return
	if _roll(Catalog.dodge_roll(_stat(target,"agi"))):
		_log(target, "%sの攻撃を回避" % names[player.id], player.id)
		_say(player, "%sに回避された" % names[target.id], target.id)
		return
	if _is_ghost(target):
		_log(target, "%sの攻撃がすり抜けた" % names[player.id], player.id)
		_say(player, "攻撃が%sをすり抜けた" % names[target.id], target.id)
		return
	var hit = _hit(player, _defense(target))
	_log(target, hit.prefix + "%sから %d ダメージ" % [names[player.id], hit.amount], player.id)
	_damage(target, hit.amount)
	_say(player, hit.prefix + "%sに %d ダメージ" % [names[target.id], hit.amount], target.id)


# Whether a skill attack aimed at the tile finds an enemy or a rival there.
func _has_target(player: Dictionary, data: Dictionary, pos: Vector2) -> bool:
	if not _enemy_at(data, pos).empty():
		return true
	var other = _player_at(player.floor, pos, player.id)
	return not other.empty() and _is_rival(player, other)


func _strike_at(player: Dictionary, data: Dictionary, pos: Vector2) -> void:
	var enemy = _enemy_at(data, pos)
	if not enemy.empty():
		Rules.new(self,data).attack(player, enemy)
		return
	var other = _player_at(player.floor, pos, player.id)
	if not other.empty() and _is_rival(player, other):
		_strike_rival(player, other)


# The tiles a skill would strike: every touching tile for the whirl, the nearest target in line for the shot.
func _skill_targets(player: Dictionary, data: Dictionary, direction: Vector2) -> Array:
	var tiles = []
	if player.skill == "whirl":
		for step in Dungeon.NEIGHBORS:
			var pos = player.pos + step
			if Catalog.reaches(data.cells, player.pos, pos, 1) and _has_target(player, data, pos):
				tiles.append(pos)
	elif player.skill == "hack":
		# The nearest machine or program straight ahead, within the weapon's reach.
		var reach = Catalog.gear(player.weapon).range
		for distance in range(1, reach + 1):
			var pos = player.pos + direction * distance
			if not Catalog.reaches(data.cells, player.pos, pos, reach) \
					or not Dungeon.visible(data.cells, player.pos, pos, _sight(player)):
				break
			var enemy = _enemy_at(data, pos)
			if not enemy.empty():
				if Book.info(enemy.kind).type != "生":
					tiles.append(pos)
				break
	elif player.skill == "snipe":
		for distance in range(1, Catalog.SNIPE_RANGE + 1):
			var pos = player.pos + direction * distance
			if not Catalog.reaches(data.cells, player.pos, pos, Catalog.SNIPE_RANGE) \
					or not Dungeon.visible(data.cells, player.pos, pos, _sight(player)):
				break
			if _has_target(player, data, pos):
				tiles.append(pos)
				break
	return tiles


func _use_skill(player: Dictionary, data: Dictionary, direction: Vector2) -> void:
	var skill = Catalog.SKILLS[player.skill]
	if skill.get("passive", false):
		_say(player, "%sは脱落時に自動で発動する" % skill.name)
		return
	if player.sp < skill.sp:
		_say(player, "SPが足りない（%s SP%d）" % [skill.name, skill.sp])
		return
	if skill.attack and Rules.has(player,"peace",turn):
		_say(player, "攻撃を封じられた")
		return
	player.facing = direction
	var tiles = _skill_targets(player, data, direction)
	var sp_before = player.sp
	match player.skill:
		"hack":
			if Rules.has(player,"nohack",turn):
				_say(player, "ハックを封じられている")
				return
			if tiles.empty():
				_say(player, "ハック  正面に機械・電脳の敵がいない")
				return
			player.sp -= skill.sp
			_log(player, "ハックを使った  成功率%d%%" % _hack(player))
			Rules.new(self,data).attack(player, _enemy_at(data, tiles[0]), true)
		"whirl", "snipe":
			if tiles.empty():
				_say(player, "%s  届く相手がいない" % skill.name)
				return
			player.sp -= skill.sp
			_log(player, "%sを使った" % skill.name)
			for pos in tiles:
				_strike_at(player, data, pos)
			if player.skill == "whirl":
				player.strike = player.pos
		"aid":
			if Rules.has(player,"noheal",turn) or player.hp >= _max_hp(player):
				_say(player, "回復できない")
				return
			player.sp -= skill.sp
			var amount = int(max(3, _max_hp(player) * Catalog.AID_PERCENT / 100))
			amount = int(min(amount, _max_hp(player) - player.hp))
			player.hp += amount
			_say(player, "応急処置  HP+%d" % amount)
		"dash":
			if not Dungeon.can_step(data.cells, player.pos, player.pos + direction) or player.held:
				_say(player, "ダッシュできない")
				return
			player.sp -= skill.sp
			var start = player.pos
			var floor_index = player.floor
			# Said first, so that a trap sprung on the way is what the note shows.
			_say(player, "ダッシュ")
			for _i in range(Catalog.DASH_STEPS):
				var before = player.pos
				_move(player, data, before + direction)
				if finished or player.hp <= 0 or player.floor != floor_index or player.pos != before + direction:
					break
				var sprung = false
				for trap in data.traps:
					sprung = sprung or trap.pos == player.pos
				if sprung:
					break
			if player.floor == floor_index:
				_log(player, "ダッシュ  %dマス" % int(max(abs(player.pos.x - start.x), abs(player.pos.y - start.y))))
		"scan":
			var found = 0
			for trap in data.traps:
				if not trap.revealed and Dungeon.distance(player.pos, trap.pos) <= Catalog.SCAN_RADIUS:
					trap.revealed = true
					found += 1
			player.sp -= skill.sp
			_say(player, "罠探知  %d個発見" % found if found > 0 else "罠探知  周囲に隠れた罠はない")
		"mine":
			var spot = player.pos + direction
			if not data.cells.has(spot) or not Dungeon.can_step(data.cells, player.pos, spot) \
					or spot in [data.entry, data.exit, data.shop] or not _enemy_at(data, spot).empty() \
					or not _player_at(player.floor, spot, player.id).empty():
				_say(player, "地雷設置  そこには置けない")
				return
			for trap in data.traps:
				if trap.pos == spot:
					_say(player, "地雷設置  そこには罠がある")
					return
			player.sp -= skill.sp
			# Hidden like any trap; only its owner sees it until someone finds or springs it.
			data.traps.append({"pos": spot, "kind": "mine", "revealed": false, "owner": player.id})
			_say(player, "地雷を設置")
		"guard":
			player.sp -= skill.sp
			player.effects["guard"] = turn + Catalog.GUARD_TURNS - 1
			_say(player, "鉄壁  %dターン被ダメージ半減" % Catalog.GUARD_TURNS)
	# Logic bombs (No.195) go off whenever someone in the zone uses a skill.
	if player.sp < sp_before:
		var rules = Rules.new(self,data)
		for bomb in rules.living(195):
			bomb.hp = 0
			rules.death(bomb)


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
	var info = Book.info(enemy.kind)
	# Stolen gold is always returned; the extra G drop is a coin flip unless the enemy stole something.
	var gold = enemy.stolen
	enemy.stolen = 0
	if info.gold > 0 and (enemy.kind == 128 or enemy.stolen > 0 or rng.randi_range(0, 1) == 1):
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
				if not _can_carry(player, item.gear):
					_say(player, "重量上限を超えるため回収できない")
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
	if player.hp <= 0:
		return
	if Rules.has(player,"guard",turn):
		amount = int(ceil(amount / 2.0))
	player.hp = max(0, player.hp - amount)
	player.hurt += amount
	if player.hp == 0:
		if player.skill == "ghost" and not player.has("ghost_until"):
			_haunt(player)
		else:
			_eliminate(player)
			if player.skill == "bomb":
				_explode(player)


# The bomb skill: the player's fall sets off a blast that walls stop. It hits every other player in reach,
# and a bomber that it drops out explodes in turn.
func _explode(player: Dictionary) -> void:
	var data = _zone(player)
	var cells = []
	for cell in data.cells:
		if data.cells[cell] and Dungeon.visible(data.cells, player.pos, cell, Catalog.BLAST_RADIUS):
			cells.append(cell)
	var blasts = []
	for blast in data.get("blasts", []):
		if blast.until >= turn:
			blasts.append(blast)
	# Shown in the snapshot after this turn, then gone.
	blasts.append({"cells": cells, "until": turn + 1})
	data.blasts = blasts
	_say(player, "自爆！")
	for other in players:
		if other.id == player.id or other.hp <= 0 or other.floor != player.floor:
			continue
		if _zone_index(other.id, other.floor) != _zone_index(player.id, player.floor):
			continue
		if Dungeon.visible(data.cells, player.pos, other.pos, Catalog.BLAST_RADIUS):
			_log(other, "%sの自爆で %d ダメージ" % [names[player.id], Catalog.BLAST_DAMAGE], player.id)
			_damage(other, Catalog.BLAST_DAMAGE)


# The ghost skill: instead of dropping out, the player keeps everything and acts on as a ghost.
func _haunt(player: Dictionary) -> void:
	player.ghost_until = turn + Catalog.GHOST_TURNS
	player.ghost_stats = {}
	for key in Catalog.STAT_KEYS:
		player.ghost_stats[key] = player[key]
		player[key] = Catalog.GHOST_STAT
	player.hp = Catalog.GHOST_HP
	_say(player, "ゴースト化！ 幽霊として%dターン行動できる" % Catalog.GHOST_TURNS)
	for other in players:
		if other.id != player.id:
			_log(other, "%sが幽霊になった" % names[player.id], player.id)


func _is_ghost(player: Dictionary) -> bool:
	return player.has("ghost_until") and player.hp > 0


# A ghost whose time is up drops out like anyone else, with its own stats back.
func _vanish(player: Dictionary) -> void:
	for key in player.ghost_stats:
		player[key] = player.ghost_stats[key]
	player.hp = 0
	_say(player, "幽霊が消滅")
	_eliminate(player)


func _eliminate(player: Dictionary) -> void:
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
		if enemy.gate and enemy.hp > 0:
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
	var zones = []
	for active in groups.values():
		zones.append(_zone(active[0]))
	for zone in zones:
		Rules.new(self,zone).phase()


func _cpu_action(player: Dictionary) -> Dictionary:
	var data = _zone(player)
	if player.skill == "aid" and player.sp >= Catalog.SKILLS.aid.sp and not Rules.has(player,"noheal",turn) \
			and player.hp <= _max_hp(player) / 2:
		return {"kind": "skill", "dir": player.facing}
	if player.packs > 0 and not Rules.has(player,"noheal",turn) and _cpu_should_heal(player, data):
		return {"kind": "heal"}
	for i in range(player.bag.size()):
		var item = player.bag[i]
		if _upgrade(player, item):
			return {"kind": "equip", "index": i, "gear": item}
	# Every better item was equipped above, so a full bag only holds spares.
	if player.bag.size() >= Catalog.BAG_LIMIT:
		return {"kind": "drop", "index": 0, "gear": player.bag[0]}
	for item in data.loot:
		if item.pos == player.pos and (item.kind == "gold" or _cpu_wants(player, item)):
			return {"kind": "pickup", "id": item.id}
	if player.pos == data.exit and player.floor < floors.size() - 1 and not _boss_alive(data):
		return {"kind": "stairs"}
	if player.pos == data.shop and data.stock > 0 and player.gold >= Catalog.pack_price(player.wil) and player.packs < (_cpu_pack_goal(player) if _cpu_expert(player) else 1):
		return {"kind": "buy"}
	# CPU opponents learn a route for the demo and prefer clearing only enemies in their path.
	var goal = _cpu_goal(player, data)
	if _boss_alive(data) and (player.get("hunt",-1)==player.floor or Dungeon.distance(player.pos, data.exit) < 9):
		player.hunt = player.floor
		for guard in data.enemies:
			if guard.hp > 0 and guard.gate:
				goal = guard.pos if data.cells.has(guard.pos) else data.exit
				for ally in data.enemies:
					if ally.hp > 0 and ally.owner == guard.id and guard.kind in [50,184]:
						goal = ally.pos
						break
				break
	var rival = _cpu_rival(player, data)
	if rival >= 0:
		return {"kind": "attack", "id": rival}
	var steps = _cpu_costs(player, data, goal) if _cpu_expert(player) else Dungeon.distances(_cpu_cells(player, data), goal)
	var weapon = Catalog.gear(player.weapon)
	if weapon.range > 1:
		for enemy in data.enemies:
			if enemy.hp > 0 and steps.get(enemy.pos, 999) < steps.get(player.pos,998) \
					and Catalog.reaches(data.cells, player.pos, enemy.pos, weapon.range):
				return {"kind": "attack", "id": enemy.id}
	var options = Dungeon.DIRECTIONS.duplicate()
	if player.id % 2 == 0:
		options.invert()
	if _cpu_expert(player):
		options = _cpu_best_first(options, player.pos, steps)
	for direction in options:
		var next = player.pos + direction
		if steps.get(next, 999) < steps.get(player.pos,998):
			var enemy = _enemy_at(data, next)
			if enemy.empty():
				if _cpu_wait_before_move(player, data):
					return {"kind": "wait"}
				return {"kind": "move", "pos": next}
			return {"kind": "attack", "id": enemy.id}
	return {"kind": "wait"}


# CPU players know as much about traps as everyone else: they avoid the revealed ones and their own mines.
func _cpu_cells(player: Dictionary, data: Dictionary) -> Dictionary:
	var cells = data.cells.duplicate()
	for trap in data.traps:
		if (trap.revealed or trap.get("owner", -1) == player.id) and trap.pos != player.pos:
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
		var info = Book.info(enemy.kind)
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
	return item.kind == "gear" and _can_carry(player, item.gear) and _upgrade(player, item.gear)


func _upgrade(player: Dictionary, id: String) -> bool:
	var bonus = _melee_bonus(player)
	var current = player[Catalog.gear(id).slot]
	return player.str >= Catalog.required_str(id) and Catalog.score(id, bonus) > Catalog.score(current, bonus)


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
