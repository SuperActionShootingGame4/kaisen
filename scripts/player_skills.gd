extends Reference

const Stats = preload("res://scripts/player_stats.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Dungeon = preload("res://scripts/dungeon.gd")
const Rules = preload("res://scripts/enemy_rules.gd")
const Book = preload("res://scripts/bestiary.gd")

# Active skills share validation and post-use effects. Each handler owns SP spending on success.
const HANDLERS = {
	"hack": "_hack_target", "whirl": "_attack_tiles", "snipe": "_attack_tiles",
	"aid": "_aid", "dash": "_dash", "scan": "_scan", "mine": "_mine", "guard": "_guard"
}


func _has_target(game, player: Dictionary, data: Dictionary, pos: Vector2) -> bool:
	if not Dungeon.enemy_at(data, pos).empty():
		return true
	var other = game.player_at(player.floor, pos, player.id)
	return not other.empty() and Dungeon.is_rival(player, other)


func _strike_at(game, player: Dictionary, data: Dictionary, pos: Vector2) -> void:
	var enemy = Dungeon.enemy_at(data, pos)
	if not enemy.empty():
		Rules.new(game, data).attack(player, enemy)
		return
	var other = game.player_at(player.floor, pos, player.id)
	if not other.empty() and Dungeon.is_rival(player, other):
		game.strike_rival(player, other)


# The tiles a skill would strike: every touching tile for the whirl, the nearest target in line for the shot.
func targets(game, player: Dictionary, data: Dictionary, direction: Vector2) -> Array:
	var tiles = []
	if player.skill == "whirl":
		for step in Dungeon.NEIGHBORS:
			var pos = player.pos + step
			if Catalog.reaches(data.cells, player.pos, pos, 1) and _has_target(game, player, data, pos):
				tiles.append(pos)
	elif player.skill == "hack":
		for pos in _ray(game, player, data, direction, Catalog.gear(player.weapon).range):
			var enemy = Dungeon.enemy_at(data, pos)
			if enemy.empty():
				continue
			# A living enemy blocks the ray even though it cannot be hacked.
			if Book.info(enemy.kind).type != "生":
				tiles.append(pos)
			break
	elif player.skill == "snipe":
		for pos in _ray(game, player, data, direction, Catalog.SNIPE_RANGE):
			if _has_target(game, player, data, pos):
				tiles.append(pos)
				break
	return tiles


func _ray(game, player: Dictionary, data: Dictionary, direction: Vector2, reach: int) -> Array:
	var tiles = []
	var sight = game.sight_range(player)
	for distance in range(1, reach + 1):
		var pos = player.pos + direction * distance
		if not Catalog.reaches(data.cells, player.pos, pos, reach) or not Dungeon.visible(data.cells, player.pos, pos, sight):
			break
		tiles.append(pos)
	return tiles


func use(game, player: Dictionary, data: Dictionary, direction: Vector2) -> void:
	var skill = Catalog.SKILLS[player.skill]
	if skill.get("passive", false):
		game.say(player, "%sは脱落時に自動で発動する" % skill.name)
		return
	if player.sp < skill.sp:
		game.say(player, "SPが足りない（%s SP%d）" % [skill.name, skill.sp])
		return
	if skill.attack and Rules.has(player,"peace",game.turn):
		game.say(player, "攻撃を封じられた")
		return
	player.facing = direction
	var sp_before = player.sp
	call(HANDLERS[player.skill], game, player, data, skill, direction)
	# Logic bombs (No.195) go off whenever someone in the zone uses a skill.
	if player.sp < sp_before:
		var rules = Rules.new(game, data)
		for bomb in rules.living(195):
			bomb.hp = 0
			rules.death(bomb)


func _hack_target(game, player: Dictionary, data: Dictionary, skill: Dictionary, direction: Vector2) -> void:
	var tiles = targets(game, player, data, direction)
	if Rules.has(player,"nohack",game.turn):
		game.say(player, "ハックを封じられている")
		return
	if tiles.empty():
		game.say(player, "ハック  正面に機械・電脳の敵がいない")
		return
	player.sp -= skill.sp
	game.log_event(player, "ハックを使った  成功率%d%%" % game.hack_chance(player))
	Rules.new(game, data).attack(player, Dungeon.enemy_at(data, tiles[0]), true)


func _attack_tiles(game, player: Dictionary, data: Dictionary, skill: Dictionary, direction: Vector2) -> void:
	var tiles = targets(game, player, data, direction)
	if tiles.empty():
		game.say(player, "%s  届く相手がいない" % skill.name)
		return
	player.sp -= skill.sp
	game.log_event(player, "%sを使った" % skill.name)
	for pos in tiles:
		_strike_at(game, player, data, pos)
	if player.skill == "whirl":
		player.strike = player.pos


func _aid(game, player: Dictionary, _data: Dictionary, skill: Dictionary, _direction: Vector2) -> void:
	if Rules.has(player,"noheal",game.turn) or player.hp >= Stats.max_hp(player, game.turn):
		game.say(player, "回復できない")
		return
	player.sp -= skill.sp
	var amount = int(max(3, Stats.max_hp(player, game.turn) * Catalog.AID_PERCENT / 100))
	amount = int(min(amount, Stats.max_hp(player, game.turn) - player.hp))
	player.hp += amount
	game.say(player, "応急処置  HP+%d" % amount)


func _guard(game, player: Dictionary, _data: Dictionary, skill: Dictionary, _direction: Vector2) -> void:
	player.sp -= skill.sp
	player.effects["guard"] = game.turn + Catalog.GUARD_TURNS - 1
	game.say(player, "鉄壁  %dターン被ダメージ半減" % Catalog.GUARD_TURNS)


func _dash(game, player: Dictionary, data: Dictionary, skill: Dictionary, direction: Vector2) -> void:
	if not Dungeon.can_step(data.cells, player.pos, player.pos + direction) or player.held:
		game.say(player, "ダッシュできない")
		return
	player.sp -= skill.sp
	var start = player.pos
	var floor_index = player.floor
	# Said first, so that a trap sprung on the way is what the note shows.
	game.say(player, "ダッシュ")
	for _i in range(Catalog.DASH_STEPS):
		var before = player.pos
		game.move_player(player, data, before + direction)
		if game.finished or player.hp <= 0 or player.floor != floor_index or player.pos != before + direction:
			break
		var sprung = false
		for trap in data.traps:
			sprung = sprung or trap.pos == player.pos
		if sprung:
			break
	if player.floor == floor_index:
		game.log_event(player, "ダッシュ  %dマス" % int(max(abs(player.pos.x - start.x), abs(player.pos.y - start.y))))


func _mine(game, player: Dictionary, data: Dictionary, skill: Dictionary, direction: Vector2) -> void:
	var spot = player.pos + direction
	if not data.cells.has(spot) or not Dungeon.can_step(data.cells, player.pos, spot) \
			or spot in [data.entry, data.exit, data.shop] or not Dungeon.enemy_at(data, spot).empty() \
			or not game.player_at(player.floor, spot, player.id).empty():
		game.say(player, "地雷設置  そこには置けない")
		return
	for trap in data.traps:
		if trap.pos == spot:
			game.say(player, "地雷設置  そこには罠がある")
			return
	player.sp -= skill.sp
	# Hidden like any trap; only its owner sees it until someone finds or springs it.
	data.traps.append({"pos": spot, "kind": "mine", "revealed": false, "owner": player.id})
	game.say(player, "地雷を設置")


func _scan(game, player: Dictionary, data: Dictionary, skill: Dictionary, _direction: Vector2) -> void:
	var found = 0
	for trap in data.traps:
		if not trap.revealed and Dungeon.distance(player.pos, trap.pos) <= Catalog.SCAN_RADIUS:
			trap.revealed = true
			found += 1
	player.sp -= skill.sp
	game.say(player, "罠探知  %d個発見" % found if found > 0 else "罠探知  周囲に隠れた罠はない")
