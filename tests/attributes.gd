# godot3-server --path . -s tests/attributes.gd
extends SceneTree

const Game = preload("res://scripts/match.gd")
const Catalog = preload("res://scripts/catalog.gd")


func _init():
	var game = Game.new()
	assert(game.begin(8, 1, [false, true], 0))
	var player = game.players[0]
	var other = game.players[1]
	var data = game._zone(player)
	var view = game.floor_view(0, 0)
	assert(view.per == 10 and view.sight == 6)
	assert(view.atk == 2 and view.max_hp == 10 and view.price == 8)
	assert(view.accuracy == 90 and view.critical == 20 and view.weight == 2 and view.capacity == 16)

	# Force the two initiative outcomes without relying on a particular RNG seed.
	game.rotation = [0, 1]
	player.agi = 0
	other.agi = Game.STAT_ROLL
	game._set_initiative()
	assert(game.order == [1, 0])
	player.agi = 15

	player.bag = ["hammer", "plate", "railgun"]
	assert(not game._can_carry(player, "knife"))
	data.loot = [{"id": 111, "pos": player.pos, "kind": "gear", "gear": "knife"}]
	game._pickup(player, data, 111)
	assert(data.loot.size() == 1 and player.bag.size() == 3)
	var equip = {"kind": "equip", "index": 0, "gear": "hammer"}
	game._apply(player, equip)
	assert(player.weapon == "knife" and not game._upgrade(player, "hammer"))
	game._gain_xp(player, 75)
	assert(player.level == 6 and player.str == 15 and player.hp == 22)
	assert(player.per == 15 and game.floor_view(0, 0).sight == 7)
	assert(game._upgrade(player, "hammer"))
	game._apply(player, equip)
	assert(player.weapon == "hammer" and game._attack_power(player) == 8)
	assert(game._weight(player) == 16)
	player.weapon = "pistol"
	assert(game._attack_power(player) == 3)
	game._gain_xp(player, 100000)
	assert(player.level == 50 and player.str == 30 and player.con == 30)
	assert(player.per == 30 and game.floor_view(0, 0).sight == 10)
	assert(player.hp == 118 and player.hp == game._max_hp(player))

	assert(not game.submit(0, 1, 1, 1, {"kind": "disarm", "pos": player.pos + Vector2.RIGHT * 2}, 1))
	assert(not game.submit(0, 1, 1, 1, {"kind": "craft"}, 1))
	data.shop = player.pos
	game._apply(player, {"kind": "buy"})
	assert(player.gold == 4 and player.packs == 2)
	var sale = {"kind": "sell", "index": 1, "gear": "plate"}
	game._apply(player, sale)
	game._apply(player, sale)
	assert(player.gold == 13 and player.bag == ["knife", "railgun"])

	var recipe = {"kind": "craft", "index": 0, "gear": "knife"}
	player.int = 0
	game._apply(player, recipe)
	assert(player.packs == 2 and player.bag.size() == 2)
	player.int = 50
	game._apply(player, recipe)
	assert(player.packs == 3 and player.bag == ["railgun"])
	player.fear_turn = game.turn
	assert(game._critical(player) == 0)
	player.fear_turn = 0
	assert(game._critical(player) == 50)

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
	assert(turret.hurt == game._attack_power(player) - turret.def + 100 / Catalog.HACK_DIVISOR)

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
	other.pos = player.pos + Vector2.RIGHT * 7
	var data = game._zone(player)
	data.cells.clear()
	for x in range(8, 33):
		for y in range(3, 28):
			data.cells[Vector2(x, y)] = true
	data.shop = player.pos + Vector2.UP * 8
	data.loot = [{"pos": player.pos + Vector2.DOWN * 9, "kind": "gold", "amount": 1, "id": 201}]
	var far = player.pos + Vector2.LEFT * 10
	data.enemies = [Catalog.enemy(4, 5, 100, far)]
	data.traps = [{"kind": "net", "pos": player.pos + Vector2.DOWN, "revealed": false}]
	for per in [10, 14, 15, 19, 20, 24, 25, 29, 30]:
		player.per = per
		var view = game.floor_view(0, 0)
		var radius = 4 + int(per / 5)
		assert(view.sight == radius and view.visible.size() == 1 + 2 * radius * (radius + 1))
		assert(view.actors.size() == 1 + int(radius >= 7) + int(radius >= 10))
		assert((view.shop != null) == (radius >= 8))
		assert(view.loot.size() == int(radius >= 9))
		assert(view.traps.empty())
		assert(view.cells.has(far) == (radius == 10))
	var wall = player.pos + Vector2.LEFT * 8
	data.cells.erase(wall)
	var blocked = game.floor_view(0, 0)
	assert(blocked.visible.has(wall) and not blocked.cells[wall])
	assert(not blocked.visible.has(far) and blocked.cells[far] and blocked.actors.size() == 2)
	player.pos += Vector2.UP * 2
	var moved = game.floor_view(0, 0)
	assert(moved.loot.empty() and moved.cells.has(data.loot[0].pos))
