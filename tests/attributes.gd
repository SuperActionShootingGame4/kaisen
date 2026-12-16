# godot3-server --path . -s tests/attributes.gd
extends SceneTree

const Game = preload("res://scripts/match.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Rules = preload("res://scripts/enemy_rules.gd")
const Dungeon = preload("res://scripts/dungeon.gd")


# Undoes the random bonus points, so that the numbers below hold.
static func plain(game) -> void:
	for player in game.players:
		for key in Rules.BASE:
			player[key] = Rules.BASE[key]
		player.hp = game._max_hp(player)


func _init():
	var game = Game.new()
	assert(game.begin(8, 1, [false, true], 0))
	# Character creation adds the bonus points to the base stats.
	for p in game.players:
		var total = 0
		for key in Rules.BASE:
			total += p[key] - Rules.BASE[key]
		assert(total == Catalog.BONUS_POINTS and p.hp == game._max_hp(p))
	plain(game)
	var player = game.players[0]
	var other = game.players[1]
	var data = game._zone(player)
	var view = game.floor_view(0, 0)
	assert(view.per == 1 and view.sight == 2)
	assert(view.atk == 2 and view.max_hp == 10 and view.price == 8)
	assert(view.accuracy == 82 and view.critical == 20 and view.weight == 2 and view.capacity == 15)

	var attacker = player.duplicate(true)
	attacker.str = 12
	attacker.level = 4
	assert(game._attack_power(attacker) == 6)
	attacker.effects.emp = game.turn
	assert(game._attack_power(attacker) == 4)
	attacker.weapon = "pistol"
	assert(game._attack_power(attacker) == 1)
	attacker.effects.clear()
	assert(game._attack_power(attacker) == 3)

	# Force the two initiative outcomes without relying on a particular RNG seed.
	game.rotation = [0, 1]
	player.agi = 0
	other.agi = Game.STAT_ROLL
	game._set_initiative()
	assert(game.order == [1, 0])
	player.agi = 1

	player.bag = ["hammer", "plate", "railgun"]
	assert(not game._can_carry(player, "knife"))
	data.loot = [{"id": 111, "pos": player.pos, "kind": "gear", "gear": "knife"}]
	game._pickup(player, data, 111)
	assert(data.loot.size() == 1 and player.bag.size() == 3)
	var equip = {"kind": "equip", "index": 0, "gear": "hammer"}
	game._apply(player, equip)
	assert(player.weapon == "knife" and not Game.Stats.upgrade(player, "hammer"))
	game._gain_xp(player, 75)
	# Level-ups leave stat points for the player to place; the turn waits for them.
	assert(player.level == 6 and player.points == 5 and player.str == 1 and player.hp == 20)
	# With CON 1 each level adds 2 HP; INT 1 and WIL 1 add 1 SP.
	assert(player.max_sp == Catalog.MAX_SP + 5 and player.sp == player.max_sp)
	assert(game.floor_view(0, 0).points == 5)
	game.submit(0, 1, 1, 1, {"kind": "wait"}, 0)
	assert(not game.decisions()[0])
	assert(not game.grow(0, 1, "hp") and not game.grow(0, 2, "str"))
	for _i in range(4):
		assert(game.grow(0, 1, "str"))
	assert(game.grow(0, 1, "per"))
	assert(not game.grow(0, 1, "str") and game.decisions()[0])
	assert(player.str == 5 and player.per == 2 and player.hp == 20)
	game.inputs.clear()
	# The hammer needs STR 6; PER 4 sees 2 + 4 / 2 = 4 steps.
	player.str = 6
	player.per = 4
	assert(game.floor_view(0, 0).sight == 4)
	assert(Game.Stats.upgrade(player, "hammer"))
	game._apply(player, equip)
	assert(player.weapon == "hammer" and game._attack_power(player) == 8)
	assert(game._weight(player) == 16)
	player.weapon = "pistol"
	assert(game._attack_power(player) == 3)
	game._gain_xp(player, 100000)
	assert(player.level == 50 and player.points == 44)
	# CON raises the maximum HP and the current HP along with it.
	for _i in range(20):
		game.grow(0, 1, "con")
	for _i in range(15):
		game.grow(0, 1, "per")
	assert(player.con == 21 and player.per == 19 and game.floor_view(0, 0).sight == Dungeon.MAX_SIGHT)
	# 49 level-ups at CON 1 gave 2 HP each; CON 21 adds 10 more.
	assert(player.hp == 10 + 98 + 10 and player.hp == game._max_hp(player))
	# The points left when the turn ends go to random stats.
	var before = 0
	for key in Rules.BASE:
		before += player[key]
	game.advance(game.deadline)
	var after = 0
	for key in Rules.BASE:
		after += player[key]
	assert(player.points == 0 and after == before + 9)
	# Fixed stats for the checks below.
	player.str = 30
	player.int = 30
	player.con = 10
	player.wil = 12
	player.per = 10
	player.dex = 40
	player.agi = 35

	assert(not game.submit(0, 1, 1, 1, {"kind": "disarm", "pos": player.pos + Vector2.RIGHT * 2}, 1))
	assert(not game.submit(0, 1, 1, 1, {"kind": "craft"}, 1))
	data.shop = player.pos
	game._apply(player, {"kind": "buy"})
	assert(player.gold == 5 and player.packs == 2)
	var sale = {"kind": "sell", "index": 1, "gear": "plate"}
	game._apply(player, sale)
	game._apply(player, sale)
	assert(player.gold == 14 and player.bag == ["knife", "railgun"])

	var recipe = {"kind": "craft", "index": 0, "gear": "knife"}
	# Crafting starts at 10%; a negative INT makes it fail for sure.
	player.int = -2
	game._apply(player, recipe)
	assert(player.packs == 2 and player.bag.size() == 2)
	player.int = 50
	game._apply(player, recipe)
	assert(player.packs == 3 and player.bag == ["railgun"])
	player.fear_turn = game.turn
	assert(game._critical(player) == 0)
	player.fear_turn = 0
	assert(game._critical(player) == Catalog.critical_roll(player.dex, player.wil))

	var trap = {"pos": player.pos + Vector2.RIGHT, "kind": "net", "revealed": false}
	data.traps = [trap]
	var disarm = {"kind": "disarm", "pos": trap.pos}
	player.dex = 50
	game._apply(player, disarm)
	assert(data.traps.size() == 1)
	trap.revealed = true
	game._apply(player, disarm)
	assert(data.traps.empty())

	player.int = 100
	player.dex = 0
	player.wil = 0
	# Criticals start at 5% even with DEX and WIL at 0; fear rules them out here.
	player.fear_turn = game.turn
	player.weapon = "knife"
	var turret = Catalog.enemy(12, 2, 200, trap.pos)
	turret.hp = 100
	data.enemies = [turret]
	game._attack(player, data, turret.id)
	# An ordinary attack does not hack: hacking is the hack skill's.
	assert(turret.hurt == game._attack_power(player) - turret.def)
	turret.hurt = 0
	player.skill = "hack"
	player.sp = Catalog.MAX_SP
	game._apply(player, {"kind": "skill", "dir": Vector2.RIGHT})
	assert(turret.hurt == game._attack_power(player) - turret.def + Catalog.hack_bonus(100))

	data.enemies.clear()
	player.hp = 1
	game.turn = Game.REGEN_INTERVAL
	assert(game.advance(game.deadline))
	assert(player.hp == 4)
	_test_sight(game, player, other)
	print("Attribute tests passed")
	quit()


func _test_sight(game, player: Dictionary, other: Dictionary) -> void:
	player.floor = 4
	other.floor = 4
	player.pos = Vector2(20, 15)
	other.pos = player.pos + Vector2.RIGHT * 4
	var data = game._zone(player)
	data.cells.clear()
	for x in range(8, 33):
		for y in range(3, 28):
			data.cells[Vector2(x, y)] = true
	data.shop = player.pos + Vector2.UP * 5
	data.loot = [{"pos": player.pos + Vector2.DOWN * 6, "kind": "gold", "amount": 1, "id": 201}]
	var far = player.pos + Vector2.LEFT * 7
	data.enemies = [Catalog.enemy(4, 5, 100, far)]
	data.traps = [{"kind": "net", "pos": player.pos + Vector2.DOWN, "revealed": false}]
	for per in range(1, 11):
		player.per = per
		var view = game.floor_view(0, 0)
		var radius = Dungeon.sight_range(per)
		assert(view.sight == radius and view.visible.size() == 1 + 2 * radius * (radius + 1))
		assert(view.actors.size() == 1 + int(radius >= 4) + int(radius >= 7))
		assert((view.shop != null) == (radius >= 5))
		assert(view.loot.size() == int(radius >= 6))
		assert(view.traps.empty())
		assert(view.cells.has(far) == (radius == 7))
	var wall = player.pos + Vector2.LEFT * 5
	data.cells.erase(wall)
	var blocked = game.floor_view(0, 0)
	assert(blocked.visible.has(wall) and not blocked.cells[wall])
	assert(not blocked.visible.has(far) and blocked.cells[far] and blocked.actors.size() == 2)
	player.pos += Vector2.UP * 2
	var moved = game.floor_view(0, 0)
	assert(moved.loot.empty() and moved.cells.has(data.loot[0].pos))
