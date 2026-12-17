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
	for key in game.Rules.BASE:
		player[key] = game.Rules.BASE[key]
	player.hp = game._max_hp(player)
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
	# The widest sight, so that the snipe can see across the room.
	player.per = 30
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
	var skills = Game.PlayerSkills.new()
	for id in Catalog.SKILL_IDS:
		if not Catalog.SKILLS[id].get("passive", false):
			assert(skills.HANDLERS.has(id) and skills.has_method(skills.HANDLERS[id]))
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

	s[2].cells.erase(Vector2(4, 4))
	assert(s[0].skills.targets(s[0], s[1], s[2], Vector2.ONE).empty())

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
	s[1].weapon = "pistol"
	var behind = enemy(s[2], 307, Vector2(5, 3))
	behind.kind = 1
	assert(s[0].skills.targets(s[0], s[1], s[2], Vector2.RIGHT).empty())
	use(s[0], s[1])
	assert(s[1].sp == Catalog.MAX_SP and rat.hp == 1000)
	s = setup("hack")
	s[1].int = 50
	var bot = enemy(s[2], 306, Vector2(4, 3))
	bot.kind = 1
	bot.ability = 1
	use(s[0], s[1])
	assert(s[1].sp == Catalog.MAX_SP - Catalog.SKILLS.hack.sp)
	assert(bot.hacks == 1 and bot.hp <= 1000 - 50 / Catalog.HACK_DIVISOR)
	# The firewall (No.182) falls to one successful hack.
	s = setup("hack")
	s[1].int = 50
	var wall = enemy(s[2], 307, Vector2(4, 3))
	wall.kind = 182
	wall.ability = 182
	use(s[0], s[1])
	assert(wall.hp == 0)
	# An ordinary attack never hacks.
	s = setup("hack")
	s[1].int = 50
	bot = enemy(s[2], 308, Vector2(4, 3))
	bot.kind = 1
	bot.ability = 1
	s[0]._apply(s[1], {"kind": "attack", "id": bot.id})
	assert(bot.get("hacks", 0) == 0)
	# The guardian (No.189) takes no damage until hacked twice or struck GUARDIAN_HITS times.
	s = setup("whirl")
	var guardian = enemy(s[2], 309, Vector2(4, 3))
	guardian.kind = 189
	guardian.ability = 189
	for _i in range(Catalog.GUARDIAN_HITS - 1):
		s[0]._apply(s[1], {"kind": "attack", "id": guardian.id})
	assert(guardian.hp == 1000)
	s[0]._apply(s[1], {"kind": "attack", "id": guardian.id})
	assert(guardian.hp < 1000)
	# Any skill sets off the logic bombs (No.195).
	s = setup("guard")
	var bomb = enemy(s[2], 310, Vector2(0, 6))
	bomb.kind = 195
	bomb.ability = 195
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

	# Ghost: X does nothing, and dropping out turns the player into a ghost instead.
	setup_ghost()
	setup_bomb()
	setup_mine()
	print("Skill tests passed")
	quit()


func setup_ghost():
	var parts = setup("ghost")
	var game = parts[0]
	var player = parts[1]
	var data = parts[2]
	player.gold = 30
	use(game, player)
	assert(player.sp == Catalog.MAX_SP and player.note.find("自動") >= 0)
	game._damage(player, 1000)
	assert(player.hp == Catalog.GHOST_HP and game._max_hp(player) == Catalog.GHOST_HP)
	assert(game._is_ghost(player) and player.gold == 30)
	for key in Catalog.STAT_KEYS:
		assert(player[key] == Catalog.GHOST_STAT)
	assert(game.floor_view(0, 0).ghost == Catalog.GHOST_TURNS)
	# Normal enemy attacks pass through; their special skills still hurt.
	var e = enemy(data, 1, Vector2(4, 3))
	var rules = game.Rules.new(game, data)
	rules.strike(e, player, 1.0, true)
	assert(player.hp == Catalog.GHOST_HP)
	rules.wound(player, 6, "test")
	assert(player.hp == Catalog.GHOST_HP - 6)
	# Time runs out: the ghost vanishes, drops out, and gets its own stats back.
	var now = 0
	for _i in range(Catalog.GHOST_TURNS + 1):
		now = game.deadline
		game.advance(now)
		if player.hp == 0:
			break
	assert(player.hp == 0 and player.str == game.Rules.BASE.str and player.gold == 0)
	assert(game.turn >= Catalog.GHOST_TURNS)
	# A second death is final: no ghost again.
	player.hp = 5
	game._damage(player, 10)
	assert(player.hp == 0)


# Bomb: on 5F, a blast from (1,1) hits a player 4 steps away, misses one 6 steps away and one behind a wall.
func setup_bomb():
	var game = Game.new()
	assert(game.begin(8, 1, [false, true, true, true], 0))
	var data = game.floors[4][0]
	data.cells = {}
	for x in range(9):
		for y in range(3):
			data.cells[Vector2(x, y)] = true
	for pos in [Vector2(3, 3), Vector2(3, 4), Vector2(3, 5), Vector2(2, 5), Vector2(1, 5)]:
		data.cells[pos] = true
	data.enemies = []
	data.traps = []
	data.loot = []
	var spots = [Vector2(1, 1), Vector2(5, 1), Vector2(7, 1), Vector2(1, 5)]
	for i in range(4):
		var p = game.players[i]
		p.floor = 4
		p.pos = spots[i]
		p.hp = 10
		p.skill = "aid"
	var bomber = game.players[0]
	bomber.skill = "bomb"
	use(game, bomber)
	assert(bomber.sp == Catalog.MAX_SP)
	game._damage(bomber, 100)
	assert(bomber.hp == 0)
	assert(game.players[1].hp == 0)
	assert(game.players[2].hp == 10)
	assert(game.players[3].hp == 10)
	var view = game.floor_view(2, 0)
	var shown = false
	for field in view.fields:
		shown = shown or field.kind == "blast"
	assert(shown)
	# A bomber caught in another blast explodes too.
	game.players[2].skill = "bomb"
	game.players[2].pos = Vector2(1, 1)
	game.players[1].hp = 10
	game.players[1].skill = "bomb"
	game.players[1].pos = Vector2(5, 1)
	game.players[3].pos = Vector2(8, 2)
	game._damage(game.players[2], 100)
	assert(game.players[1].hp == 0 and game.players[3].hp == 0)


# Mine: laid ahead, seen only by its owner, and leaves a quarter of the HP of whoever steps on it.
func setup_mine():
	var s = setup("mine")
	var game = s[0]
	var player = s[1]
	var data = s[2]
	use(game, player, Vector2(1, 1))
	assert(player.sp == Catalog.MAX_SP - Catalog.SKILLS.mine.sp)
	assert(data.traps.size() == 1 and data.traps[0].pos == Vector2(4, 4) and not data.traps[0].revealed)
	assert(game.floor_view(0, 0).traps.size() == 1)
	# Not on a trap, a wall or off the floor; these cost nothing.
	use(game, player, Vector2(1, 1))
	player.pos = Vector2(6, 6)
	use(game, player, Vector2(1, 0))
	assert(data.traps.size() == 1 and player.sp == Catalog.MAX_SP - Catalog.SKILLS.mine.sp)
	# Springing it: 10 HP becomes 2, 3 HP becomes 0. LUCK can dodge it, so LUCK is 0 here.
	player.luck = 0
	player.hp = 10
	game._spring(player, data, data.traps[0])
	assert(player.hp == 2 and data.traps.empty())
	player.hp = 3
	game._spring(player, data, {"pos": player.pos, "kind": "mine", "revealed": false})
	assert(player.hp == 0)
	# Mines appear on their own from 8F.
	var rng = RandomNumberGenerator.new()
	var seen = false
	for i in range(400):
		assert(Catalog.pick_trap(rng, 7, false) != "mine")
		seen = seen or Catalog.pick_trap(rng, 8, false) == "mine"
	assert(seen)
