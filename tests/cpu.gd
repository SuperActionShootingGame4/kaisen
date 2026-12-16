extends SceneTree

const Game = preload("res://scripts/match.gd")


func _init():
	var game = Game.new()
	assert(game.begin(8, 1, [true], 0, Game.CPU_MAX_LEVEL))
	game.rng.seed = 123
	var player = game.players[0]
	var zone = game._zone(player)
	player.pos = Vector2(2, 2)
	player.skill = "aid"
	player.hp = 1
	assert(game._cpu_action(player).kind == "skill")
	player.hp = game._max_hp(player)
	zone.enemies.clear()
	zone.traps.clear()
	zone.loot.clear()
	zone.shop = null
	zone.exit = Vector2(4, 2)
	zone.cells = {player.pos: true, Vector2(3, 2): true, zone.exit: true}
	var action = game._cpu_action(player)
	assert(action.kind == "move" and action.pos == Vector2(3, 2))
	zone.traps.append({"pos": action.pos, "revealed": true})
	assert(game._cpu_action(player).kind == "wait")
	zone.traps[0].revealed = false
	zone.traps[0].owner = player.id
	assert(game._cpu_action(player).kind == "wait")
	zone.traps[0].owner = player.id + 1
	assert(game._cpu_action(player).kind == "move")
	print("CPU OK")
	quit()
