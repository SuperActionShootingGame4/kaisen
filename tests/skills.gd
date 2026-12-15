# Run with godot3 --path . -s tests/skills.gd --no-window
extends SceneTree

const Game = preload("res://scripts/match.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Dungeon = preload("res://scripts/dungeon.gd")


# A 7x7 open room for the first player, with nothing else in it.
func setup(skill: String) -> Array:
	var game = Game.new()
	assert(game.begin(8, 1, [false], 0))
	var player = game.players[0]
	var data = game._zone(player)
	data.cells = {}
	for x in range(7):
		for y in range(7):
			data.cells[Vector2(x, y)] = true
	data.enemies = []
	data.traps = []
	data.loot = []
	data.exit = Vector2(40, 40)
	data.entry = Vector2(41, 41)
	data.shop = null
	player.pos = Vector2(3, 3)
	player.skill = skill
	player.sp = Catalog.MAX_SP
	player.agi = 0
	player.dex = 200
	return [game, player, data]


func enemy(data: Dictionary, id: int, pos: Vector2) -> Dictionary:
	var e = Catalog.enemy(1, 1, id, pos)
	e.hp = 1000
	e.max_hp = 1000
	e.def = 0
	# Never dodges, so that every swing lands.
	e.agi = 0
	data.enemies.append(e)
	return e


func use(game, player, direction = Vector2.RIGHT):
	game._apply(player, {"kind": "skill", "dir": direction})


func _init():
	# Every player starts with one of the skills and full SP.
	var game = Game.new()
	assert(game.begin(8, 1, [false, true, true, true], 0))
	for player in game.players:
		assert(Catalog.SKILL_IDS.has(player.skill) and player.sp == Catalog.MAX_SP)
	var view = game.floor_view(0, 0)
	assert(view.sp == Catalog.MAX_SP and view.max_sp == Catalog.MAX_SP and view.skill == game.players[0].skill)
	# Submitting needs a direction.
	assert(not game.submit(0, 1, 1, 1, {"kind": "skill"}, 0))
	assert(game.submit(0, 1, 1, 2, {"kind": "skill", "dir": Vector2(1, 1)}, 0))

	# Whirl strikes every touching enemy, diagonals included, and nothing farther.
	var s = setup("whirl")
	var a = enemy(s[2], 300, Vector2(4, 4))
	var b = enemy(s[2], 301, Vector2(2, 3))
	var c = enemy(s[2], 302, Vector2(5, 3))
	use(s[0], s[1])
	assert(a.hp < 1000 and b.hp < 1000 and c.hp == 1000)
	assert(s[1].sp == Catalog.MAX_SP - Catalog.SKILLS.whirl.sp)
	# With nobody around it costs nothing.
	s = setup("whirl")
	use(s[0], s[1])
	assert(s[1].sp == Catalog.MAX_SP)

	# Snipe hits the nearest target in line, up to its range.
	s = setup("snipe")
	var far = enemy(s[2], 303, Vector2(6, 6))
	var near = enemy(s[2], 304, Vector2(5, 5))
	use(s[0], s[1], Vector2(1, 1))
	assert(near.hp < 1000 and far.hp == 1000)

	# Aid heals 30% of max HP, at least 3, and never at full HP.
	s = setup("aid")
	use(s[0], s[1])
	assert(s[1].sp == Catalog.MAX_SP)
	s[1].hp = 1
	use(s[0], s[1])
	assert(s[1].hp == 4 and s[1].sp == Catalog.MAX_SP - Catalog.SKILLS.aid.sp)

	# Dash runs three tiles, diagonally too, and stops at a wall.
	s = setup("dash")
	use(s[0], s[1], Vector2(-1, -1))
	assert(s[1].pos == Vector2(0, 0))
	s = setup("dash")
	s[1].pos = Vector2(5, 3)
	use(s[0], s[1], Vector2.RIGHT)
	assert(s[1].pos == Vector2(6, 3))

	# Scan reveals the hidden traps within five tiles.
	s = setup("scan")
	s[2].traps = [{"pos": Vector2(0, 1), "kind": Catalog.TRAP_SHOCK, "revealed": false},
		{"pos": Vector2(6, 6), "kind": Catalog.TRAP_SHOCK, "revealed": false}]
	s[1].pos = Vector2(0, 0)
	use(s[0], s[1])
	assert(s[2].traps[0].revealed and not s[2].traps[1].revealed)

	# Guard halves the damage taken, rounded up, for three turns.
	s = setup("guard")
	s[1].hp = 10
	use(s[0], s[1])
	s[0]._damage(s[1], 5)
	assert(s[1].hp == 7)
	s[0].turn += Catalog.GUARD_TURNS
	s[0]._damage(s[1], 5)
	assert(s[1].hp == 2)

	# Hack: only machines and programs straight ahead, never living enemies.
	s = setup("hack")
	var rat = enemy(s[2], 305, Vector2(4, 3))
	rat.kind = 2
	use(s[0], s[1])
	assert(s[1].sp == Catalog.MAX_SP and rat.hp == 1000)
	s = setup("hack")
	s[1].int = 50
	var bot = enemy(s[2], 306, Vector2(4, 3))
	bot.kind = 1
	use(s[0], s[1])
	assert(s[1].sp == Catalog.MAX_SP - Catalog.SKILLS.hack.sp)
	assert(bot.hacks == 1 and bot.hp <= 1000 - 50 / Catalog.HACK_DIVISOR)
	# The firewall (No.182) falls to one successful hack.
	s = setup("hack")
	s[1].int = 50
	var wall = enemy(s[2], 307, Vector2(4, 3))
	wall.kind = 182
	use(s[0], s[1])
	assert(wall.hp == 0)
	# An ordinary attack never hacks.
	s = setup("hack")
	s[1].int = 50
	bot = enemy(s[2], 308, Vector2(4, 3))
	bot.kind = 1
	s[0]._apply(s[1], {"kind": "attack", "id": bot.id})
	assert(bot.get("hacks", 0) == 0)
	# The guardian (No.189) takes no damage until hacked twice or struck GUARDIAN_HITS times.
	s = setup("whirl")
	var guardian = enemy(s[2], 309, Vector2(4, 3))
	guardian.kind = 189
	for _i in range(Catalog.GUARDIAN_HITS - 1):
		s[0]._apply(s[1], {"kind": "attack", "id": guardian.id})
	assert(guardian.hp == 1000)
	s[0]._apply(s[1], {"kind": "attack", "id": guardian.id})
	assert(guardian.hp < 1000)
	# Any skill sets off the logic bombs (No.195).
	s = setup("guard")
	var bomb = enemy(s[2], 310, Vector2(0, 6))
	bomb.kind = 195
	use(s[0], s[1])
	assert(bomb.hp == 0)

	# Not enough SP: nothing happens.
	s = setup("guard")
	s[1].sp = 1
	use(s[0], s[1])
	assert(not s[1].effects.has("guard") and s[1].sp == 1)
	# SP comes back one point every SP_INTERVAL turns, up to the maximum.
	game = Game.new()
	assert(game.begin(8, 1, [false], 0))
	game.players[0].sp = 0
	var now = 0
	for _i in range(Catalog.SP_INTERVAL * 3):
		now = game.deadline
		assert(game.advance(now))
	assert(game.players[0].sp == 3)
	# While drained, SP does not come back.
	game.players[0].effects["drain"] = game.turn + Catalog.SP_INTERVAL * 2
	for _i in range(Catalog.SP_INTERVAL * 2):
		now = game.deadline
		assert(game.advance(now))
	assert(game.players[0].sp == 3)
	print("Skill tests passed")
	quit()
