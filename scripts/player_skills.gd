extends Reference

const Catalog = preload("res://scripts/catalog.gd")
const Dungeon = preload("res://scripts/dungeon.gd")
const Rules = preload("res://scripts/enemy_rules.gd")
const Book = preload("res://scripts/bestiary.gd")

var game


func _init(match_game):
	game = match_game


func _has_target(player: Dictionary, data: Dictionary, pos: Vector2) -> bool:
	if not game._enemy_at(data, pos).empty():
		return true
	var other = game._player_at(player.floor, pos, player.id)
	return not other.empty() and game._is_rival(player, other)


func _strike_at(player: Dictionary, data: Dictionary, pos: Vector2) -> void:
	var enemy = game._enemy_at(data, pos)
	if not enemy.empty():
		Rules.new(game, data).attack(player, enemy)
		return
	var other = game._player_at(player.floor, pos, player.id)
	if not other.empty() and game._is_rival(player, other):
		game._strike_rival(player, other)


# The tiles a skill would strike: every touching tile for the whirl, the nearest target in line for the shot.
func targets(player: Dictionary, data: Dictionary, direction: Vector2) -> Array:
	var tiles = []
	if player.skill == "whirl":
		for step in Dungeon.NEIGHBORS:
			var pos = player.pos + step
			if Catalog.reaches(data.cells, player.pos, pos, 1) and _has_target(player, data, pos):
				tiles.append(pos)
	elif player.skill in ["hack", "snipe"]:
		var hacking = player.skill == "hack"
		var reach = Catalog.gear(player.weapon).range if hacking else Catalog.SNIPE_RANGE
		for distance in range(1, reach + 1):
			var pos = player.pos + direction * distance
			if not Catalog.reaches(data.cells, player.pos, pos, reach) \
					or not Dungeon.visible(data.cells, player.pos, pos, game._sight(player)):
				break
			if hacking:
				# A living enemy blocks the ray even though it cannot be hacked.
				var enemy = game._enemy_at(data, pos)
				if enemy.empty():
					continue
				if Book.info(enemy.kind).type != "生":
					tiles.append(pos)
				break
			if _has_target(player, data, pos):
				tiles.append(pos)
				break
	return tiles


func use(player: Dictionary, data: Dictionary, direction: Vector2) -> void:
	var skill = Catalog.SKILLS[player.skill]
	if skill.get("passive", false):
		game._say(player, "%sは脱落時に自動で発動する" % skill.name)
		return
	if player.sp < skill.sp:
		game._say(player, "SPが足りない（%s SP%d）" % [skill.name, skill.sp])
		return
	if skill.attack and Rules.has(player,"peace",game.turn):
		game._say(player, "攻撃を封じられた")
		return
	player.facing = direction
	var tiles = targets(player, data, direction)
	var sp_before = player.sp
	match player.skill:
		"hack":
			if Rules.has(player,"nohack",game.turn):
				game._say(player, "ハックを封じられている")
				return
			if tiles.empty():
				game._say(player, "ハック  正面に機械・電脳の敵がいない")
				return
			player.sp -= skill.sp
			game._log(player, "ハックを使った  成功率%d%%" % game._hack(player))
			Rules.new(game, data).attack(player, game._enemy_at(data, tiles[0]), true)
		"whirl", "snipe":
			if tiles.empty():
				game._say(player, "%s  届く相手がいない" % skill.name)
				return
			player.sp -= skill.sp
			game._log(player, "%sを使った" % skill.name)
			for pos in tiles:
				_strike_at(player, data, pos)
			if player.skill == "whirl":
				player.strike = player.pos
		"aid":
			if Rules.has(player,"noheal",game.turn) or player.hp >= game._max_hp(player):
				game._say(player, "回復できない")
				return
			player.sp -= skill.sp
			var amount = int(max(3, game._max_hp(player) * Catalog.AID_PERCENT / 100))
			amount = int(min(amount, game._max_hp(player) - player.hp))
			player.hp += amount
			game._say(player, "応急処置  HP+%d" % amount)
		"dash":
			_dash(player, data, skill, direction)
		"scan":
			_scan(player, data, skill)
		"mine":
			_mine(player, data, skill, direction)
		"guard":
			player.sp -= skill.sp
			player.effects["guard"] = game.turn + Catalog.GUARD_TURNS - 1
			game._say(player, "鉄壁  %dターン被ダメージ半減" % Catalog.GUARD_TURNS)
	# Logic bombs (No.195) go off whenever someone in the zone uses a skill.
	if player.sp < sp_before:
		var rules = Rules.new(game, data)
		for bomb in rules.living(195):
			bomb.hp = 0
			rules.death(bomb)


func _dash(player, data, skill, direction) -> void:
	if not Dungeon.can_step(data.cells, player.pos, player.pos + direction) or player.held:
		game._say(player, "ダッシュできない")
		return
	player.sp -= skill.sp
	var start = player.pos
	var floor_index = player.floor
	# Said first, so that a trap sprung on the way is what the note shows.
	game._say(player, "ダッシュ")
	for _i in range(Catalog.DASH_STEPS):
		var before = player.pos
		game._move(player, data, before + direction)
		if game.finished or player.hp <= 0 or player.floor != floor_index or player.pos != before + direction:
			break
		var sprung = false
		for trap in data.traps:
			sprung = sprung or trap.pos == player.pos
		if sprung:
			break
	if player.floor == floor_index:
		game._log(player, "ダッシュ  %dマス" % int(max(abs(player.pos.x - start.x), abs(player.pos.y - start.y))))


func _mine(player, data, skill, direction) -> void:
	var spot = player.pos + direction
	if not data.cells.has(spot) or not Dungeon.can_step(data.cells, player.pos, spot) \
			or spot in [data.entry, data.exit, data.shop] or not game._enemy_at(data, spot).empty() \
			or not game._player_at(player.floor, spot, player.id).empty():
		game._say(player, "地雷設置  そこには置けない")
		return
	for trap in data.traps:
		if trap.pos == spot:
			game._say(player, "地雷設置  そこには罠がある")
			return
	player.sp -= skill.sp
	# Hidden like any trap; only its owner sees it until someone finds or springs it.
	data.traps.append({"pos": spot, "kind": "mine", "revealed": false, "owner": player.id})
	game._say(player, "地雷を設置")


func _scan(player, data, skill) -> void:
	var found = 0
	for trap in data.traps:
		if not trap.revealed and Dungeon.distance(player.pos, trap.pos) <= Catalog.SCAN_RADIUS:
			trap.revealed = true
			found += 1
	player.sp -= skill.sp
	game._say(player, "罠探知  %d個発見" % found if found > 0 else "罠探知  周囲に隠れた罠はない")
