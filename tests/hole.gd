# Run with godot3 --path . -s tests/hole.gd --no-window
extends SceneTree

const Game = preload("res://scripts/match.gd")
const Catalog = preload("res://scripts/catalog.gd")


func _init():
	# Holes start on 3F and never appear on 2F. 1F has no traps at all.
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	for number in range(2, 30):
		for i in range(200):
			var kind = Catalog.pick_trap(rng, number, false)
			assert(number >= Catalog.TRAPS.hole.floor or kind != Catalog.TRAP_HOLE)
	var seen = false
	for i in range(500):
		seen = seen or Catalog.pick_trap(rng, 3, false) == Catalog.TRAP_HOLE
	assert(seen)

	# Stepping on one drops the player a floor, onto a free tile, with damage.
	var game = Game.new()
	assert(game.begin(8, 1, [false], 0))
	var player = game.players[0]
	player.floor = 4
	player.luck = 0
	player.rust = 1
	player.hp = 10
	var data = game._zone(player)
	var trap = {"pos": player.pos, "kind": Catalog.TRAP_HOLE, "revealed": false}
	data.traps.append(trap)
	game._spring(player, data, trap)
	assert(player.floor == 3)
	assert(player.hp == 10 - Catalog.HOLE_DAMAGE)
	assert(player.rust == 0)
	assert(trap.revealed)
	var below = game._zone(player)
	assert(below.cells.has(player.pos))
	# From 5F the player lands back in their own private zone of 4F.
	assert(below == game.floors[3][Game.Dungeon.zone_index(player.id, 3)])
	print("Hole trap tests passed")
	quit()
