extends SceneTree

const Game = preload("res://scripts/match.gd")
const Catalog = preload("res://scripts/catalog.gd")


func _init():
	var game = Game.new()
	assert(game.begin(8, 1, [false], 0))
	var player = game.players[0]
	var rules = Game.Rules.new(game, game._zone(player))
	game.turn = 7
	for spec in [[5, "spam", 2], [37, "weapon", 1], [62, "confuse", 2], [81, "cold", 2], [116, "毒", 3], [84, "熱", 3],
			[121, "weak", 2], [136, "noheal", 2], [139, "ignite", 3],
			[17, "noise", 2], [27, "paper", 1], [169, "heavy", 1], [213, "no_shot", 3], [232, "curse", 2]]:
		player.effects.clear()
		player.hp = 10000
		var enemy = Catalog.enemy(spec[0], 1, 100, player.pos + Vector2.RIGHT)
		if spec[0] in [17, 27, 169, 213, 232]:
			assert(not rules.special(enemy, player, 1))
		else:
			rules.strike(enemy, player, 1.0, true)
		assert(player.effects.size() == 1)
		assert(player.effects.get(spec[1]) == game.turn + spec[2])
	player.effects.clear()
	rules.strike(Catalog.enemy(103, 1, 100, player.pos + Vector2.RIGHT), player, 1.0, true)
	assert(player.effects["毒"] == 10 and player.effects.confuse == 9)
	rules.special(Catalog.enemy(233, 1, 101, player.pos), player, 1)
	assert(player.effects.heavy == 8 and player.effects.gravity == 8)
	for spec in [[28, "blind"], [118, "cold"]]:
		var enemy = Catalog.enemy(spec[0], 1, 102, player.pos)
		rules.special(enemy, player, 2)
		assert(not player.effects.has(spec[1]))
		rules.special(enemy, player, 1)
		assert(player.effects[spec[1]] == 8)
	var zone = game._zone(player)
	for spec in [[39, "wet", 3, 3, false], [60, "毒", 3, 3, true],
			[137, "sleep", 3, 1, true], [154, "lava", 2, 2, false]]:
		var enemy = Catalog.enemy(spec[0], 1, 103, player.pos)
		zone.areas = []
		enemy.age = 2
		rules.special(enemy, player, 1)
		assert(zone.areas.empty() == spec[4])
		enemy.age = 4
		rules.special(enemy, player, 1)
		var field = zone.areas.back()
		assert(field.kind == spec[1] and field.radius == spec[2] and field.until == game.turn + spec[3] - 1)
	print("Enemy statuses OK")
	quit()
