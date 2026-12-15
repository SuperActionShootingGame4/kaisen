# Run with godot3 --path . -s tests/diagonal.gd --no-window
extends SceneTree

const Dungeon = preload("res://scripts/dungeon.gd")
const Catalog = preload("res://scripts/catalog.gd")


func _init():
	# A 3x3 room with a wall at (1, 0):
	#   . # .
	#   . . .
	#   . . .
	var cells = {}
	for x in range(3):
		for y in range(3):
			cells[Vector2(x, y)] = true
	cells.erase(Vector2(1, 0))
	# Diagonal steps in the open.
	assert(Dungeon.can_step(cells, Vector2(0, 2), Vector2(1, 1)))
	assert(Dungeon.can_step(cells, Vector2(1, 1), Vector2(2, 2)))
	# A diagonal step past the wall corner is refused, a straight one is not.
	assert(not Dungeon.can_step(cells, Vector2(0, 1), Vector2(1, 0)))
	assert(not Dungeon.can_step(cells, Vector2(1, 1), Vector2(0, 0)))
	assert(not Dungeon.can_step(cells, Vector2(1, 1), Vector2(2, 0)))
	assert(Dungeon.can_step(cells, Vector2(1, 1), Vector2(1, 2)))
	assert(not Dungeon.can_step(cells, Vector2(0, 0), Vector2(2, 0)))
	# Diagonal walking shortens routes, but never through a corner.
	assert(Dungeon.route(cells, Vector2(0, 2), Vector2(2, 0)).size() == 3)
	assert(Dungeon.route(cells, Vector2(0, 0), Vector2(2, 2)).size() == 3)
	assert(Dungeon.route(cells, Vector2(0, 2), Vector2(2, 1)).size() == 2)
	assert(Dungeon.route(cells, Vector2(0, 0), Vector2(2, 0)).size() == 4)
	var steps = Dungeon.walk_distances(cells, Vector2(0, 0))
	assert(steps[Vector2(2, 2)] == 3)
	assert(steps[Vector2(1, 2)] == 2)
	assert(steps[Vector2(2, 0)] == 4)
	# Melee and ranged attacks along diagonals, blocked by the same corners.
	assert(Catalog.reaches(cells, Vector2(1, 1), Vector2(2, 2), 1))
	assert(Catalog.reaches(cells, Vector2(0, 2), Vector2(2, 0), 2) == false)
	cells[Vector2(1, 0)] = true
	assert(Catalog.reaches(cells, Vector2(0, 2), Vector2(2, 0), 2))
	assert(not Catalog.reaches(cells, Vector2(0, 2), Vector2(2, 0), 1))
	cells.erase(Vector2(0, 1))
	assert(not Catalog.reaches(cells, Vector2(0, 2), Vector2(1, 1), 1))
	assert(Catalog.reaches(cells, Vector2(0, 2), Vector2(1, 2), 1))
	# Knight moves are no line at all.
	assert(not Catalog.reaches(cells, Vector2(0, 0), Vector2(1, 2), 5))
	print("Diagonal movement and attacks OK")
	quit()
