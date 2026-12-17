extends SceneTree

const Game = preload("res://scripts/match.gd")
const Book = preload("res://scripts/bestiary.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Rules = preload("res://scripts/enemy_rules.gd")

func _init():
	var game = Game.new()
	assert(game.begin(255,1,[false],0))
	var types = {}
	for n in range(1,256):
		var zone = game.floors[n-1][0]
		var twins = 0
		for e in zone.enemies:
			types[e.kind] = true
			assert(e.hp == Book.info(e.kind).hp and e.agi == Book.info(e.kind).agi)
			assert(not Book.is_boss(e.kind) or e.kind == n)
			if e.kind == 254:
				twins += 1
		assert(twins == 2 if n==254 else twins==0)
		assert(Game.Dungeon.boss_alive(zone) == (Book.is_boss(n) or n == 254))
	assert(types.size()==255)
	print("All 255 floors and residents OK")
	game.rng.seed = 5678
	var initial = game.players[0].duplicate(true)
	for k in range(1,256):
		var p = initial.duplicate(true)
		game.players[0] = p
		p.floor = 6
		p.pos = Vector2(10,10)
		p.hp = 10000
		p.bag = ["suit","knife"]
		p.agi = 0
		p.kills = [25]
		var d = game._zone(p)
		d.entry = Vector2(3,3)
		d.exit = Vector2(18,18)
		d.cells = {}
		d.traps = [{"pos":Vector2(11,11),"kind":"shock","revealed":false}]
		d.loot = []
		d.areas = []
		for x in range(2,20):
			for y in range(2,20):
				d.cells[Vector2(x,y)] = true
		var e = Catalog.enemy(k,7,100,Vector2(12,10))
		d.enemies = [e,Catalog.enemy(1,7,101,Vector2(12,11))]
		var rules = Rules.new(game,d)
		for t in range(1,6):
			game.turn = t
			p.floor = 6
			p.hp = 10000
			rules.start_turn(p)
			rules.phase()
			game.floor_view(0,0)
		p.hp = 10000
		p.floor = 6
		e.hp = e.max_hp
		e.pos = p.pos + Vector2.RIGHT
		rules.strike(e,p)
		p.hp = 10000
		p.floor = 6
		p.weapon = "knife"
		rules.attack(p,e)
		e.hp = 0
		rules.death(e)
	print("255 combat smoke cases finished")
	test_skills(game,initial)
	quit()


func test_skills(game,p):
	game.players[0] = p
	p.floor = 6
	p.pos = Vector2(10,10)
	var d = game._zone(p)
	d.areas = []
	var rules = Rules.new(game,d)
	var victim = p.duplicate(true)
	var caster = Catalog.enemy(17, 17, 99, Vector2(11,10))
	assert(not rules.special(caster, victim, 1))
	assert(caster.engaged and victim.effects.noise == game.turn + 2)
	caster.ability = 213
	assert(not rules.special(caster, victim, 1))
	assert(victim.effects.no_shot == game.turn + 3)
	var a = Catalog.enemy(254,254,100,Vector2(15,15))
	var b = Catalog.enemy(254,254,101,Vector2(16,15))
	a.gate = true
	b.gate = true
	d.enemies = [a,b]
	game.turn = 10
	a.hp = 0
	rules.death(a)
	game.turn = 12
	rules.phase()
	assert(a.hp == 0 and Game.Dungeon.boss_alive(d))
	game.turn = 13
	rules.phase()
	assert(a.hp == a.max_hp)
	a.hp = 0
	rules.death(a)
	game.turn = 16
	b.hp = 0
	rules.death(b)
	game.turn = 20
	rules.phase()
	assert(not Game.Dungeon.boss_alive(d))
	var boss = Catalog.enemy(50,50,102,Vector2(11,10))
	d.enemies = [boss]
	rules.attack(p,boss)
	assert(rules.guards(boss) == 2 and boss.hp == 90)
	for kind in [164,235]:
		var e = Catalog.enemy(kind,kind,103,Vector2(17,17))
		d.enemies = [e]
		for i in range(1 if kind == 164 else 2):
			e.hp = 0
			rules.death(e)
			assert(e.hp == (30 if kind == 164 else 170))
		e.hp = 0
		rules.death(e)
		assert(e.hp == 0)
	var dest = Vector2(13,12)
	for kind in [4,2,243]:
		var e = Catalog.enemy(kind,7,104,Vector2(12,12))
		d.enemies = [e]
		d.traps = [{"pos":dest,"kind":"shock","revealed":false}]
		assert(rules.move_enemy(e,dest))
		assert((e.hp < e.max_hp) == (kind == 2))
		assert(d.traps.empty() == (kind == 243))
	print("Twin timer, guards, revival and trap checks OK")
